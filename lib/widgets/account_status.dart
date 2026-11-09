import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../theme/app_theme.dart';
import '../util/relative_time.dart';
import 'status_rule.dart';

/// A balance older than this reads as stale even when its feed looks healthy.
const int staleAfterDays = 30;

/// The card number as a row shows it, or null when the account's name already
/// carries it (auto-created names do: "Capital One ••1111").
String? accountNumberLabel(Account account) {
  final last4 = account.last4;
  if (last4 == null || last4.isEmpty) return null;
  if (account.displayName.contains(last4)) return null;
  return '•••• $last4';
}

/// How an account's balance should read: its status rule, the reason in words,
/// and how loudly to show the name and the figure. The account rows and the
/// account screen both use this, so they never disagree. A balance that cannot
/// be trusted must not read like a current one: its figure drops to a muted
/// tone and the reason turns amber or red.
class AccountStatus {
  const AccountStatus({
    required this.rule,
    required this.label,
    required this.labelColor,
    required this.nameColor,
    required this.amountColor,
  });

  final RowStatus rule;
  final String label;
  final Color labelColor;
  final Color nameColor;
  final Color amountColor;

  factory AccountStatus.of(BuildContext context, Account account) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final observedAt = account.lastObservationAt;

    if (!account.hasBalance) {
      // Never configured is not broken, just neutral: no alarm on first run.
      return AccountStatus(
        rule: RowStatus.neutral,
        label: l10n.accountStatusNoBalance,
        labelColor: c.text3,
        nameColor: c.text2,
        amountColor: c.text3,
      );
    }
    if (account.lastObservationManual && observedAt != null) {
      final fresh = daysSince(observedAt) < staleAfterDays;
      return AccountStatus(
        rule: fresh ? RowStatus.confirmed : RowStatus.provisional,
        label: l10n.accountStatusSetByYou(relativeTime(l10n, observedAt)),
        labelColor: fresh ? c.text3 : c.uncertain,
        nameColor: c.bone,
        amountColor: fresh ? c.bone : c.text2,
      );
    }
    if (account.feedHealth == FeedHealth.silent && observedAt != null) {
      // A feed that was working and went quiet is broken (red).
      return AccountStatus(
        rule: RowStatus.broken,
        label: l10n.accountStatusNoEmail(daysSince(observedAt)),
        labelColor: c.broken,
        nameColor: c.text2,
        amountColor: c.text3,
      );
    }
    final confirmedAt = account.lastConfirmedAt;
    if (confirmedAt == null) {
      return AccountStatus(
        rule: RowStatus.provisional,
        label: l10n.accountStatusNotConfirmed,
        labelColor: c.uncertain,
        nameColor: c.bone,
        amountColor: c.text2,
      );
    }
    final days = daysSince(confirmedAt);
    if (days >= staleAfterDays || account.feedHealth == FeedHealth.stale) {
      return AccountStatus(
        rule: RowStatus.provisional,
        label: l10n.accountStaleWarning(days),
        labelColor: c.uncertain,
        nameColor: c.bone,
        amountColor: c.text2,
      );
    }
    return AccountStatus(
      rule: RowStatus.confirmed,
      label: l10n.accountStatusConfirmed(relativeTime(l10n, confirmedAt)),
      labelColor: c.text3,
      nameColor: c.bone,
      amountColor: c.bone,
    );
  }
}
