import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/queue_item.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/relative_time.dart';
import '../widgets/empty_view.dart';
import '../widgets/error_view.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/status_rule.dart';

/// The review queue. The screen no shipping finance app has: every silent
/// failure surfaces here with a concrete action.
class QueueScreen extends ConsumerWidget {
  const QueueScreen({super.key});

  Future<void> _refresh(WidgetRef ref) => runSync(ref);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final queueAsync = ref.watch(queueProvider);

    return Scaffold(
      appBar: AppBar(
        title: Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(l10n.queueTitle),
            const SizedBox(width: 8),
            if (queueAsync.valueOrNull != null)
              Text(l10n.queueOpenCount(queueAsync.value!.length),
                  style: rookNum(size: 13, color: c.text3)),
          ],
        ),
      ),
      body: RefreshIndicator(
        color: c.bone,
        onRefresh: () => _refresh(ref),
        child: queueAsync.when(
          skipLoadingOnRefresh: true,
          loading: () => Center(child: CircularProgressIndicator(color: c.text3)),
          error: (_, _) =>
              ScrollFill(child: ErrorView(onRetry: () => _refresh(ref))),
          data: (items) {
            if (items.isEmpty) {
              return ScrollFill(
                child: EmptyView(
                    icon: Icons.check, message: l10n.queueEmpty),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
              itemCount: items.length,
              separatorBuilder: (_, _) => const SizedBox(height: 10),
              itemBuilder: (context, i) => _QueueCard(item: items[i]),
            );
          },
        ),
      ),
    );
  }
}

String queueKindLabel(AppLocalizations l10n, QueueKind kind) {
  switch (kind) {
    case QueueKind.parseFailure:
      return l10n.queueKindParseFailure;
    case QueueKind.unmatchedTransfer:
      return l10n.queueKindUnmatchedTransfer;
    case QueueKind.boundaryAmbiguous:
      return l10n.queueKindBoundaryAmbiguous;
    case QueueKind.feedSilent:
      return l10n.queueKindFeedSilent;
    case QueueKind.unattributed:
      return l10n.queueKindUnattributed;
    case QueueKind.unknown:
      return l10n.errorGeneric;
  }
}

IconData _kindIcon(QueueKind kind) {
  switch (kind) {
    case QueueKind.parseFailure:
      return Icons.report_gmailerrorred_outlined;
    case QueueKind.unmatchedTransfer:
      return Icons.swap_horiz;
    case QueueKind.boundaryAmbiguous:
      return Icons.compare_arrows;
    case QueueKind.feedSilent:
      return Icons.wifi_off;
    case QueueKind.unattributed:
      return Icons.trending_down;
    case QueueKind.unknown:
      return Icons.help_outline;
  }
}

RowStatus _kindStatus(QueueKind kind) =>
    kind == QueueKind.parseFailure ? RowStatus.broken : RowStatus.unattributed;

class _QueueCard extends ConsumerStatefulWidget {
  const _QueueCard({required this.item});
  final QueueItem item;

  @override
  ConsumerState<_QueueCard> createState() => _QueueCardState();
}

class _QueueCardState extends ConsumerState<_QueueCard> {
  bool _resolving = false;

  Future<void> _resolve() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _resolving = true);
    try {
      final repo = await ref.read(repositoryProvider.future);
      repo.resolveQueue(widget.item.id);
      ref.read(refreshTickProvider.notifier).state++;
      messenger.showSnackBar(SnackBar(content: Text(l10n.queueResolved)));
    } catch (_) {
      if (mounted) setState(() => _resolving = false);
      messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final item = widget.item;
    final kindColor =
        item.kind == QueueKind.parseFailure ? c.broken : c.uncertain;

    return StatusRule(
      status: _kindStatus(item.kind),
      background: c.ink1,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(_kindIcon(item.kind), size: 14, color: kindColor),
              const SizedBox(width: 6),
              Text(queueKindLabel(l10n, item.kind).toLowerCase(),
                  style: TextStyle(
                      fontSize: 11, color: kindColor, letterSpacing: 0.4)),
              const Spacer(),
              Text(relativeTime(l10n, item.createdAt),
                  style: TextStyle(fontSize: 11, color: c.text3)),
            ],
          ),
          const SizedBox(height: 7),
          Text(item.summary,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(fontSize: 13, color: c.bone)),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: _resolving ? null : _resolve,
              child: _resolving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2))
                  : Text(l10n.queueResolve),
            ),
          ),
        ],
      ),
    );
  }
}
