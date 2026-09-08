import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../theme/app_theme.dart';
import '../util/relative_time.dart';
import 'money_text.dart';
import 'status_rule.dart';

const int _staleThresholdDays = 30;

/// Maps an account's expected anchor cadence to a short label: weekly for Sound
/// CU, monthly for the cards, or no anchor for an account with no balance feed.
String _cadenceLabel(AppLocalizations l10n, int? expectedAnchorDays) {
  if (expectedAnchorDays == null) return l10n.accountCadenceNone;
  if (expectedAnchorDays <= 7) return l10n.accountCadenceWeekly;
  return l10n.accountCadenceMonthly;
}

/// One account as a status-rule row: name, feed configuration in the secondary
/// line, balance in mono. A stale or unconfigured account must not read like a
/// current one, so its balance drops to a muted tone and the reason goes amber
/// or red.
class AccountCard extends StatelessWidget {
  const AccountCard(
      {super.key, required this.account, this.onTap, this.onLongPress});

  final Account account;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;

    final confirmedAt = account.lastConfirmedAt;
    final days = confirmedAt == null ? null : daysSince(confirmedAt);
    final health = account.feedHealth;

    RowStatus status;
    Color amountColor;
    Color primaryColor = c.bone;
    Color secondaryColor = c.text3;
    String secondary;

    if (health == FeedHealth.silent) {
      // A feed that was working and went dead is broken (red).
      status = RowStatus.broken;
      amountColor = c.text3;
      primaryColor = c.text2;
      secondaryColor = c.broken;
      secondary = l10n.feedHealthSilent.toLowerCase();
    } else if (health == FeedHealth.unconfigured) {
      // Never configured is not broken, just neutral: no alarm on first run.
      status = RowStatus.neutral;
      amountColor = c.text3;
      primaryColor = c.text2;
      secondaryColor = c.text3;
      secondary = l10n.accountUnconfiguredShort;
    } else if (confirmedAt == null ||
        (days != null && days >= _staleThresholdDays) ||
        health == FeedHealth.stale) {
      status = RowStatus.provisional;
      amountColor = c.text2;
      secondaryColor = c.uncertain;
      secondary = confirmedAt == null
          ? l10n.accountNeverConfirmed
          : l10n.accountStaleWarning(days ?? 0);
    } else {
      status = RowStatus.confirmed;
      amountColor = c.bone;
      secondary = l10n.accountLastConfirmed(relativeTime(l10n, confirmedAt));
    }

    return StatusRule(
      status: status,
      onTap: onTap,
      onLongPress: onLongPress,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  account.displayName,
                  style: theme.textTheme.bodyMedium?.copyWith(color: primaryColor),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    if (account.last4 != null && account.last4!.isNotEmpty)
                      TextSpan(
                        text: '•••• ${account.last4}  ·  ',
                        style: TextStyle(color: c.text3),
                      ),
                    TextSpan(
                        text: '${_cadenceLabel(l10n, account.expectedAnchorDays)}  ·  ',
                        style: TextStyle(color: c.text3)),
                    TextSpan(
                        text: secondary, style: TextStyle(color: secondaryColor)),
                  ]),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          if (account.isConfigured)
            MoneyText(account.currentBalanceCents,
                currency: account.currency, color: amountColor)
          else
            Text('—', style: rookNum(size: 14, color: c.text3)),
        ],
      ),
    );
  }
}
