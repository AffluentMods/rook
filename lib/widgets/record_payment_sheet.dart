import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/money.dart';

/// Whether [txn] is a difference that could have been a payment or transfer:
/// any reconcile adjustment except an account's opening balance, which stands
/// for history before tracking began.
bool canExplainAsPayment(LedgerTransaction txn) =>
    txn.isAdjustment && txn.merchant != AdjustmentKind.opening;

/// Records that [adjustment] was, in whole or in part, a payment between two
/// of the person's accounts, most often a card paid from a bank account. Asks
/// which account and how much, then books both sides: the adjustment becomes
/// the payment, and the other account gets the matching side, so its balance
/// moves too.
Future<void> showRecordPaymentSheet(
    BuildContext context, WidgetRef ref, LedgerTransaction adjustment) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final refresh = editRefresher(ref);
  final accounts = ref.read(accountsProvider).valueOrNull ?? const <Account>[];
  Account? here;
  for (final a in accounts) {
    if (a.id == adjustment.accountId) here = a;
  }
  final others = [
    for (final a in accounts)
      if (a.isActive && a.id != adjustment.accountId) a
  ];
  if (here == null || others.isEmpty) return;
  final localeName = Localizations.localeOf(context).toString();

  final result = await showModalBottomSheet<(int, int)>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: context.rook.ink2,
    builder: (context) => _RecordPaymentSheet(
        adjustment: adjustment,
        account: here!,
        others: others,
        localeName: localeName),
  );
  if (result == null) return;
  final (otherId, cents) = result;

  try {
    final repo = await ref.read(repositoryProvider.future);
    repo.explainAdjustmentAsTransfer(adjustment.id,
        otherAccountId: otherId, amountCents: cents);
    await refresh();
    messenger.showSnackBar(SnackBar(content: Text(l10n.paymentRecorded)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}

class _RecordPaymentSheet extends StatefulWidget {
  const _RecordPaymentSheet({
    required this.adjustment,
    required this.account,
    required this.others,
    required this.localeName,
  });

  final LedgerTransaction adjustment;
  final Account account;
  final List<Account> others;
  final String localeName;

  @override
  State<_RecordPaymentSheet> createState() => _RecordPaymentSheetState();
}

class _RecordPaymentSheetState extends State<_RecordPaymentSheet> {
  late final TextEditingController _amount;
  late int _otherId;
  bool _amountError = false;

  /// Money came in to this account (a card that was paid), rather than out.
  bool get _incoming => widget.adjustment.amountCents > 0;

  @override
  void initState() {
    super.initState();
    _amount = TextEditingController(
        text: Money.formatDecimal(widget.adjustment.amountCents.abs(),
            localeName: widget.localeName));
    // A card that was paid most likely was paid from a bank account, and a
    // bank account that paid most likely paid a card.
    final want = widget.account.accountType == AccountType.credit
        ? AccountType.depository
        : AccountType.credit;
    _otherId = widget.others
        .firstWhere((a) => a.accountType == want,
            orElse: () => widget.others.first)
        .id;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    final cents = Money.parseCents(_amount.text);
    if (cents == null || cents == 0) {
      setState(() => _amountError = true);
      return;
    }
    Navigator.of(context).pop((_otherId, cents.abs()));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final day = DateFormat('EEE d MMM')
        .format(widget.adjustment.occurredAt.toLocal());

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(l10n.paymentSheetTitle, style: theme.textTheme.titleMedium),
          const SizedBox(height: 2),
          Text('${widget.account.displayName}  ·  $day',
              style: TextStyle(fontSize: 13, color: c.text3)),
          const SizedBox(height: 20),
          DropdownButtonFormField<int>(
            initialValue: _otherId,
            dropdownColor: c.ink3,
            isExpanded: true,
            decoration: InputDecoration(
                labelText:
                    _incoming ? l10n.paymentSheetFrom : l10n.paymentSheetTo),
            items: [
              for (final a in widget.others)
                DropdownMenuItem(
                    value: a.id,
                    child:
                        Text(a.displayName, overflow: TextOverflow.ellipsis)),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _otherId = v);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: rookNum(size: 20, color: c.bone),
            decoration: InputDecoration(
              labelText: l10n.txnFieldAmount,
              prefixText: '\$ ',
              prefixStyle: rookNum(size: 20, color: c.text3),
              errorText: _amountError ? l10n.amountInvalid : null,
            ),
            onChanged: (_) {
              if (_amountError) setState(() => _amountError = false);
            },
            onSubmitted: (_) => _save(),
          ),
          const SizedBox(height: 14),
          Text(l10n.paymentSheetNote,
              style: TextStyle(fontSize: 12, color: c.text3, height: 1.45)),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                    onPressed: _save, child: Text(l10n.paymentSheetSave)),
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
