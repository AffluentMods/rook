import 'package:flutter/material.dart';

import '../models/account.dart';
import '../theme/app_theme.dart';
import 'account_status.dart';
import 'money_text.dart';
import 'status_rule.dart';

/// One account as a status-rule row: the name, its status in words, and the
/// balance in mono. The card number joins the second line only when the name
/// does not already carry it. An account with no balance shows no figure at
/// all rather than one that would read as current.
class AccountCard extends StatelessWidget {
  const AccountCard(
      {super.key, required this.account, this.onTap, this.onLongPress});

  final Account account;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = context.rook;
    final status = AccountStatus.of(context, account);
    final number = accountNumberLabel(account);

    return StatusRule(
      status: status.rule,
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
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: status.nameColor),
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text.rich(
                  TextSpan(children: [
                    if (number != null)
                      TextSpan(
                          text: '$number  ·  ',
                          style: TextStyle(color: c.text3)),
                    TextSpan(
                        text: status.label,
                        style: TextStyle(color: status.labelColor)),
                  ]),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
          if (account.hasBalance) ...[
            const SizedBox(width: 12),
            MoneyText(account.currentBalanceCents,
                currency: account.currency, color: status.amountColor),
          ],
        ],
      ),
    );
  }
}
