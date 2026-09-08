import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../theme/app_theme.dart';
import 'status_rule.dart';

/// The amber banner shown above the fold when accounts need reconciling. It
/// sits over the net worth figure because an unreconciled account changes how
/// much that figure can be trusted.
class DriftBanner extends StatelessWidget {
  const DriftBanner({super.key, required this.affectedCount, this.onReview});

  final int affectedCount;
  final VoidCallback? onReview;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;

    return StatusRule(
      status: RowStatus.unattributed,
      background: c.ink1,
      padding: const EdgeInsets.fromLTRB(11, 10, 12, 10),
      onTap: onReview,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.driftBannerBody(affectedCount),
                    style: theme.textTheme.bodyMedium?.copyWith(fontSize: 13)),
                const SizedBox(height: 2),
                Text(l10n.driftBannerTitle,
                    style: theme.textTheme.bodySmall
                        ?.copyWith(fontSize: 12, color: c.text3)),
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
