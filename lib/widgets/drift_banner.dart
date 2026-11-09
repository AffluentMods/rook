import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../theme/app_theme.dart';
import 'status_rule.dart';

/// The amber banner above the fold when balances are out of date. It sits over
/// the net worth figure because an out-of-date balance changes how much that
/// figure can be trusted, and it names the accounts so the fix is one tap
/// away: open the account and update its balance.
class DriftBanner extends StatelessWidget {
  const DriftBanner({super.key, required this.accounts, this.onReview});

  final List<Account> accounts;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;

    return StatusRule(
      status: RowStatus.unattributed,
      background: c.ink1,
      padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
      onTap: onReview,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.driftBannerBody(accounts.length),
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 14)),
                const SizedBox(height: 3),
                Text(accounts.map((a) => a.displayName).join(', '),
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontSize: 12, color: c.text3),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          if (onReview != null)
            Icon(Icons.chevron_right, size: 18, color: c.text3),
        ],
      ),
    );
  }
}
