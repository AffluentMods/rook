import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/category.dart';
import '../models/transaction.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';
import 'money_text.dart';
import 'record_payment_sheet.dart';
import 'section_label.dart';
import 'transaction_form_sheet.dart';
import 'txn_row.dart';

/// A category choice: the category and whether to remember it for every
/// transaction of this merchant.
class CategoryCorrection {
  const CategoryCorrection(this.category, this.applyToMerchant);
  final Category category;
  final bool applyToMerchant;
}

enum TxnSheetAction { recategorize, edit, remove, explain }

/// What the person chose on the sheet, carried out by [openTransaction] once
/// the sheet has closed, so no sheet ever opens on top of another.
class TxnSheetResult {
  const TxnSheetResult(this.action, [this.correction]);
  final TxnSheetAction action;
  final CategoryCorrection? correction;
}

/// Opens [txn]'s sheet and carries out what was chosen there.
Future<void> openTransaction(
  BuildContext context,
  WidgetRef ref,
  LedgerTransaction txn, {
  String? accountName,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  final refresh = editRefresher(ref);
  final repo = await ref.read(repositoryProvider.future);
  final merchant = txn.merchant;
  final count = (merchant != null && merchant.isNotEmpty)
      ? repo.merchantCorrectionCount(merchant)
      : 1;
  if (!context.mounted) return;

  final result = await showModalBottomSheet<TxnSheetResult>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    useSafeArea: true,
    backgroundColor: context.rook.ink2,
    builder: (context) => TransactionSheet(
        txn: txn, merchantCount: count, accountName: accountName),
  );
  if (result == null || !context.mounted) return;

  try {
    switch (result.action) {
      case TxnSheetAction.recategorize:
        final correction = result.correction!;
        repo.correctCategory(
          txn.id,
          correction.category,
          applyToMerchant: correction.applyToMerchant,
          merchantNorm: merchant,
        );
        await refresh();
        messenger.showSnackBar(SnackBar(content: Text(l10n.txnSaved)));
      case TxnSheetAction.edit:
        await showTransactionForm(context, ref, editing: txn);
      case TxnSheetAction.explain:
        await showRecordPaymentSheet(context, ref, txn);
      case TxnSheetAction.remove:
        final previous = repo.removeTransaction(txn.id);
        await refresh();
        messenger.showSnackBar(SnackBar(
          content: Text(l10n.txnRemoved),
          action: SnackBarAction(
            label: l10n.actionUndo,
            onPressed: () async {
              repo.restoreTransaction(txn.id, previous);
              await refresh();
            },
          ),
        ));
    }
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}

/// A transaction up close: what it was, where it came from, and what can be
/// done with it.
///
/// Changing a category is not editing one row: with the toggle on it writes a
/// permanent merchant override that beats the rule table and re-categorizes
/// history, and the sheet says so. The raw descriptor is shown so a
/// mis-normalization is visible here rather than nowhere. Transfer and
/// unattributed are never offered, because the matcher and the reconciler
/// assign them, not the person. A reconcile adjustment explains itself and is
/// not edited: it is what keeps the ledger equal to the stated balance.
class TransactionSheet extends StatefulWidget {
  const TransactionSheet({
    super.key,
    required this.txn,
    required this.merchantCount,
    this.accountName,
  });

  final LedgerTransaction txn;

  /// How many transactions carry this merchant, for the blast-radius line.
  final int merchantCount;

  final String? accountName;

  @override
  State<TransactionSheet> createState() => _TransactionSheetState();
}

class _TransactionSheetState extends State<TransactionSheet> {
  late Category _selected;
  late bool _applyToMerchant;

  LedgerTransaction get _txn => widget.txn;
  Category? get _current => Category.fromSlug(_txn.category);
  String? get _merchant => _txn.merchant;
  bool get _categorizable => !_txn.isTransfer && !_txn.isAdjustment;

  @override
  void initState() {
    super.initState();
    _selected = _current ?? Category.entertainment;
    _applyToMerchant = _merchant != null && _merchant!.isNotEmpty;
  }

  void _close([TxnSheetResult? result]) => Navigator.of(context).pop(result);

  void _save() => _close(TxnSheetResult(
        TxnSheetAction.recategorize,
        CategoryCorrection(_selected, _applyToMerchant && _merchant != null),
      ));

  String? _sourceLabel(AppLocalizations l10n) {
    switch (_txn.source) {
      case TxnSource.email:
        return l10n.txnSourceEmail;
      case TxnSource.push:
        return l10n.txnSourcePush;
      case TxnSource.manual:
        return l10n.txnSourceManual;
      case TxnSource.import:
        return l10n.txnSourceImport;
      case TxnSource.unattributed:
      case TxnSource.unknown:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final status = txnStatusOf(_txn);
    // The issuer's own descriptor, when it says more than the cleaned name.
    final raw = _txn.merchantRaw;
    final showRaw = raw != null &&
        raw.toLowerCase() != (_txn.merchant ?? '').toLowerCase();

    final day = (_txn.observedAt ?? _txn.occurredAt).toLocal();
    final dateFormat = day.year == DateTime.now().year
        ? DateFormat('EEE d MMM')
        : DateFormat('EEE d MMM y');
    final when = _txn.observedAt == null
        ? dateFormat.format(day)
        : '${dateFormat.format(day)}, ${DateFormat.jm().format(day)}';
    final meta = [when, ?widget.accountName].join(' · ');
    final source = [
      ?_sourceLabel(l10n),
      if (_txn.showsAsPending) l10n.txnPending.toLowerCase(),
    ].join(' · ');

    final note = _txn.isAdjustment
        ? (_txn.merchant == AdjustmentKind.manual
            ? l10n.txnManualAdjustmentNote
            : l10n.txnAdjustmentNote)
        : (_txn.isTransfer ? l10n.txnTransferNote : null);

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(txnTitle(l10n, _txn),
                        style: theme.textTheme.titleMedium),
                    if (showRaw) ...[
                      const SizedBox(height: 2),
                      Text(raw, style: rookNum(size: 11, color: c.text3)),
                    ],
                    const SizedBox(height: 6),
                    Text(meta, style: TextStyle(fontSize: 12, color: c.text2)),
                    if (source.isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(source,
                          style: TextStyle(fontSize: 12, color: c.text3)),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              MoneyText(_txn.amountCents,
                  currency: _txn.currency,
                  size: 18,
                  weight: FontWeight.w500,
                  color: txnAmountColor(c, status),
                  plusForPositive: txnShowsPlus(status)),
            ],
          ),
          if (note != null) ...[
            const SizedBox(height: 14),
            Text(note,
                style: TextStyle(fontSize: 13, color: c.text2, height: 1.45)),
          ],
          if (canExplainAsPayment(_txn)) ...[
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton.icon(
                onPressed: () =>
                    _close(const TxnSheetResult(TxnSheetAction.explain)),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: Text(l10n.txnExplainPayment),
              ),
            ),
          ],
          if (!_txn.isAdjustment) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () =>
                      _close(const TxnSheetResult(TxnSheetAction.edit)),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(l10n.txnEditDetails),
                ),
                OutlinedButton.icon(
                  onPressed: () =>
                      _close(const TxnSheetResult(TxnSheetAction.remove)),
                  icon: const Icon(Icons.delete_outline, size: 18),
                  label: Text(l10n.txnRemove),
                ),
              ],
            ),
          ],
          if (_categorizable) ...[
            const SizedBox(height: 22),
            SectionLabel(l10n.txnFieldCategory),
            if (_txn.isDefaultedCategory) ...[
              const SizedBox(height: 4),
              Text(l10n.categoryFrom,
                  style: TextStyle(
                      fontSize: 12,
                      color: c.uncertain,
                      fontStyle: FontStyle.italic)),
            ],
            const SizedBox(height: 8),
            for (final cat in Category.selectable)
              _CategoryOption(
                label: categoryName(l10n, cat),
                selected: cat == _selected,
                isCurrent: cat == _current,
                currentTag: l10n.correctionCurrentTag,
                onTap: () => setState(() => _selected = cat),
              ),
            if (_merchant != null && _merchant!.isNotEmpty) ...[
              const SizedBox(height: 14),
              _RememberToggle(
                merchant: _merchant!,
                count: widget.merchantCount,
                value: _applyToMerchant,
                onChanged: (v) => setState(() => _applyToMerchant = v),
              ),
            ],
            const SizedBox(height: 18),
            Row(
              children: [
                Expanded(
                  child: FilledButton(
                      onPressed: _save, child: Text(l10n.actionSave)),
                ),
                const SizedBox(width: 8),
                OutlinedButton(
                    onPressed: () => _close(),
                    child: Text(l10n.actionCancel)),
              ],
            ),
          ] else ...[
            const SizedBox(height: 18),
            OutlinedButton(
                onPressed: () => _close(), child: Text(l10n.actionClose)),
          ],
        ],
      ),
    );
  }
}

class _CategoryOption extends StatelessWidget {
  const _CategoryOption({
    required this.label,
    required this.selected,
    required this.isCurrent,
    required this.currentTag,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isCurrent;
  final String currentTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          margin: const EdgeInsets.only(bottom: 1),
          padding: const EdgeInsets.fromLTRB(11, 10, 4, 10),
          decoration: BoxDecoration(
            color: selected ? c.ink3 : Colors.transparent,
            border: Border(
              left: BorderSide(color: selected ? c.bone : c.line, width: 2),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14, color: selected ? c.bone : c.text2)),
              ),
              if (isCurrent)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Text(currentTag,
                      style: TextStyle(fontSize: 11, color: c.text3)),
                ),
              if (selected) Icon(Icons.check, size: 16, color: c.bone),
            ],
          ),
        ),
      ),
    );
  }
}

class _RememberToggle extends StatelessWidget {
  const _RememberToggle({
    required this.merchant,
    required this.count,
    required this.value,
    required this.onChanged,
  });

  final String merchant;
  final int count;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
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
                Text(l10n.correctionRemember(merchant),
                    style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 2),
                Text(l10n.correctionBlastRadius(count),
                    style: TextStyle(
                        fontSize: 12, color: c.text3, height: 1.45)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
