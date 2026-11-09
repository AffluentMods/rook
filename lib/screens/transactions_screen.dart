import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/empty_view.dart';
import '../widgets/error_view.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/section_label.dart';
import '../widgets/transaction_form_sheet.dart';
import '../widgets/transaction_sheet.dart';
import '../widgets/txn_row.dart';

/// The transaction list, grouped by day, status rules on the left. Tapping a
/// row opens it to recategorize, correct or remove; the add button records one
/// the alerts missed.
class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) => runSync(ref);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final accountId = ref.watch(txnAccountFilterProvider);
    final includeTransfers = ref.watch(txnIncludeTransfersProvider);
    final query =
        TxnQuery(accountId: accountId, includeTransfers: includeTransfers);
    final txnAsync = ref.watch(transactionsProvider(query));
    final accounts = ref.watch(accountsProvider).valueOrNull ?? const [];
    final accountsById = {for (final a in accounts) a.id: a};

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.transactionsTitle),
        actions: [
          IconButton(
            tooltip: l10n.txnAdd,
            icon: const Icon(Icons.add),
            onPressed: accounts.isEmpty
                ? null
                : () => showTransactionForm(context, ref, accountId: accountId),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _FilterBar(accounts: accounts),
          Divider(height: 1, color: c.line),
          Expanded(
            child: RefreshIndicator(
              color: c.bone,
              onRefresh: () => _refresh(ref),
              child: txnAsync.when(
                skipLoadingOnRefresh: true,
                loading: () =>
                    Center(child: CircularProgressIndicator(color: c.text3)),
                error: (_, _) => ScrollFill(
                    child: ErrorView(onRetry: () => _refresh(ref))),
                data: (txns) {
                  if (txns.isEmpty) {
                    return ScrollFill(
                      child: EmptyView(
                          icon: Icons.mail_outline,
                          message: l10n.transactionsEmpty),
                    );
                  }
                  return _TxnList(txns: txns, accountsById: accountsById);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TxnList extends ConsumerWidget {
  const _TxnList({required this.txns, required this.accountsById});

  final List<LedgerTransaction> txns;
  final Map<int, Account> accountsById;

  String _dayLabel(AppLocalizations l10n, DateTime dt) {
    final now = DateTime.now();
    final day = DateTime(dt.year, dt.month, dt.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return l10n.txnDayToday;
    return DateFormat('EEE d MMM').format(dt).toLowerCase();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final children = <Widget>[];
    String? lastDay;
    for (final t in txns) {
      final day = _dayLabel(l10n, t.displayTime.toLocal());
      if (day != lastDay) {
        children.add(Padding(
          padding: EdgeInsets.only(top: lastDay == null ? 0 : 18, bottom: 4),
          child: SectionLabel(day),
        ));
        lastDay = day;
      }
      final account = accountsById[t.accountId];
      children.add(TxnRow(
        txn: t,
        account: account,
        onTap: () =>
            openTransaction(context, ref, t, accountName: account?.displayName),
      ));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: children,
    );
  }
}

class _FilterBar extends ConsumerWidget {
  const _FilterBar({required this.accounts});
  final List<Account> accounts;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final accountId = ref.watch(txnAccountFilterProvider);
    final includeTransfers = ref.watch(txnIncludeTransfersProvider);

    var selectedName = l10n.txnFilterAllAccounts;
    for (final a in accounts) {
      if (a.id == accountId) selectedName = a.displayName;
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          PopupMenuButton<int?>(
            initialValue: accountId,
            tooltip: l10n.txnFilterAllAccounts,
            onSelected: (v) =>
                ref.read(txnAccountFilterProvider.notifier).state = v,
            color: context.rook.ink2,
            itemBuilder: (context) => [
              PopupMenuItem<int?>(
                  value: null, child: Text(l10n.txnFilterAllAccounts)),
              for (final a in accounts)
                PopupMenuItem<int?>(value: a.id, child: Text(a.displayName)),
            ],
            child: _Chip(
              label: selectedName,
              selected: accountId != null,
              trailingIcon: Icons.arrow_drop_down,
            ),
          ),
          const SizedBox(width: 8),
          _Chip(
            label: l10n.txnIncludeTransfers,
            selected: includeTransfers,
            onTap: () => ref
                .read(txnIncludeTransfersProvider.notifier)
                .state = !includeTransfers,
          ),
        ],
      ),
    );
  }
}

/// An outline pill. Selected fills with bone; color stays reserved for money,
/// so chrome is bone and outlines. Tall enough to hit comfortably.
class _Chip extends StatelessWidget {
  const _Chip(
      {required this.label, this.selected = false, this.onTap, this.trailingIcon});

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? trailingIcon;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    final pill = Container(
      constraints: const BoxConstraints(minHeight: 36),
      padding: EdgeInsets.fromLTRB(14, 0, trailingIcon == null ? 14 : 8, 0),
      decoration: BoxDecoration(
        color: selected ? c.bone : Colors.transparent,
        border: Border.all(color: selected ? c.bone : c.lineStrong),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label,
              style: TextStyle(fontSize: 13, color: selected ? c.ink0 : c.text2)),
          if (trailingIcon != null)
            Icon(trailingIcon, size: 18, color: selected ? c.ink0 : c.text2),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        onTap: onTap,
        customBorder: const StadiumBorder(),
        child: pill,
      ),
    );
  }
}
