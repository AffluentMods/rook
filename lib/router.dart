import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'l10n/app_localizations.dart';
import 'models/reconcile_result.dart';
import 'screens/account_screen.dart';
import 'screens/accounts_screen.dart';
import 'screens/overview_screen.dart';
import 'screens/queue_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/transactions_screen.dart';
import 'state/providers.dart';
import 'theme/app_theme.dart';
import 'widgets/reconcile_result_sheet.dart';

/// Tab indices, named so cross tab navigation reads clearly.
class AppTab {
  const AppTab._();
  static const overview = 0;
  static const accounts = 1;
  static const transactions = 2;
  static const queue = 3;
  static const settings = 4;
}

/// Exposes tab switching to descendant screens without threading callbacks
/// through every widget. A screen calls AppNavigation.of(context).goToTab(...).
class AppNavigation extends InheritedWidget {
  const AppNavigation({
    super.key,
    required this.goToTab,
    required super.child,
  });

  final void Function(int index) goToTab;

  static AppNavigation of(BuildContext context) {
    final nav = context.dependOnInheritedWidgetOfExactType<AppNavigation>();
    assert(nav != null, 'AppNavigation not found in the widget tree');
    return nav!;
  }

  @override
  bool updateShouldNotify(AppNavigation oldWidget) => false;
}

/// Opens an account's screen over whichever tab is showing; back returns there.
void openAccount(BuildContext context, int accountId) =>
    context.push('/account/$accountId');

GoRouter buildRouter() {
  return GoRouter(
    initialLocation: '/overview',
    routes: [
      // Above the tabs, so it covers the navigation bar and can be opened
      // from any of them.
      GoRoute(
        path: '/account/:id',
        builder: (context, state) => AccountScreen(
            accountId: int.parse(state.pathParameters['id']!)),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) =>
            _RootScaffold(navigationShell: navigationShell),
        branches: [
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/overview',
              builder: (context, state) => const OverviewScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/accounts',
              builder: (context, state) => const AccountsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/transactions',
              builder: (context, state) => const TransactionsScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/queue',
              builder: (context, state) => const QueueScreen(),
            ),
          ]),
          StatefulShellBranch(routes: [
            GoRoute(
              path: '/settings',
              builder: (context, state) => const SettingsScreen(),
            ),
          ]),
        ],
      ),
    ],
  );
}

class _RootScaffold extends ConsumerStatefulWidget {
  const _RootScaffold({required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<_RootScaffold> createState() => _RootScaffoldState();
}

class _RootScaffoldState extends ConsumerState<_RootScaffold> {
  bool _presenting = false;

  void _go(int index) {
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  /// Presents the reconcile result sheet for each result in turn, then clears
  /// the queue. Cleared up front so a rebuild does not re-present.
  Future<void> _present(List<ReconcileResult> results) async {
    if (_presenting || results.isEmpty) return;
    _presenting = true;
    ref.read(pendingReconcileProvider.notifier).state = const [];
    for (final result in results) {
      if (!mounted) break;
      await showReconcileResultSheet(context, result);
    }
    _presenting = false;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<List<ReconcileResult>>(pendingReconcileProvider, (_, next) {
      if (next.isNotEmpty) {
        WidgetsBinding.instance
            .addPostFrameCallback((_) => _present(next));
      }
    });
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    // The open review items, counted on the tab itself so the count is seen
    // from every screen and the queue has one way in.
    final queueCount = ref.watch(queueProvider).valueOrNull?.length ?? 0;
    Widget queueIcon(IconData icon) => Badge(
          isLabelVisible: queueCount > 0,
          backgroundColor: c.uncertain,
          label: Text('$queueCount',
              style: rookNum(
                  size: 10,
                  weight: FontWeight.w600,
                  color: const Color(0xFF412402))),
          child: Icon(icon),
        );
    return AppNavigation(
      goToTab: _go,
      child: Scaffold(
        body: widget.navigationShell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: widget.navigationShell.currentIndex,
          onDestinationSelected: _go,
          destinations: [
            NavigationDestination(
              icon: const Icon(Icons.dashboard_outlined),
              selectedIcon: const Icon(Icons.dashboard),
              label: l10n.navOverview,
            ),
            NavigationDestination(
              icon: const Icon(Icons.account_balance_outlined),
              selectedIcon: const Icon(Icons.account_balance),
              label: l10n.navAccounts,
            ),
            NavigationDestination(
              icon: const Icon(Icons.receipt_long_outlined),
              selectedIcon: const Icon(Icons.receipt_long),
              label: l10n.navTransactions,
            ),
            NavigationDestination(
              icon: queueIcon(Icons.rule_outlined),
              selectedIcon: queueIcon(Icons.rule),
              label: l10n.navQueue,
            ),
            NavigationDestination(
              icon: const Icon(Icons.settings_outlined),
              selectedIcon: const Icon(Icons.settings),
              label: l10n.navSettings,
            ),
          ],
        ),
      ),
    );
  }
}
