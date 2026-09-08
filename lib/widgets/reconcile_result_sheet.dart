import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/reconcile_result.dart';
import '../theme/app_theme.dart';
import 'money_text.dart';
import 'section_label.dart';
import 'status_rule.dart';

/// Presents the reconcile result sheet for [result]. Returns when dismissed.
Future<void> showReconcileResultSheet(
    BuildContext context, ReconcileResult result) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.rook.ink2,
    builder: (context) => _ReconcileResultSheet(result: result),
  );
}

/// The moment the app exists for: a balance landed, drift was computed, and this
/// shows the arithmetic in full so the drift figure is derivable rather than
/// asserted. The opening variant is deliberately neutral, never amber, because a
/// large first adjustment is correct behavior and colouring it as drift would
/// train the eye to ignore the colour that matters.
class _ReconcileResultSheet extends StatelessWidget {
  const _ReconcileResultSheet({required this.result});
  final ReconcileResult result;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _header(context, l10n, theme, c),
            const SizedBox(height: 16),
            if (result.isOpening)
              ..._openingBody(context, l10n, c)
            else
              ..._routineBody(context, l10n, c),
            const SizedBox(height: 18),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(
                  result.isOpening ? l10n.reconcileSetOpening : l10n.reconcileDone),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, AppLocalizations l10n, ThemeData theme,
      RookColors c) {
    final badgeColor = result.isOpening ? c.text2 : c.inflow;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(result.isOpening ? Icons.flag_outlined : Icons.check,
                size: 15, color: badgeColor),
            const SizedBox(width: 7),
            Text(
              result.isOpening ? l10n.reconcileBadgeOpening : l10n.reconcileBadgeDone,
              style: TextStyle(
                  fontSize: 11, color: badgeColor, letterSpacing: 0.5),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(result.accountName, style: theme.textTheme.titleMedium),
        const SizedBox(height: 2),
        Text(
          result.isOpening
              ? l10n.reconcileFirstBalance
              : '${_range(result)} · ${l10n.reconcileWindow(result.windowDays)}',
          style: rookNum(size: 12, color: c.text3),
        ),
      ],
    );
  }

  String _range(ReconcileResult r) {
    final f = DateFormat('d MMM');
    return '${f.format(r.windowStart)} - ${f.format(r.windowEnd)}';
  }

  List<Widget> _routineBody(
      BuildContext context, AppLocalizations l10n, RookColors c) {
    return [
      _kv(context, l10n.reconcileLineOpeningBalance, result.openingBalanceCents),
      _kv(context, l10n.reconcileLineActivity, result.activityCents, signed: true),
      _kv(context, l10n.reconcileLineExpected, result.expectedCents),
      _kv(context, l10n.reconcileLineObserved, result.observedCents),
      _kv(context, l10n.reconcileLineDrift, result.driftCents,
          signed: true, color: c.uncertain),
      const SizedBox(height: 18),
      SectionLabel(l10n.reconcileWhatChanged),
      const SizedBox(height: 6),
      _changedRow(
        context,
        RowStatus.confirmed,
        l10n.reconcileTxnsConfirmed(result.confirmedCount),
        l10n.reconcileNowVerified,
      ),
      if (result.unattributedCents != 0)
        _changedRow(
          context,
          RowStatus.unattributed,
          l10n.reconcileUnattributedBooked,
          l10n.reconcileNoAction,
          amount: result.unattributedCents,
          amountColor: c.uncertain,
          titleColor: c.uncertain,
        ),
      const SizedBox(height: 18),
      SectionLabel(l10n.reconcileBaseline),
      const SizedBox(height: 8),
      _baselineChart(context),
      if (result.needsReview) ...[
        const SizedBox(height: 14),
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l10n.reconcileReviewInQueue),
        ),
      ],
    ];
  }

  List<Widget> _openingBody(
      BuildContext context, AppLocalizations l10n, RookColors c) {
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(11, 9, 11, 9),
        decoration: BoxDecoration(
          color: c.ink1,
          border: Border(left: BorderSide(color: c.lineStrong, width: 2)),
        ),
        child: Text(l10n.reconcileOpeningNote,
            style: TextStyle(fontSize: 12, color: c.text2, height: 1.5)),
      ),
      const SizedBox(height: 18),
      _kv(context, l10n.reconcileLedgerSays, result.expectedCents),
      _kv(context, l10n.reconcileBankSays, result.observedCents),
      _kv(context, l10n.reconcileOpeningAdjustment, result.driftCents,
          signed: true),
      const SizedBox(height: 18),
      SectionLabel(l10n.reconcileWhatChanged),
      const SizedBox(height: 6),
      _changedRow(
        context,
        RowStatus.confirmed,
        l10n.reconcileTxnsConfirmed(result.confirmedCount),
        l10n.reconcileNowVerified,
      ),
      _changedRow(
        context,
        RowStatus.neutral,
        l10n.reconcileOpeningBooked,
        l10n.reconcileOpeningExcluded,
        amount: result.driftCents,
        amountColor: c.text2,
        titleColor: c.text2,
      ),
      const SizedBox(height: 14),
      Text(l10n.reconcileNextCheck,
          style: TextStyle(fontSize: 12, color: c.text3, height: 1.5)),
    ];
  }

  Widget _kv(BuildContext context, String label, int cents,
      {bool signed = false, Color? color}) {
    final c = context.rook;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontSize: 13, color: color ?? c.text3)),
          MoneyText(cents,
              currency: result.currency,
              size: 13,
              color: color ?? c.bone,
              plusForPositive: signed),
        ],
      ),
    );
  }

  Widget _changedRow(BuildContext context, RowStatus status, String title,
      String subtitle,
      {int? amount, Color? amountColor, Color? titleColor}) {
    final c = context.rook;
    return StatusRule(
      status: status,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(fontSize: 14, color: titleColor ?? c.bone)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(fontSize: 11, color: c.text3)),
              ],
            ),
          ),
          if (amount != null) ...[
            const SizedBox(width: 12),
            MoneyText(amount,
                currency: result.currency,
                size: 14,
                color: amountColor ?? c.bone,
                plusForPositive: true),
          ],
        ],
      ),
    );
  }

  Widget _baselineChart(BuildContext context) {
    final c = context.rook;
    final values = result.driftBaseline;
    if (values.isEmpty) {
      return const SizedBox.shrink();
    }
    final maxV = values.map((v) => v.abs()).fold<int>(1, (a, b) => a > b ? a : b);
    return SizedBox(
      height: 34,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < values.length; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FractionallySizedBox(
                  heightFactor: (values[i].abs() / maxV).clamp(0.08, 1.0),
                  child: Container(
                    color: i == values.length - 1 ? c.bone : c.lineStronger,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
