import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';
import 'money_text.dart';
import 'status_rule.dart';

/// The status rule a transaction carries.
RowStatus txnStatusOf(LedgerTransaction t) {
  if (t.isTransfer) return RowStatus.transfer;
  if (t.isAdjustment) return RowStatus.unattributed;
  if (t.status == TxnStatus.provisional) return RowStatus.provisional;
  if (t.amountCents > 0) return RowStatus.inflow;
  return RowStatus.confirmed;
}

/// A transaction's amount color, by its status: color only ever speaks about
/// money, so a purchase is bone, money in is green and an adjustment amber.
Color txnAmountColor(RookColors c, RowStatus status) {
  switch (status) {
    case RowStatus.inflow:
      return c.inflow;
    case RowStatus.unattributed:
      return c.uncertain;
    case RowStatus.transfer:
      return c.text3;
    case RowStatus.provisional:
      return c.text2;
    default:
      return c.bone;
  }
}

/// Whether a positive amount carries a plus: money in, and an adjustment,
/// which can go either way and says so.
bool txnShowsPlus(RowStatus status) =>
    status == RowStatus.inflow || status == RowStatus.unattributed;

/// A transaction's title: the merchant, or for a reconcile adjustment what the
/// adjustment is, in words.
String txnTitle(AppLocalizations l10n, LedgerTransaction t) {
  if (t.isAdjustment) {
    switch (t.merchant) {
      case AdjustmentKind.opening:
        return l10n.txnTitleOpening;
      case AdjustmentKind.manual:
        return l10n.txnTitleBalanceSet;
      default:
        return l10n.txnTitleUnexplained;
    }
  }
  return t.merchantDisplay ?? categoryLabel(l10n, t.category);
}

/// One transaction as a status-rule row. Provisional rows drop to muted text,
/// so certainty reads at a glance. The time sits under the amount, which
/// leaves the second line room for the category and the account.
class TxnRow extends StatelessWidget {
  const TxnRow({
    super.key,
    required this.txn,
    this.account,
    this.showAccount = true,
    this.onTap,
  });

  final LedgerTransaction txn;
  final Account? account;

  /// False where every row is the same account, such as its own screen.
  final bool showAccount;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final status = txnStatusOf(txn);
    final isProvisional = status == RowStatus.provisional;

    // The category leads the second line, italic amber when it came from the
    // catch-all so a rule gap is visible; the account follows.
    final showCategory = !txn.isTransfer && !txn.isAdjustment;
    final tail = [
      if (showAccount && account != null) account!.displayName,
      if (txn.showsAsPending) l10n.txnPending.toLowerCase(),
    ].join(' · ');
    // The alert's real clock time, which tells two same-day purchases apart.
    // Rows with no real time (a stated date only) show none rather than noon.
    final observed = txn.observedAt;
    final time =
        observed == null ? null : DateFormat.jm().format(observed.toLocal());

    return StatusRule(
      status: status,
      onTap: onTap,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  txnTitle(l10n, txn),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: isProvisional ? c.text2 : c.bone,
                    fontWeight: FontWeight.w400,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
                if (txn.detail != null) ...[
                  const SizedBox(height: 2),
                  Text(txn.detail!,
                      style: TextStyle(fontSize: 12, color: c.text3),
                      overflow: TextOverflow.ellipsis),
                ],
                if (showCategory || tail.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  _SecondaryLine(
                    category: showCategory
                        ? categoryLabel(l10n, txn.category)
                        : null,
                    defaulted: txn.isDefaultedCategory,
                    tail: tail,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MoneyText(txn.amountCents,
                  currency: txn.currency,
                  color: txnAmountColor(c, status),
                  plusForPositive: txnShowsPlus(status)),
              if (time != null) ...[
                const SizedBox(height: 2),
                Text(time, style: TextStyle(fontSize: 11, color: c.text3)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// The second line under a transaction: the category (italic amber when it
/// was defaulted) followed by the account and whether it is pending.
class _SecondaryLine extends StatelessWidget {
  const _SecondaryLine({
    required this.category,
    required this.defaulted,
    required this.tail,
  });

  final String? category;
  final bool defaulted;
  final String tail;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    final base = TextStyle(fontSize: 11, color: c.text3);
    return RichText(
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: base, children: [
        if (category != null)
          TextSpan(
            text: category,
            style: defaulted
                ? base.copyWith(
                    color: c.uncertain, fontStyle: FontStyle.italic)
                : base,
          ),
        if (category != null && tail.isNotEmpty) const TextSpan(text: ' · '),
        if (tail.isNotEmpty) TextSpan(text: tail),
      ]),
    );
  }
}
