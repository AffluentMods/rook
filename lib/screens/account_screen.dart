import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../ingest/parser.dart';
import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/balance_entry.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/money.dart';
import '../widgets/account_status.dart';
import '../widgets/error_view.dart';
import '../widgets/merge_account.dart';
import '../widgets/money_text.dart';
import '../widgets/rename_account.dart';
import '../widgets/section_label.dart';
import '../widgets/status_rule.dart';
import '../widgets/transaction_form_sheet.dart';
import '../widgets/transaction_sheet.dart';
import '../widgets/txn_row.dart';
import '../widgets/update_balance_sheet.dart';

/// How many recent transactions the account screen lists before handing off
/// to the full list.
const _recentLimit = 15;

enum _AccountAction { rename, merge }

/// One account up close: its balance and how sure Rook is of it, the way to
/// set that balance by hand, its recent transactions, and every balance it
/// has recorded.
class AccountScreen extends ConsumerWidget {
  const AccountScreen({super.key, required this.accountId});

  final int accountId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final c = context.rook;
    final accountsAsync = ref.watch(accountsProvider);
    return accountsAsync.when(
      skipLoadingOnRefresh: true,
      loading: () => Scaffold(
        appBar: AppBar(),
        body: Center(child: CircularProgressIndicator(color: c.text3)),
      ),
      error: (_, _) => Scaffold(
        appBar: AppBar(),
        body: ErrorView(
            onRetry: () => ref.read(refreshTickProvider.notifier).state++),
      ),
      data: (accounts) {
        for (final a in accounts) {
          if (a.id == accountId) return _AccountView(account: a);
        }
        return Scaffold(appBar: AppBar());
      },
    );
  }
}

class _AccountView extends ConsumerWidget {
  const _AccountView({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final txnsAsync = ref.watch(transactionsProvider(
        TxnQuery(accountId: account.id, includeTransfers: true)));
    final historyAsync = ref.watch(balanceHistoryProvider(account.id));

    return Scaffold(
      appBar: AppBar(
        title: Text(account.displayName, overflow: TextOverflow.ellipsis),
        actions: [
          PopupMenuButton<_AccountAction>(
            color: context.rook.ink2,
            onSelected: (action) {
              switch (action) {
                case _AccountAction.rename:
                  renameAccount(context, ref, account);
                case _AccountAction.merge:
                  mergeAccount(context, ref, account);
              }
            },
            itemBuilder: (context) => [
              PopupMenuItem(
                  value: _AccountAction.rename,
                  child: Text(l10n.accountRename)),
              PopupMenuItem(
                  value: _AccountAction.merge, child: Text(l10n.accountMerge)),
            ],
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
        children: [
          _BalanceHeader(account: account),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      showUpdateBalanceSheet(context, ref, account),
                  child: Text(l10n.accountUpdateBalance),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  onPressed: () =>
                      showTransactionForm(context, ref, accountId: account.id),
                  child: Text(l10n.txnAdd),
                ),
              ),
            ],
          ),
          const SizedBox(height: 32),
          SectionLabel(l10n.accountRecentTransactions),
          const SizedBox(height: 6),
          ...txnsAsync.when(
            skipLoadingOnRefresh: true,
            loading: () => const [SizedBox(height: 48)],
            error: (_, _) => [_Quiet(l10n.errorLoadBody)],
            data: (txns) => [
              if (txns.isEmpty) _Quiet(l10n.accountNoTransactions),
              for (final t in txns.take(_recentLimit))
                TxnRow(
                  txn: t,
                  showAccount: false,
                  onTap: () => openTransaction(context, ref, t,
                      accountName: account.displayName),
                ),
              if (txns.length > _recentLimit)
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton(
                    onPressed: () {
                      ref.read(txnAccountFilterProvider.notifier).state =
                          account.id;
                      context.go('/transactions');
                    },
                    child: Text(l10n.accountSeeAllTransactions),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 32),
          SectionLabel(l10n.accountBalanceHistory),
          const SizedBox(height: 6),
          ...historyAsync.when(
            skipLoadingOnRefresh: true,
            loading: () => const [SizedBox(height: 48)],
            error: (_, _) => [_Quiet(l10n.errorLoadBody)],
            data: (entries) => [
              if (entries.isEmpty) _Quiet(l10n.accountNoBalanceHistory),
              for (final e in entries) _BalanceRow(entry: e),
            ],
          ),
        ],
      ),
    );
  }
}

/// The balance, with the account's status rule beside it: the hero figure
/// carries the same certainty mark as its row in the lists.
class _BalanceHeader extends StatelessWidget {
  const _BalanceHeader({required this.account});

