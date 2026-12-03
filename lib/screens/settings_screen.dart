import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../app_info.dart';
import '../l10n/app_localizations.dart';
import '../models/health.dart';
import '../services/secure_store.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/relative_time.dart';
import '../widgets/section_label.dart';
import '../widgets/status_rule.dart';

/// Settings, rebuilt in the Rook language: read-only labelled rows that open an
/// editor on tap (no filled inputs), issuer senders as status-ruled rows that
/// show which feeds actually work, and a ledger-health section that says
/// whether the numbers can be trusted.
class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen>
    with WidgetsBindingObserver {
  bool _discovery = false;
  bool _revealPassword = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadDiscovery();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.invalidate(captureEnabledProvider);
    }
  }

  Future<void> _loadDiscovery() async {
    final on = await ref.read(captureChannelProvider).isDiscoveryEnabled();
    if (mounted) setState(() => _discovery = on);
  }

  SecureStore get _store => ref.read(secureStoreProvider);

  void _bump() => ref.read(refreshTickProvider.notifier).state++;

  Future<String?> _editField(String field, String initial,
      {bool obscure = false}) {
    final controller = TextEditingController(text: initial);
    final l10n = AppLocalizations.of(context);
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.rook.ink2,
        title: Text(l10n.settingsEditField(field)),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: obscure,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            filled: false,
            border: OutlineInputBorder(),
            isDense: true,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.actionSave),
          ),
        ],
      ),
    );
  }

  Future<void> _editAddress() async {
    final current = await _store.readGmailAddress() ?? '';
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final value = await _editField(l10n.settingsGmailAddress, current);
    if (value == null) return;
    await _store.writeGmailAddress(value);
    _bump();
  }

  Future<void> _editPassword() async {
    final current = await _store.readAppPassword() ?? '';
    if (!mounted) return;
    final l10n = AppLocalizations.of(context);
    final value =
        await _editField(l10n.settingsGmailAppPassword, current, obscure: true);
    if (value == null) return;
    await _store.writeAppPassword(value);
    _bump();
  }

  Future<void> _addDefaults() async {
    await _store.writeSenders(SecureStore.defaultIssuerSenders);
    _bump();
  }

  Future<void> _removeSender(String address) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.rook.ink2,
        title: Text(l10n.settingsDeleteSender),
        content: Text(l10n.settingsDeleteSenderNote),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.settingsDeleteSender),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final senders = await _store.readSenders();
    senders.removeWhere((s) => s.toLowerCase() == address.toLowerCase());
    await _store.writeSenders(senders);
    _bump();
  }

  Future<void> _exportLedger() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final repo = await ref.read(repositoryProvider.future);
      final source = repo.prepareExport();
      final stamp = DateFormat('yyyyMMdd').format(DateTime.now());
      final dir = await getTemporaryDirectory();
      final dest = p.join(dir.path, 'rook-backup-$stamp.sqlite');
      await File(source).copy(dest);
      await Share.shareXFiles([XFile(dest)], subject: 'Rook ledger backup');
    } catch (_) {
      messenger.showSnackBar(SnackBar(content: Text(l10n.settingsExportFailed)));
    }
  }

  Future<void> _addSender() async {
    final repo = await ref.read(repositoryProvider.future);
    if (!mounted) return;
    final result = await showModalBottomSheet<_AddSenderResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: context.rook.ink2,
      builder: (context) => _AddSenderSheet(matcher: repo.archiveMatchCount),
    );
    if (result == null) return;
    final senders = await _store.readSenders();
    if (!senders.any((s) => s.toLowerCase() == result.address.toLowerCase())) {
      senders.add(result.address);
      await _store.writeSenders(senders);
    }
    _bump();
    if (result.reparse) await runSync(ref);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final captureEnabled =
        ref.watch(captureEnabledProvider).valueOrNull ?? false;
    final lastSynced = ref.watch(lastSyncedProvider).valueOrNull;
    final syncError = ref.watch(lastSyncErrorProvider);
    final address = ref.watch(_gmailAddressProvider).valueOrNull;
    final password = ref.watch(_appPasswordProvider).valueOrNull;
    final hasPassword = password != null && password.isNotEmpty;
    final senders = ref.watch(senderHealthProvider).valueOrNull ?? const [];
    final health = ref.watch(ledgerHealthProvider).valueOrNull;
    final configured =
        (address != null && address.isNotEmpty) && hasPassword;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.settingsTitle)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          SectionLabel(l10n.settingsMailboxSection),
          const SizedBox(height: 6),
          _FieldRow(
            label: l10n.settingsGmailAddress,
            value: (address == null || address.isEmpty)
                ? l10n.settingsNotConfigured
                : address,
            mono: address != null && address.isNotEmpty,
            onTap: _editAddress,
          ),
          _FieldRow(
            label: l10n.settingsGmailAppPassword,
            value: hasPassword
                ? (_revealPassword ? password : '••••••••••••••••')
                : l10n.settingsNotConfigured,
            mono: hasPassword,
            note: hasPassword ? l10n.settingsKeystoreNote : null,
            trailing: hasPassword
                ? IconButton(
                    icon: Icon(
                        _revealPassword ? Icons.visibility_off : Icons.visibility,
                        size: 18,
                        color: c.text3),
                    onPressed: () =>
                        setState(() => _revealPassword = !_revealPassword),
                  )
                : null,
            onTap: _editPassword,
          ),
          _FieldRow(
            label: l10n.settingsConnection,
            value: syncError != null
                ? l10n.settingsSyncFailed
                : (configured ? l10n.settingsConnected : l10n.settingsNotConfigured),
            valueColor: syncError != null
                ? c.outflow
                : (configured ? c.inflow : c.text3),
            note: syncError ??
                (lastSynced == null
                    ? l10n.settingsNeverSynced
                    : l10n.settingsLastSynced(relativeTime(l10n, lastSynced))),
            onTap: configured ? () => runSync(ref) : null,
            last: true,
          ),
          const SizedBox(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              SectionLabel(l10n.settingsSendersSection),
              Text('${senders.length}', style: rookNum(size: 11, color: c.text3)),
            ],
          ),
          const SizedBox(height: 6),
          if (senders.isEmpty)
            _Cta(label: l10n.settingsAddDefaults, icon: Icons.playlist_add, onTap: _addDefaults)
          else ...[
            for (final s in senders)
              _SenderRow(health: s, onDelete: () => _removeSender(s.address)),
            const SizedBox(height: 12),
            _Cta(label: l10n.settingsAddSender, icon: Icons.add, onTap: _addSender),
          ],
          const SizedBox(height: 24),
          SectionLabel(l10n.settingsHealthSection),
          const SizedBox(height: 6),
          if (health != null) ...[
            _HealthRow(label: l10n.settingsHealthBacklog, value: '${health.unparsedBacklog}'),
            _HealthRow(
                label: l10n.settingsHealthQueue,
                value: '${health.openQueue}',
                color: health.openQueue > 0 ? c.uncertain : null),
            _HealthRow(
                label: l10n.settingsHealthDefaulted,
                value: '${health.defaultedThisMonth}',
                color: health.defaultedThisMonth > 0 ? c.uncertain : null),
            _HealthRow(
                label: l10n.settingsHealthNeverConfirmed,
                value: '${health.neverConfirmed}',
                color: health.neverConfirmed > 0 ? c.uncertain : null),
            _HealthRow(
                label: l10n.settingsHealthLastGap,
                value: health.lastGapStart == null
                    ? l10n.settingsHealthNone
                    : relativeTime(l10n, health.lastGapStart!),
                mono: false),
          ],
          const SizedBox(height: 24),
          SectionLabel(l10n.settingsDataSection),
          const SizedBox(height: 6),
          InkWell(
            onTap: _exportLedger,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(l10n.settingsExport,
                            style: const TextStyle(fontSize: 14)),
                        const SizedBox(height: 2),
                        Text(l10n.settingsExportNote,
                            style: TextStyle(fontSize: 11, color: c.text3)),
                      ],
                    ),
                  ),
                  Icon(Icons.ios_share, size: 18, color: c.text3),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          SectionLabel(l10n.settingsCaptureSection),
          const SizedBox(height: 6),
          StatusRule(
            status: captureEnabled ? RowStatus.confirmed : RowStatus.broken,
            onTap: () => ref.read(captureChannelProvider).openCaptureSettings(),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.settingsCaptureStatus,
                          style: const TextStyle(fontSize: 14)),
                      const SizedBox(height: 2),
                      Text(
                          captureEnabled
                              ? l10n.settingsCaptureGranted
                              : l10n.settingsCaptureDenied,
                          style: TextStyle(fontSize: 11, color: c.text3)),
                    ],
                  ),
                ),
                Text(l10n.settingsGrantCapture,
                    style: TextStyle(fontSize: 12, color: c.bone)),
              ],
            ),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l10n.settingsDiscoveryMode),
            subtitle: Text(l10n.settingsDiscoveryModeExplainer),
            value: _discovery,
            onChanged: (v) {
              setState(() => _discovery = v);
              ref.read(captureChannelProvider).setDiscoveryMode(v);
            },
          ),
          const SizedBox(height: 24),
          SectionLabel(l10n.settingsAboutSection),
          const SizedBox(height: 6),
          _FieldRow(
            label: l10n.settingsVersion(kAppVersion),
            value: l10n.settingsOnDeviceNote,
            last: true,
          ),
        ],
      ),
    );
  }
}

