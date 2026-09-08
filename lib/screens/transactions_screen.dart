import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../models/transaction.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';
import '../widgets/category_correction_sheet.dart';
import '../widgets/empty_view.dart';
import '../widgets/error_view.dart';
import '../widgets/money_text.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/section_label.dart';
import '../widgets/status_rule.dart';

RowStatus _statusOf(LedgerTransaction t) {
  if (t.isTransfer) return RowStatus.transfer;
  if (t.category == 'unattributed' || t.source == TxnSource.unattributed) {
    return RowStatus.unattributed;
  }
  if (t.status == TxnStatus.provisional) return RowStatus.provisional;
  if (t.amountCents > 0) return RowStatus.inflow;
  return RowStatus.confirmed;
}

/// The transaction list, day grouped, status rules on the left. Provisional
/// rows drop to muted text so certainty reads at a glance.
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
      appBar: AppBar(title: Text(l10n.transactionsTitle)),
      body: Column(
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

class _TxnList extends StatelessWidget {
  const _TxnList({required this.txns, required this.accountsById});

  final List<LedgerTransaction> txns;
  final Map<int, Account> accountsById;

  String _dayLabel(BuildContext context, DateTime dt) {
    final l10n = AppLocalizations.of(context);
    final now = DateTime.now();
    final day = DateTime(dt.year, dt.month, dt.day);
    final today = DateTime(now.year, now.month, now.day);
    if (day == today) return l10n.txnDayToday;
    return DateFormat('EEE d MMM').format(dt).toLowerCase();
  }

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[];
    String? lastDay;
    for (final t in txns) {
      final day = _dayLabel(context, t.displayTime);
      if (day != lastDay) {
        children.add(Padding(
          padding: EdgeInsets.only(top: lastDay == null ? 0 : 16, bottom: 4),
          child: SectionLabel(day),
        ));
        lastDay = day;
      }
      children.add(_TxnRow(txn: t, account: accountsById[t.accountId]));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
      children: children,
    );
  }
}

class _TxnRow extends ConsumerWidget {
  const _TxnRow({required this.txn, required this.account});

  final LedgerTransaction txn;
  final Account? account;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final status = _statusOf(txn);

    final title = txn.merchantDisplay ?? categoryLabel(l10n, txn.category);
    final isProvisional = status == RowStatus.provisional;

    Color amountColor;
    switch (status) {
      case RowStatus.inflow:
        amountColor = c.inflow;
      case RowStatus.unattributed:
        amountColor = c.uncertain;
      case RowStatus.transfer:
        amountColor = c.text3;
      case RowStatus.provisional:
        amountColor = c.text2;
      default:
        amountColor = c.bone;
    }

    // The category leads the secondary line, rendered italic amber when it came
    // from the catch-all so a rule gap is visible; the account and time follow.
    final showCategory = !txn.isTransfer && status != RowStatus.unattributed;
    // Exact clock time, since rows already sit under a day header. This is what
    // distinguishes two same-day purchases that the stated date alone collapses.
    final tail = [
      if (account != null) account!.displayName,
      DateFormat.jm().format(txn.displayTime.toLocal()),
      if (txn.isPending) l10n.txnPending.toLowerCase(),
    ].join(' · ');

    return StatusRule(
      status: status,
      onTap: () => _correctCategory(context, ref, txn),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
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
                const SizedBox(height: 2),
                _SecondaryLine(
                  category: showCategory ? categoryLabel(l10n, txn.category) : null,
                  defaulted: txn.isDefaultedCategory,
                  tail: tail,
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          MoneyText(txn.amountCents,
              currency: txn.currency,
              color: amountColor,
              plusForPositive: status == RowStatus.inflow),
        ],
      ),
    );
  }
}

/// The secondary line under a transaction: the category (italic amber when it
/// was defaulted) followed by the account and time.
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
      overflow: TextOverflow.ellipsis,
      text: TextSpan(style: base, children: [
        if (category != null) ...[
          TextSpan(
            text: category,
            style: defaulted
                ? base.copyWith(
                    color: c.uncertain, fontStyle: FontStyle.italic)
                : base,
          ),
          const TextSpan(text: ' · '),
        ],
        TextSpan(text: tail),
      ]),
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
    if (accountId != null) {
      for (final a in accounts) {
        if (a.id == accountId) {
          selectedName = a.displayName;
          break;
        }
      }
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          PopupMenuButton<int?>(
            initialValue: accountId,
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

/// An outline pill chip. Selected fills with bone; color stays reserved for
/// money, so chrome is bone and outlines.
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
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(
          color: selected ? c.bone : Colors.transparent,
          border: Border.all(color: selected ? c.bone : c.lineStrong),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    fontSize: 12, color: selected ? c.ink0 : c.text2)),
            if (trailingIcon != null)
              Icon(trailingIcon, size: 16, color: selected ? c.ink0 : c.text2),
          ],
        ),
      ),
    );
  }
}

/// Opens the category correction sheet and applies the result. A merchant-wide
/// correction writes an override and re-categorizes history; a single-row
/// correction changes only this transaction.
Future<void> _correctCategory(
    BuildContext context, WidgetRef ref, LedgerTransaction txn) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);

  final repo = await ref.read(repositoryProvider.future);
  final merchant = txn.merchant;
  final count = (merchant != null && merchant.isNotEmpty)
      ? repo.merchantCorrectionCount(merchant)
      : 1;
  if (!context.mounted) return;

  final result = await showModalBottomSheet<CategoryCorrection>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: context.rook.ink2,
    builder: (context) =>
        CategoryCorrectionSheet(txn: txn, merchantCount: count),
  );
  if (result == null) return;

  try {
    repo.correctCategory(
      txn.id,
      result.category,
      applyToMerchant: result.applyToMerchant,
      merchantNorm: merchant,
    );
    ref.read(refreshTickProvider.notifier).state++;
    messenger.showSnackBar(SnackBar(content: Text(l10n.txnSaved)));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}
