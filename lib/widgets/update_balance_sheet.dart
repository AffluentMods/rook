import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/money.dart';

/// Asks for [account]'s balance as the bank shows it right now and records it.
/// The figure is a new balance in the ledger, not an overwrite: any difference
/// from what Rook has is booked as an adjustment.
Future<void> showUpdateBalanceSheet(
    BuildContext context, WidgetRef ref, Account account) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final refresh = editRefresher(ref);
  final localeName = Localizations.localeOf(context).toString();
  final cents = await showModalBottomSheet<int>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: context.rook.ink2,
    builder: (context) =>
        _UpdateBalanceSheet(account: account, localeName: localeName),
  );
  if (cents == null) return;
  try {
    final repo = await ref.read(repositoryProvider.future);
    repo.setBalance(account.id, cents);
    await refresh();
    messenger.showSnackBar(SnackBar(content: Text(l10n.balanceSaved)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}

class _UpdateBalanceSheet extends StatefulWidget {
  const _UpdateBalanceSheet({required this.account, required this.localeName});

  final Account account;
  final String localeName;

  @override
  State<_UpdateBalanceSheet> createState() => _UpdateBalanceSheetState();
}

class _UpdateBalanceSheetState extends State<_UpdateBalanceSheet> {
  late final TextEditingController _controller;
  bool _showError = false;

  Account get _account => widget.account;
  bool get _isCredit => _account.accountType == AccountType.credit;

  /// A card states what is owed, the opposite sign of how Rook stores it.
  int _toStated(int stored) => _isCredit ? -stored : stored;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: _account.hasBalance
          ? Money.formatDecimal(_toStated(_account.currentBalanceCents),
              localeName: widget.localeName)
          : '',
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final cents = Money.parseCents(_controller.text);
    if (cents == null) {
      setState(() => _showError = true);
      return;
    }
    Navigator.of(context).pop(cents);
  }

  /// What saving would book, in words, while the figure is typed.
  String? _preview(AppLocalizations l10n) {
    if (!_account.hasBalance) return null;
    final stated = Money.parseCents(_controller.text);
    if (stated == null) return null;
    final delta = _toStated(stated) - _account.currentBalanceCents;
    if (delta == 0) return l10n.balanceNoAdjustment;
    final amount = Money.formatDecimal(delta, localeName: widget.localeName);
    return l10n.balanceAdjustmentPreview(delta > 0 ? '+$amount' : amount);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final preview = _preview(l10n);

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.accountUpdateBalance, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text(_account.displayName,
              style: TextStyle(fontSize: 13, color: c.text3)),
          const SizedBox(height: 20),
          TextField(
            controller: _controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(
                decimal: true, signed: true),
            textInputAction: TextInputAction.done,
            style: rookNum(size: 22, color: c.bone),
            decoration: InputDecoration(
              labelText:
                  _isCredit ? l10n.balanceFieldOwed : l10n.balanceFieldCurrent,
              prefixText: '\$ ',
              prefixStyle: rookNum(size: 22, color: c.text3),
              errorText: _showError ? l10n.amountInvalid : null,
            ),
            onChanged: (_) => setState(() => _showError = false),
            onSubmitted: (_) => _save(),
          ),
          if (preview != null) ...[
            const SizedBox(height: 8),
            Text(preview, style: TextStyle(fontSize: 13, color: c.text2)),
          ],
          const SizedBox(height: 14),
          Text(l10n.balanceSheetNote,
              style: TextStyle(fontSize: 12, color: c.text3, height: 1.45)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                    onPressed: _save, child: Text(l10n.balanceSave)),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.actionCancel)),
            ],
          ),
        ],
      ),
    );
  }
}
