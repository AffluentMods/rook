import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/queue_item.dart';
import '../models/transaction.dart';
import '../router.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/relative_time.dart';
import '../widgets/empty_view.dart';
import '../widgets/error_view.dart';
import '../widgets/record_payment_sheet.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/status_rule.dart';

/// The review queue. The screen no shipping finance app has: every silent
/// failure surfaces here with a concrete action.
class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  Future<void> _refresh(WidgetRef ref) => runSync(ref);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final queueAsync = ref.watch(queueProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(l10n.queueTitle),
            const SizedBox(width: 8),
            if (queueAsync.valueOrNull != null)
              Text(l10n.queueOpenCount(queueAsync.value!.length),
                  style: rookNum(size: 13, color: c.text3)),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: c.bone,
        onRefresh: () => _refresh(ref),
        child: queueAsync.when(
          skipLoadingOnRefresh: true,
          loading: () => Center(child: CircularProgressIndicator(color: c.text3)),
          error: (_, _) =>
              ScrollFill(child: ErrorView(onRetry: () => _refresh(ref))),
          data: (items) {
            if (items.isEmpty) {
              return ScrollFill(
                child: EmptyView(
                    icon: Icons.check, message: l10n.queueEmpty),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _QueueCard(item: items[i]),
            );
          },
        ),
      ),
    );
  }
}

String queueKindLabel(AppLocalizations l10n, QueueKind kind) {
  switch (kind) {
    case QueueKind.parseFailure:
      return l10n.queueKindParseFailure;
    case QueueKind.unmatchedTransfer:
      return l10n.queueKindUnmatchedTransfer;
    case QueueKind.boundaryAmbiguous:
      return l10n.queueKindBoundaryAmbiguous;
    case QueueKind.feedSilent:
      return l10n.queueKindFeedSilent;
    case QueueKind.unattributed:
      return l10n.queueKindUnattributed;
    case QueueKind.unknown:
      return l10n.errorGeneric;
  }
}

IconData _kindIcon(QueueKind kind) {
  switch (kind) {
    case QueueKind.parseFailure:
      return Icons.report_gmailerrorred_outlined;
    case QueueKind.unmatchedTransfer:
      return Icons.swap_horiz;
    case QueueKind.boundaryAmbiguous:
      return Icons.compare_arrows;
    case QueueKind.feedSilent:
      return Icons.wifi_off;
    case QueueKind.unattributed:
      return Icons.trending_down;
    case QueueKind.unknown:
      return Icons.help_outline;
  }
}

RowStatus _kindStatus(QueueKind kind) =>
    kind == QueueKind.parseFailure ? RowStatus.broken : RowStatus.unattributed;

/// What the item is about, in words. A parse failure keeps its stored summary,
/// which names the message; the rest are described by kind.
String _kindBody(AppLocalizations l10n, QueueItem item) {
  switch (item.kind) {
    case QueueKind.unattributed:
      return l10n.queueBodyUnattributed;
    case QueueKind.boundaryAmbiguous:
      return l10n.queueBodyBoundary;
    case QueueKind.unmatchedTransfer:
      return l10n.queueBodyTransfer;
    case QueueKind.feedSilent:
      return l10n.queueBodyFeedSilent;
    case QueueKind.parseFailure:
    case QueueKind.unknown:
      return item.summary;
  }
}

class _QueueCard extends ConsumerStatefulWidget {
  const _QueueCard({required this.item});
  final QueueItem item;

  @override
  ConsumerState<_QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends ConsumerState<_QueueCard> {
  bool _resolving = false;

  Future<void> _resolve() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _resolving = true);
    try {
      final repo = await ref.read(repositoryProvider.future);
      repo.resolveQueue(widget.item.id);
      ref.read(refreshTickProvider.notifier).state++;
      messenger.showSnackBar(SnackBar(content: Text(l10n.queueResolved)));
    } catch (_) {
      if (mounted) setState(() => _resolving = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
    }
  }