  final Account account;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final status = AccountStatus.of(context, account);
    // Only what the name does not already say: a renamed card ("Blue
    // Business Cash") still shows its bank and number here.
    final bank = institutionDisplayName(account.institution);
    final name = account.displayName.toLowerCase();
    final subtitle = [
      if (!name.contains(bank.toLowerCase())) bank,
      ?accountNumberLabel(account),
    ].join('  ·  ');

    return StatusRule(
      status: status.rule,
      padding: const EdgeInsets.fromLTRB(14, 2, 0, 2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (subtitle.isNotEmpty) ...[
            Text(subtitle, style: TextStyle(fontSize: 12, color: c.text3)),
            const SizedBox(height: 8),
          ],
          if (account.hasBalance)
            MoneyText(account.currentBalanceCents,
                currency: account.currency,
                symbol: true,
                size: 32,
                weight: FontWeight.w500,
                color: status.amountColor)
          else
            Text(l10n.accountStatusNoBalance,
                style: TextStyle(fontSize: 22, color: c.text2)),
          const SizedBox(height: 6),
          if (account.hasBalance)
            Text(status.label,
                style: TextStyle(fontSize: 13, color: status.labelColor)),
        ],
      ),
    );
  }
}

/// One recorded balance: when, where it came from, the figure, and the
/// adjustment it booked. A balance older than the one in use is shown muted:
/// it is history and moved nothing.
class _BalanceRow extends StatelessWidget {
  const _BalanceRow({required this.entry});

  final BalanceEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final localeName = Localizations.localeOf(context).toString();
    final at = entry.asOf.toLocal();
    final date = entry.isManual
        ? '${DateFormat('EEE d MMM').format(at)}, ${DateFormat.jm().format(at)}'
        : DateFormat('EEE d MMM').format(at);
    final source = [
      if (entry.isOpening) l10n.balanceOpening,
      entry.isManual ? l10n.balanceSourceManual : l10n.balanceSourceEmail,
      if (!entry.applied) l10n.balanceNotApplied,
    ].join(' · ');
    final adjustment = entry.adjustmentCents;
    final showAdjustment = entry.applied &&
        !entry.isOpening &&
        adjustment != null &&
        adjustment != 0;
    String signed(int cents) {
      final s = Money.formatDecimal(cents, localeName: localeName);
      return cents > 0 ? '+$s' : s;
    }

    return StatusRule(
      status: entry.applied ? RowStatus.confirmed : RowStatus.neutral,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(date,
                    style: TextStyle(
                        fontSize: 14,
                        color: entry.applied ? c.bone : c.text2)),
                const SizedBox(height: 2),
                Text(source,
                    style: TextStyle(fontSize: 11, color: c.text3),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              MoneyText(entry.balanceCents,
                  currency: 'USD',
                  color: entry.applied ? c.bone : c.text3),
              if (showAdjustment) ...[
                const SizedBox(height: 2),
                Text(l10n.balanceAdjusted(signed(adjustment)),
                    style: rookNum(size: 11, color: c.uncertain)),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// A muted line standing in for an empty section.
class _Quiet extends StatelessWidget {
  const _Quiet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Text(text,
            style: TextStyle(fontSize: 13, color: context.rook.text3)),
      );
}