/// The Gmail address, watched so edits refresh the row.
final _gmailAddressProvider = FutureProvider.autoDispose<String?>((ref) {
  ref.watch(refreshTickProvider);
  return ref.watch(secureStoreProvider).readGmailAddress();
});

final _appPasswordProvider = FutureProvider.autoDispose<String?>((ref) {
  ref.watch(refreshTickProvider);
  return ref.watch(secureStoreProvider).readAppPassword();
});

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.label,
    required this.value,
    this.mono = false,
    this.note,
    this.valueColor,
    this.trailing,
    this.onTap,
    this.last = false,
  });

  final String label;
  final String value;
  final bool mono;
  final String? note;
  final Color? valueColor;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          border: last
              ? null
              : Border(bottom: BorderSide(color: c.line)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: TextStyle(fontSize: 11, color: c.text3)),
                  const SizedBox(height: 3),
                  Text(
                    value,
                    style: mono
                        ? rookNum(size: 13, color: valueColor ?? c.bone)
                        : TextStyle(fontSize: 14, color: valueColor ?? c.bone),
                  ),
                  if (note != null) ...[
                    const SizedBox(height: 3),
                    Text(note!, style: TextStyle(fontSize: 11, color: c.text3)),
                  ],
                ],
              ),
            ),
            ?trailing,
          ],
        ),
      ),
    );
  }
}

