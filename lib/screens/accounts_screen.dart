import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../router.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';
import '../widgets/account_card.dart';
import '../widgets/empty_view.dart';
import '../widgets/error_view.dart';
import '../widgets/money_text.dart';
import '../widgets/scroll_fill.dart';
import '../widgets/section_label.dart';

/// Accounts grouped by type. Every row states its feed configuration; a stale
/// account is rendered so it never masquerades as current.
class AccountsScreen extends ConsumerWidget {
  const AccountsScreen({super.key});

  Future<void> _refresh(WidgetRef ref) => runSync(ref);

  void _open(BuildContext context, WidgetRef ref, Account account) {
    ref.read(txnAccountFilterProvider.notifier).state = account.id;
    AppNavigation.of(context).goToTab(AppTab.transactions);
  }

  Future<void> _rename(
      BuildContext context, WidgetRef ref, Account account) async {
    final l10n = AppLocalizations.of(context);
    final controller = TextEditingController(text: account.displayName);
    final name = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.rook.ink2,
        title: Text(l10n.accountRename),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(
              filled: false, border: OutlineInputBorder(), isDense: true),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: Text(l10n.actionCancel)),
          FilledButton(
              onPressed: () =>
                  Navigator.of(context).pop(controller.text.trim()),
              child: Text(l10n.actionSave)),
        ],
      ),
    );
    if (name == null || name.isEmpty) return;
    final repo = await ref.read(repositoryProvider.future);
    repo.renameAccount(account.id, name);
    ref.read(refreshTickProvider.notifier).state++;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    final accountsAsync = ref.watch(accountsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.accountsTitle)),
      body: RefreshIndicator(
        color: c.bone,
        onRefresh: () => _refresh(ref),
        child: accountsAsync.when(
          skipLoadingOnRefresh: true,
          loading: () => Center(child: CircularProgressIndicator(color: c.text3)),
          error: (_, _) =>
              ScrollFill(child: ErrorView(onRetry: () => _refresh(ref))),
          data: (accounts) {
            final active = accounts.where((a) => a.isActive).toList();
            if (active.isEmpty) {
              return ScrollFill(
                child: EmptyView(
                    icon: Icons.account_balance_wallet_outlined,
                    message: l10n.accountsEmpty),
              );
            }
            final depository = active
                .where((a) => a.accountType == AccountType.depository)
                .toList();
            final credit = active
                .where((a) => a.accountType == AccountType.credit)
                .toList();
            final net =
                active.fold<int>(0, (s, a) => s + a.currentBalanceCents);
            final currency = active.first.currency;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                if (depository.isNotEmpty) ...[
                  _GroupLabel(l10n.accountTypeDepository),
                  for (final a in depository)
                    AccountCard(
                        account: a,
                        onTap: () => _open(context, ref, a),
                        onLongPress: () => _rename(context, ref, a)),
                  const SizedBox(height: 18),
                ],
                if (credit.isNotEmpty) ...[
                  _GroupLabel(l10n.accountTypeCredit),
                  for (final a in credit)
                    AccountCard(
                        account: a,
                        onTap: () => _open(context, ref, a),
                        onLongPress: () => _rename(context, ref, a)),
                ],
                const SizedBox(height: 20),
                const Divider(),
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(l10n.accountsNet,
                          style: TextStyle(fontSize: 13, color: c.text3)),
                      MoneyText(net,
                          currency: currency,
                          symbol: true,
                          size: 15,
                          weight: FontWeight.w500),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _GroupLabel extends StatelessWidget {
  const _GroupLabel(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: SectionLabel(text),
      );
}
