import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:workmanager/workmanager.dart';

import 'data/ledger_repository.dart';
import 'data/rook_database.dart';
import 'l10n/app_localizations.dart';
import 'router.dart';
import 'services/capture_channel.dart';
import 'services/secure_store.dart';
import 'services/sync_service.dart';
import 'services/widget_bridge.dart';
import 'state/providers.dart';
import 'theme/app_theme.dart';

const _syncTaskName = 'rook-sync';
const _pushSyncTaskName = 'rook-sync-push';

/// Background entry point for WorkManager. Runs in a headless isolate so email
/// and push captures keep flowing when the app is closed.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, inputData) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final db = await RookDatabase.open();
      try {
        final repo = LedgerRepository(db);
        final sync = SyncService(repo, SecureStore(), const CaptureChannel());
        final result = task == _pushSyncTaskName
            ? await sync.syncPushOnly()
            : await sync.syncAll();
        await WidgetBridge.update(repo);
        return result.ok;
      } finally {
        db.dispose();
      }
    } catch (_) {
      // Returning false tells WorkManager to retry with backoff.
      return false;
    }
  });
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await Workmanager().initialize(callbackDispatcher);
    await Workmanager().registerPeriodicTask(
      _syncTaskName,
      _syncTaskName,
      frequency: const Duration(minutes: 30),
      constraints: Constraints(networkType: NetworkType.connected),
      existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
    );
  } catch (_) {
    // WorkManager is Android only; ignore where unavailable.
  }
  runApp(const ProviderScope(child: LedgerApp()));
}

final routerProvider = Provider<GoRouter>((ref) => buildRouter());

class LedgerApp extends ConsumerStatefulWidget {
  const LedgerApp({super.key});

  @override
  ConsumerState<LedgerApp> createState() => _LedgerAppState();
}

class _LedgerAppState extends ConsumerState<LedgerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // Sync once on launch, after the first frame so the UI is up first.
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncQuietly());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _syncQuietly();
    }
  }

  Future<void> _syncQuietly() async {
    try {
      await runSync(ref);
    } catch (_) {
      // A failed sync is surfaced in the UI's error and sync states, not here.
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      routerConfig: router,
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
    );
  }
}