class _SenderRow extends StatelessWidget {
  const _SenderRow({required this.health, required this.onDelete});
  final SenderHealth health;
  final VoidCallback onDelete;

  RowStatus get _status {
    switch (health.state) {
      case SenderState.ok:
        return RowStatus.confirmed;
      case SenderState.waiting:
        return RowStatus.provisional;
      case SenderState.silent:
        return RowStatus.unattributed;
      case SenderState.failing:
        return RowStatus.broken;
    }
  }

  String _secondary(AppLocalizations l10n) {
    switch (health.state) {
      case SenderState.ok:
        return l10n.settingsSenderParsed(health.parsed,
            health.lastActivity == null ? '' : relativeTime(l10n, health.lastActivity!));
      case SenderState.waiting:
        return l10n.settingsSenderNothingYet;
      case SenderState.silent:
        return l10n.settingsSenderSilent(health.silentDays ?? 0);
      case SenderState.failing:
        return l10n.settingsSenderFailing(health.arrived, health.parsed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final failing = health.state == SenderState.failing;
    return Dismissible(
      key: ValueKey(health.address),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        onDelete();
        return false; // deletion handled asynchronously with confirmation
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 16),
        child: Icon(Icons.delete_outline, color: c.broken),
      ),
      child: StatusRule(
        status: _status,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(health.address,
                style: rookNum(size: 12, color: c.bone), softWrap: true),
            const SizedBox(height: 3),
            Text(_secondary(l10n),
                style: TextStyle(
                    fontSize: 11, color: failing ? c.broken : c.text3)),
          ],
        ),
      ),
    );
  }
}

