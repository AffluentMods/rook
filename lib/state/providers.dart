import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/ledger_repository.dart';
import '../data/rook_database.dart';
import '../models/account.dart';
import '../models/balance_entry.dart';
import '../models/health.dart';
import '../models/queue_item.dart';
import '../models/reconcile_result.dart';
import '../models/spend_summary.dart';
import '../models/transaction.dart';
import '../services/capture_channel.dart';
import '../services/secure_store.dart';
import '../services/sync_service.dart';
import '../services/widget_bridge.dart';

final secureStoreProvider = Provider<SecureStore>((ref) => SecureStore());

final captureChannelProvider =
    Provider<CaptureChannel>((ref) => const CaptureChannel());

/// The sqlite store, opened once for the app lifetime.
final rookDatabaseProvider = FutureProvider<RookDatabase>((ref) async {
  final db = await RookDatabase.open();
  ref.onDispose(db.dispose);
  return db;
});

final repositoryProvider = FutureProvider<LedgerRepository>((ref) async {
  final db = await ref.watch(rookDatabaseProvider.future);
  return LedgerRepository(db);
});

/// Bumped after a sync or an edit to force the data providers to refetch.
final refreshTickProvider = StateProvider<int>((ref) => 0);

/// True while a sync is running.
final syncingProvider = StateProvider<bool>((ref) => false);

/// Error message from the most recent foreground sync, or null when healthy.
final lastSyncErrorProvider = StateProvider<String?>((ref) => null);

/// Reconcile results from the most recent foreground sync, awaiting
/// presentation. A listener high in the tree shows the result sheet for each,
/// then clears this. Empty when nothing reconciled.
final pendingReconcileProvider =
    StateProvider<List<ReconcileResult>>((ref) => const []);

Future<LedgerRepository> _repo(Ref ref) {
  ref.watch(refreshTickProvider);
  return ref.watch(repositoryProvider.future);
}

final accountsProvider = FutureProvider.autoDispose<List<Account>>((ref) async {
  final repo = await _repo(ref);
  return repo.accountsWithBalances();
});

final spendSummaryProvider =
    FutureProvider.autoDispose<SpendSummary>((ref) async {
  final repo = await _repo(ref);
  return repo.spendSummary();
});

final queueProvider =
    FutureProvider.autoDispose<List<QueueItem>>((ref) async {
  final repo = await _repo(ref);
  return repo.openQueue();
});

class TxnQuery {
  const TxnQuery({this.accountId, this.includeTransfers = false});
  final int? accountId;
  final bool includeTransfers;

  @override
  bool operator ==(Object other) =>
      other is TxnQuery &&
      other.accountId == accountId &&
      other.includeTransfers == includeTransfers;

  @override
  int get hashCode => Object.hash(accountId, includeTransfers);
}

final transactionsProvider = FutureProvider.autoDispose
    .family<List<LedgerTransaction>, TxnQuery>((ref, query) async {
  final repo = await _repo(ref);
  return repo.transactions(
    accountId: query.accountId,
    includeTransfers: query.includeTransfers,
  );
});

/// An account's recorded balances, newest first.
final balanceHistoryProvider = FutureProvider.autoDispose
    .family<List<BalanceEntry>, int>((ref, accountId) async {
  final repo = await _repo(ref);
  return repo.balanceHistory(accountId);
});

/// What to run after the person edits the ledger by hand: refresh every screen
/// and the home-screen widget. Read up front, so an undo can still run it after
/// the screen that made the edit has closed.
Future<void> Function() editRefresher(WidgetRef ref) {
  final tick = ref.read(refreshTickProvider.notifier);
  final repo = ref.read(repositoryProvider.future);
  return () async {
    tick.state++;
    await WidgetBridge.update(await repo);
  };
}

final txnAccountFilterProvider = StateProvider<int?>((ref) => null);
final txnIncludeTransfersProvider = StateProvider<bool>((ref) => false);

final captureEnabledProvider =
    FutureProvider.autoDispose<bool>((ref) async =>
        ref.watch(captureChannelProvider).isCaptureEnabled());

final pendingUploadCountProvider =
    FutureProvider.autoDispose<int>((ref) async =>
        ref.watch(captureChannelProvider).pendingCount());

final lastSyncedProvider =
    FutureProvider.autoDispose<DateTime?>((ref) async {
  ref.watch(refreshTickProvider);
  return ref.watch(secureStoreProvider).readLastSynced();
});

/// The configured issuer sender addresses.
final sendersProvider = FutureProvider.autoDispose<List<String>>((ref) async {
  ref.watch(refreshTickProvider);
  return ref.watch(secureStoreProvider).readSenders();
});

/// Per-sender feed health for the configured senders.
final senderHealthProvider =
    FutureProvider.autoDispose<List<SenderHealth>>((ref) async {
  ref.watch(refreshTickProvider);
  final repo = await ref.watch(repositoryProvider.future);
  final senders = await ref.watch(secureStoreProvider).readSenders();
  return repo.senderHealth(senders);
});

/// The five ledger-health figures shown in Settings.
final ledgerHealthProvider =
    FutureProvider.autoDispose<LedgerHealth>((ref) async {
  ref.watch(refreshTickProvider);
  final repo = await ref.watch(repositoryProvider.future);
  return repo.ledgerHealth();
});

/// Runs a full sync (drain native captures + fetch email), then refreshes the
/// data providers. Safe to call from the UI; the background worker builds a
/// [SyncService] directly instead.
Future<SyncResult> runSync(WidgetRef ref) async {
  if (ref.read(syncingProvider)) {
    return const SyncResult(ok: true);
  }
  ref.read(syncingProvider.notifier).state = true;
  final repo = await ref.read(repositoryProvider.future);
  try {
    final service = SyncService(
      repo,
      ref.read(secureStoreProvider),
      ref.read(captureChannelProvider),
    );
    final result = await service.syncAll();
    ref.read(lastSyncErrorProvider.notifier).state =
        result.ok ? null : (result.error ?? 'Sync failed');
    return result;
  } catch (e) {
    ref.read(lastSyncErrorProvider.notifier).state = e.toString();
    rethrow;
  } finally {
    ref.read(syncingProvider.notifier).state = false;
    ref.read(refreshTickProvider.notifier).state++;
    final results = repo.drainReconcileResults();
    if (results.isNotEmpty) {
      ref.read(pendingReconcileProvider.notifier).state = results;
    }
    await WidgetBridge.update(repo);
  }
}