  /// Records the account's latest unexplained difference as the payment it
  /// most likely was, so the paying account's balance moves too.
  Future<void> _explain(int accountId) async {
    final repo = await ref.read(repositoryProvider.future);
    LedgerTransaction? adjustment;
    for (final t in repo.transactions(accountId: accountId)) {
      if (canExplainAsPayment(t)) {
        adjustment = t;
        break;
      }
    }
    if (adjustment == null || !mounted) return;
    await showRecordPaymentSheet(context, ref, adjustment);
  }

  /// Opens the archived text of a message that failed to parse, so the format
  /// can be read and a parser written or fixed against it.
  Future<void> _viewEmail() async {
    final l10n = AppLocalizations.of(context);
    final payload = widget.item.payload;
    final rawId = payload?['raw_message_id'];
    final repo = await ref.read(repositoryProvider.future);
    final text = (rawId is int) ? repo.failingEmailText(rawId) : null;
    final subject = payload?['subject']?.toString() ?? l10n.queueKindParseFailure;
    final reason = payload?['reason']?.toString();
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _FailingEmailDialog(
        subject: subject,
        reason: reason,
        text: text,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final item = widget.item;
    final kindColor =
        item.kind == QueueKind.parseFailure ? c.broken : c.uncertain;
    Account? account;
    for (final a in ref.watch(accountsProvider).valueOrNull ?? const []) {
      if (a.id == item.accountId) account = a;
    }

    return StatusRule(
      status: _kindStatus(item.kind),
      background: c.ink1,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_kindIcon(item.kind), size: 14, color: kindColor),
              const SizedBox(width: 6),
              Text(queueKindLabel(l10n, item.kind).toLowerCase(),
                  style: TextStyle(
                      fontSize: 11, color: kindColor, letterSpacing: 0.4)),
              const Spacer(),
              Text(relativeTime(l10n, item.createdAt),
                  style: TextStyle(fontSize: 11, color: c.text3)),
            ],
          ),
          const SizedBox(height: 8),
          if (account != null) ...[
            Text(account.displayName,
                style: theme.textTheme.bodyMedium?.copyWith(color: c.bone)),
            const SizedBox(height: 2),
          ],
          Text(_kindBody(l10n, item),
              style: theme.textTheme.bodyMedium?.copyWith(
                  fontSize: 13,
                  color: account != null ? c.text2 : c.bone,
                  height: 1.4)),
          const SizedBox(height: 10),
          // Full width, so a second line of buttons also sits at the right.
          SizedBox(
            width: double.infinity,
            child: Wrap(
            alignment: WrapAlignment.end,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            runSpacing: 4,
            children: [
              if (item.kind == QueueKind.parseFailure)
                TextButton(
                    onPressed: _viewEmail, child: Text(l10n.queueViewEmail)),
              if (item.kind == QueueKind.unattributed && account != null)
                TextButton(
                    onPressed: () => _explain(account!.id),
                    child: Text(l10n.queueExplainPayment)),
              if (account != null)
                TextButton(
                    onPressed: () => openAccount(context, account!.id),
                    child: Text(l10n.queueOpenAccount)),
              OutlinedButton(
                onPressed: _resolving ? null : _resolve,
                child: _resolving
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : Text(l10n.queueResolve),
              ),
            ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the archived text of a failing email, with copy and share so the
/// format can be pasted into a parser or an issue.
class _FailingEmailDialog extends StatelessWidget {
  const _FailingEmailDialog({required this.subject, this.reason, this.text});

  final String subject;
  final String? reason;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final body = text ?? l10n.queueEmailEmpty;

    return AlertDialog(
      backgroundColor: c.ink2,
      title: Text(subject, style: const TextStyle(fontSize: 15)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (reason != null) ...[
                Text('${l10n.queueEmailReason}: $reason',
                    style: TextStyle(fontSize: 12, color: c.broken)),
                const SizedBox(height: 10),
              ],
              SelectableText(body, style: rookNum(size: 12, color: c.text2)),
            ],
          ),
        ),
      ),
      actions: [
        if (text != null)
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: text!));
              if (context.mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(SnackBar(content: Text(l10n.queueCopied)));
              }
            },
            child: Text(l10n.queueCopy),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.actionClose),
        ),
      ],
    );
  }
}