class _HealthRow extends StatelessWidget {
  const _HealthRow(
      {required this.label, required this.value, this.color, this.mono = true});
  final String label;
  final String value;
  final Color? color;
  final bool mono;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9),
      decoration: BoxDecoration(border: Border(top: BorderSide(color: c.line))),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: c.text3)),
          Text(value,
              style: mono
                  ? rookNum(size: 13, color: color ?? c.bone)
                  : TextStyle(fontSize: 13, color: color ?? c.text3)),
        ],
      ),
    );
  }
}

class _Cta extends StatelessWidget {
  const _Cta({required this.label, required this.icon, required this.onTap});
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onTap,
      icon: Icon(icon, size: 16),
      label: Text(label),
    );
  }
}

class _AddSenderResult {
  const _AddSenderResult(this.address, this.reparse);
  final String address;
  final bool reparse;
}

class _AddSenderSheet extends StatefulWidget {
  const _AddSenderSheet({required this.matcher});

  /// Counts archived messages already held from an address, for the live match.
  final int Function(String) matcher;

  @override
  State<_AddSenderSheet> createState() => _AddSenderSheetState();
}

class _AddSenderSheetState extends State<_AddSenderSheet> {
  final _controller = TextEditingController();
  bool _reparse = true;
  int _matches = 0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onChanged() {
    final address = _controller.text.trim();
    setState(() => _matches = address.isEmpty ? 0 : widget.matcher(address));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final address = _controller.text.trim();

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.settingsAddSender, style: theme.textTheme.titleMedium),
          const SizedBox(height: 16),
          SectionLabel(l10n.settingsAddSenderAddress),
          const SizedBox(height: 6),
          TextField(
            controller: _controller,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            keyboardType: TextInputType.emailAddress,
            style: rookNum(size: 13, color: c.bone),
            decoration: const InputDecoration(
              filled: false,
              border: OutlineInputBorder(),
              isDense: true,
            ),
          ),
          if (address.isNotEmpty) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(_matches > 0 ? Icons.check : Icons.info_outline,
                    size: 14, color: _matches > 0 ? c.inflow : c.text3),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(l10n.settingsAddSenderMatches(_matches),
                      style: TextStyle(
                          fontSize: 12,
                          color: _matches > 0 ? c.inflow : c.text3)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.fromLTRB(11, 8, 8, 8),
            decoration: BoxDecoration(
              color: c.ink1,
              border: Border(left: BorderSide(color: c.lineStrong, width: 2)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(l10n.settingsReparseOnAdd,
                          style: const TextStyle(fontSize: 13)),
                      const SizedBox(height: 2),
                      Text(l10n.settingsReparseOnAddNote,
                          style: TextStyle(
                              fontSize: 12, color: c.text3, height: 1.45)),
                    ],
                  ),
                ),
                Switch(
                    value: _reparse,
                    onChanged: (v) => setState(() => _reparse = v)),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: address.isEmpty
                      ? null
                      : () => Navigator.of(context)
                          .pop(_AddSenderResult(address, _reparse)),
                  child: Text(l10n.settingsAddSender),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l10n.actionCancel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
