import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../router.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card.dart';
import '../widgets/drift_banner.dart';
import '../widgets/error_view.dart';
import '../widgets/money_text.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/section_label.dart';
import '../widgets/spend_pie.dart';

/// The home screen: one enormous number, everything else a whisper.
class OverviewScreen extends ConsumerWidget {
  const OverviewScreen({super.key});

  Future<void> _refresh(WidgetRef ref) async {
    await runSync(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final accountsAsync = ref.watch(accountsProvider);
    final queueCount = ref.watch(queueProvider).valueOrNull?.length ?? 0;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Text(l10n.appTitle,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        actions: [
          IconButton(
            onPressed: () => AppNavigation.of(context).goToTab(AppTab.queue),
            icon: _InboxBadge(count: queueCount),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        color: c.bone,
        onRefresh: () => _refresh(ref),
        child: accountsAsync.when(
          skipLoadingOnRefresh: true,
          loading: () => Center(child: CircularProgressIndicator(color: c.text3)),
          error: (_, _) =>
              ScrollFill(child: ErrorView(onRetry: () => _refresh(ref))),
          data: (accounts) => _Body(accounts: accounts),
        ),
      ),
    );
  }
}

class _InboxBadge extends StatelessWidget {
  const _InboxBadge({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.inbox_outlined, size: 20, color: c.text2),
        if (count > 0) ...[
          const SizedBox(width: 5),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(
                color: c.uncertain, borderRadius: BorderRadius.circular(20)),
            child: Text('$count',
                style: rookNum(
                    size: 11, weight: FontWeight.w500, color: const Color(0xFF412402))),
          ),
        ],
      ],
    );
  }
}

class _Body extends ConsumerWidget {
  const _Body({required this.accounts});
  final List<Account> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final active = accounts.where((a) => a.isActive).toList();
    final netWorth =
        active.fold<int>(0, (sum, a) => sum + a.currentBalanceCents);
    final currency = active.isNotEmpty ? active.first.currency : 'USD';
    final driftCount = accounts
        .where((a) =>
            a.feedHealth == FeedHealth.stale ||
            a.feedHealth == FeedHealth.silent)
        .length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        SectionLabel(l10n.overviewNetWorth),
        const SizedBox(height: 6),
        MoneyText(netWorth,
            currency: currency,
            symbol: true,
            size: 34,
            weight: FontWeight.w500),
        const SizedBox(height: 20),
        if (driftCount > 0) ...[
          DriftBanner(
            affectedCount: driftCount,
            onReview: () => AppNavigation.of(context).goToTab(AppTab.queue),
          ),
          const SizedBox(height: 22),
        ],
        SectionLabel(l10n.overviewSpendThisMonth),
        const SizedBox(height: 12),
        const _SpendSection(),
        const SizedBox(height: 24),
        SectionLabel(l10n.accountsTitle),
        const SizedBox(height: 4),
        for (final account in active)
          AccountCard(
            account: account,
            onTap: () {
              ref.read(txnAccountFilterProvider.notifier).state = account.id;
              AppNavigation.of(context).goToTab(AppTab.transactions);
            },
          ),
      ],
    );
  }
}

class _SpendSection extends ConsumerWidget {
  const _SpendSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final spendAsync = ref.watch(spendSummaryProvider);
    return spendAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => SizedBox(
        height: 96,
        child: Center(child: CircularProgressIndicator(color: c.text3)),
      ),
      error: (_, _) => Text(l10n.errorLoadBody,
          style: TextStyle(fontSize: 13, color: c.text3)),
      data: (summary) => summary.isEmpty
          ? Text(l10n.overviewSpendEmpty,
              style: TextStyle(fontSize: 13, color: c.text3))
          : SpendPie(summary),
    );
  }
}
