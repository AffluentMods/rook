import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/category.dart';
import '../models/transaction.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';
import '../util/money.dart';

/// What the form returns: the transaction as the person described it.
class _TxnFormResult {
  const _TxnFormResult({
    required this.accountId,
    required this.amountCents,
    required this.merchant,
    required this.when,
    required this.observed,
    required this.dateChanged,
    this.category,
  });

  final int accountId;

  /// Signed: negative for money spent.
  final int amountCents;
  final String merchant;
  final DateTime when;

  /// A real clock time when the date is today, else null: a past date has no
  /// time worth showing.
  final DateTime? observed;
  final bool dateChanged;
  final Category? category;
}

/// When a transaction dated [day] happened, for the ledger: now when it is
/// today, otherwise noon, the time stated dates already use.
DateTime _occurredOn(DateTime day) {
  final now = DateTime.now();
  return DateUtils.isSameDay(day, now)
      ? now
      : DateTime(day.year, day.month, day.day, 12);
}

/// Adds a transaction by hand, or corrects [editing]'s amount, date and name.
/// [accountId] picks the account a new one starts on.
Future<void> showTransactionForm(
  BuildContext context,
  WidgetRef ref, {
  LedgerTransaction? editing,
  int? accountId,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final refresh = editRefresher(ref);
  final accounts = [
    for (final a in ref.read(accountsProvider).valueOrNull ?? const <Account>[])
      if (a.isActive || a.id == editing?.accountId) a
  ];
  if (accounts.isEmpty) return;
  final startOn = editing?.accountId ?? accountId ?? accounts.first.id;
  final localeName = Localizations.localeOf(context).toString();

  final result = await showModalBottomSheet<_TxnFormResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: context.rook.ink2,
    builder: (context) => _TxnForm(
      accounts: accounts,
      accountId: accounts.any((a) => a.id == startOn)
          ? startOn
          : accounts.first.id,
      editing: editing,
      localeName: localeName,
    ),
  );
  if (result == null) return;

  try {
    final repo = await ref.read(repositoryProvider.future);
    if (editing == null) {
      repo.addTransaction(
        accountId: result.accountId,
        amountCents: result.amountCents,
        occurredAt: result.when,
        observedAt: result.observed,
        merchant: result.merchant,
        category: result.category,
      );
    } else {
      repo.editTransaction(
        editing.id,
        amountCents: result.amountCents,
        occurredAt: result.dateChanged ? result.when : null,
        merchant: result.merchant,
      );
    }
    await refresh();
    messenger.showSnackBar(SnackBar(
        content: Text(editing == null ? l10n.txnAdded : l10n.txnSaved)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}

class _TxnForm extends StatefulWidget {
  const _TxnForm({
    required this.accounts,
    required this.accountId,
    required this.localeName,
    this.editing,
  });

  final List<Account> accounts;
  final int accountId;
  final String localeName;
  final LedgerTransaction? editing;

  @override
  State<_TxnForm> createState() => _TxnFormState();
}

class _TxnFormState extends State<_TxnForm> {
  late final TextEditingController _amount;
  late final TextEditingController _merchant;
  late bool _spent;
  late DateTime _day;
  late final DateTime _originalDay;
  late int _accountId;
  Category? _category;
  bool _amountError = false;
  bool _merchantError = false;

  LedgerTransaction? get _editing => widget.editing;

  @override
  void initState() {
    super.initState();
    final e = _editing;
    _spent = e == null || e.amountCents <= 0;
    _amount = TextEditingController(
        text: e == null
            ? ''
            : Money.formatDecimal(e.amountCents.abs(),
                localeName: widget.localeName));
    _merchant = TextEditingController(text: e?.merchantDisplay ?? '');
    final start = (e?.occurredAt ?? DateTime.now()).toLocal();
    _day = DateTime(start.year, start.month, start.day);
    _originalDay = _day;
    _accountId = widget.accountId;
  }

  @override
  void dispose() {
    _amount.dispose();
    _merchant.dispose();
    super.dispose();
  }

  Account get _account =>
      widget.accounts.firstWhere((a) => a.id == _accountId);

  bool get _dateChanged => _day != _originalDay;

  /// When the transaction would sit in the ledger, as saved.
  DateTime get _when => (_editing != null && !_dateChanged)
      ? _editing!.occurredAt
      : _occurredOn(_day);

  /// Whether the date falls before the account's latest balance, in which case
  /// the transaction does not move the balance: that balance already counts
  /// whatever happened before it.
  bool get _beforeBalance {
    final balanceAt = _account.lastObservationAt;
    return balanceAt != null && !_when.isAfter(balanceAt);
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day,
      firstDate: DateTime(now.year - 5),
      lastDate: now,
    );
    if (picked != null) setState(() => _day = picked);
  }

  void _submit() {
    final cents = Money.parseCents(_amount.text);
    final name = _merchant.text.trim();
    setState(() {
      _amountError = cents == null || cents == 0;
      _merchantError = name.isEmpty;
    });
    if (_amountError || _merchantError) return;
    final magnitude = cents!.abs();
    Navigator.of(context).pop(_TxnFormResult(
      accountId: _accountId,
      amountCents: _spent ? -magnitude : magnitude,
      merchant: name,
      when: _when,
      observed:
          DateUtils.isSameDay(_day, DateTime.now()) ? _occurredOn(_day) : null,
      dateChanged: _dateChanged,
      category: _category,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final adding = _editing == null;

    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(adding ? l10n.txnAdd : l10n.txnEditTitle,
              style: theme.textTheme.titleMedium),
          const SizedBox(height: 18),
          SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: true, label: Text(l10n.txnSpent)),
              ButtonSegment(value: false, label: Text(l10n.txnReceived)),
            ],
            selected: {_spent},
            showSelectedIcon: false,
            onSelectionChanged: (s) => setState(() => _spent = s.first),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _amount,
            autofocus: adding,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.next,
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
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _merchant,
            textCapitalization: TextCapitalization.words,
            textInputAction: TextInputAction.done,
            decoration: InputDecoration(
              labelText: l10n.txnFieldMerchant,
              errorText: _merchantError ? l10n.txnMerchantRequired : null,
            ),
            onChanged: (_) {
              if (_merchantError) setState(() => _merchantError = false);
            },
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 12),
          InkWell(
            onTap: _pickDate,
            borderRadius: BorderRadius.circular(6),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: l10n.txnFieldDate,
                suffixIcon: const Icon(Icons.calendar_today_outlined, size: 18),
              ),
              child: Text(DateFormat.yMMMEd().format(_day)),
            ),
          ),
          if (adding) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              initialValue: _accountId,
              dropdownColor: c.ink3,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.txnFieldAccount),
              items: [
                for (final a in widget.accounts)
                  DropdownMenuItem(
                      value: a.id,
                      child: Text(a.displayName,
                          overflow: TextOverflow.ellipsis)),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _accountId = v);
              },
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<Category?>(
              initialValue: _category,
              dropdownColor: c.ink3,
              isExpanded: true,
              decoration: InputDecoration(labelText: l10n.txnFieldCategory),
              items: [
                DropdownMenuItem<Category?>(
                    value: null, child: Text(l10n.txnCategoryAutomatic)),
                for (final cat in Category.selectable)
                  DropdownMenuItem<Category?>(
                      value: cat, child: Text(categoryName(l10n, cat))),
              ],
              onChanged: (v) => setState(() => _category = v),
            ),
          ],
          if (_beforeBalance) ...[
            const SizedBox(height: 12),
            Text(l10n.txnBeforeBalanceNote,
                style: TextStyle(fontSize: 12, color: c.text2, height: 1.45)),
          ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: _submit,
                  child: Text(adding ? l10n.txnAdd : l10n.txnSaveChanges),
                ),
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
