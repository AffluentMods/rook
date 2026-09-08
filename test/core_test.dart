import 'package:flutter_test/flutter_test.dart';
import 'package:rook/core/dedupe.dart';
import 'package:rook/core/merchants.dart';
import 'package:rook/core/reconcile.dart';
import 'package:rook/core/transfers.dart';
import 'package:rook/core/txn_view.dart';

DateTime _dt(int day, [int hour = 12, int minute = 0]) =>
    DateTime.utc(2026, 9, day, hour, minute);

TxnView _txn(int id, int amount, int day, [int hour = 12, int account = 1]) =>
    TxnView(
      id: id,
      accountId: account,
      amountCents: amount,
      occurredAt: _dt(day, hour),
    );

void main() {
  group('dedupe', () {
    test('key is the same for arrivals within the same hour', () {
      final k1 = dedupeKey(1, -1299, _dt(3, 10, 5), 'STARBUCKS');
      final k2 = dedupeKey(1, -1299, _dt(3, 10, 50), 'STARBUCKS');
      expect(k1, k2);
    });

    test('key differs across hours', () {
      expect(
        dedupeKey(1, -1299, _dt(3, 10), 'X'),
        isNot(dedupeKey(1, -1299, _dt(3, 20), 'X')),
      );
    });

    test('source precedence', () {
      expect(sourceWins('email', 'push'), isTrue);
      expect(sourceWins('import', 'email'), isTrue);
      expect(sourceWins('push', 'email'), isFalse);
      expect(sourceWins('push', 'push'), isFalse);
    });

    test('candidate match within window and merchant', () {
      final a = TxnView(
          id: 1,
          accountId: 1,
          amountCents: -1000,
          occurredAt: _dt(3, 10),
          merchant: 'Trader Joes');
      final b = TxnView(
          id: 2,
          accountId: 1,
          amountCents: -1000,
          occurredAt: _dt(3, 14),
          merchant: 'TRADER JOES #123');
      expect(isCandidateMatch(a, b), isTrue);
    });

    test('candidate match fails outside the window', () {
      final a = TxnView(
          id: 1,
          accountId: 1,
          amountCents: -1000,
          occurredAt: _dt(3, 10),
          merchant: 'X');
      final b = TxnView(
          id: 2,
          accountId: 1,
          amountCents: -1000,
          occurredAt: _dt(3, 20),
          merchant: 'X');
      expect(isCandidateMatch(a, b), isFalse);
    });

    test('settlement detected for an import with a changed amount', () {
      final existing = TxnView(
          id: 1,
          accountId: 1,
          amountCents: -4000,
          occurredAt: _dt(3, 10),
          merchant: 'SHELL',
          source: 'email');
      final incoming = TxnView(
          id: 2,
          accountId: 1,
          amountCents: -4720,
          occurredAt: _dt(4, 10),
          merchant: 'SHELL',
          source: 'import');
      expect(isSettlement(existing, incoming), isTrue);
    });

    test('settlement requires an import source', () {
      final existing = TxnView(
          id: 1,
          accountId: 1,
          amountCents: -4000,
          occurredAt: _dt(3, 10),
          merchant: 'SHELL',
          source: 'email');
      final incoming = TxnView(
          id: 2,
          accountId: 1,
          amountCents: -4720,
          occurredAt: _dt(4, 10),
          merchant: 'SHELL',
          source: 'push');
      expect(isSettlement(existing, incoming), isFalse);
    });
  });

  group('reconcile', () {
    test('zero drift confirms all', () {
      final out = computeReconciliation(ReconcileInput(
        prevBalanceCents: 10000,
        prevAsOf: _dt(1),
        observationBalanceCents: 8500,
        observationAsOf: _dt(8),
        windowTxns: [_txn(1, -1000, 3), _txn(2, -500, 5)],
        alertFloorCents: 0,
      ));
      expect(out.driftCents, 0);
      expect(out.resolution, 'zero');
      expect(out.unattributedCents, 0);
      expect(out.confirmTxnIds.toSet(), {1, 2});
    });

    test('boundary shift moves a single match', () {
      final out = computeReconciliation(ReconcileInput(
        prevBalanceCents: 10000,
        prevAsOf: _dt(1),
        observationBalanceCents: 5000,
        observationAsOf: _dt(8),
        windowTxns: [_txn(1, -1000, 3), _txn(3, -2000, 8, 1)],
        alertFloorCents: 0,
      ));
      expect(out.resolution, 'boundary_shift');
      expect(out.boundaryTxnId, 3);
      expect(out.unattributedCents, 0);
    });

    test('two boundary matches flag ambiguous and fall through', () {
      final out = computeReconciliation(ReconcileInput(
        prevBalanceCents: 10000,
        prevAsOf: _dt(1),
        observationBalanceCents: 4000,
        observationAsOf: _dt(8),
        windowTxns: [_txn(3, -2000, 8, 1), _txn(4, -2000, 7, 20)],
        alertFloorCents: 0,
      ));
      expect(out.boundaryAmbiguous, isTrue);
      expect(out.resolution, 'unattributed');
      expect(out.unattributedCents, -2000);
    });

    test('small drift books to floor without a flag', () {
      final out = computeReconciliation(ReconcileInput(
        prevBalanceCents: 10000,
        prevAsOf: _dt(1),
        observationBalanceCents: 8600,
        observationAsOf: _dt(8),
        windowTxns: [_txn(1, -1000, 3)],
        alertFloorCents: 200,
      ));
      expect(out.resolution, 'floor');
      expect(out.unattributedCents, -400);
      expect(out.largeUnattributed, isFalse);
    });

    test('large drift books and flags', () {
      final out = computeReconciliation(ReconcileInput(
        prevBalanceCents: 10000,
        prevAsOf: _dt(1),
        observationBalanceCents: 3000,
        observationAsOf: _dt(8),
        windowTxns: [_txn(1, -1000, 3)],
        alertFloorCents: 200,
      ));
      expect(out.resolution, 'unattributed');
      expect(out.unattributedCents, -6000);
      expect(out.largeUnattributed, isTrue);
    });

    test('drift does not compound', () {
      var prev = 0;
      var prevAsOf = _dt(1);
      final booked = <int>[];
      for (final day in [8, 15, 22]) {
        final observed = prev + 500;
        final out = computeReconciliation(ReconcileInput(
          prevBalanceCents: prev,
          prevAsOf: prevAsOf,
          observationBalanceCents: observed,
          observationAsOf: _dt(day),
          windowTxns: const [],
          alertFloorCents: 0,
        ));
        booked.add(out.unattributedCents);
        prev = observed;
        prevAsOf = _dt(day);
      }
      expect(booked, [500, 500, 500]);
    });
  });

  group('transfers', () {
    test('auto match pairs a card payment', () {
      final withdrawal =
          TxnView(id: 1, accountId: 1, amountCents: -50000, occurredAt: _dt(3));
      final payment =
          TxnView(id: 2, accountId: 2, amountCents: 50000, occurredAt: _dt(4));
      expect(autoMatch(withdrawal, [payment])?.id, 2);
    });

    test('two candidates do not auto match', () {
      final withdrawal =
          TxnView(id: 1, accountId: 1, amountCents: -50000, occurredAt: _dt(3));
      final a =
          TxnView(id: 2, accountId: 2, amountCents: 50000, occurredAt: _dt(4));
      final b =
          TxnView(id: 3, accountId: 3, amountCents: 50000, occurredAt: _dt(5));
      expect(autoMatch(withdrawal, [a, b]), isNull);
      expect(findTransferCandidates(withdrawal, [a, b]).length, 2);
    });

    test('external flow has no owned counterpart', () {
      final rent = TxnView(
          id: 1, accountId: 1, amountCents: -150000, occurredAt: _dt(3));
      final others = [
        TxnView(id: 2, accountId: 2, amountCents: 5000, occurredAt: _dt(3))
      ];
      expect(autoMatch(rent, others), isNull);
      expect(findTransferCandidates(rent, others), isEmpty);
    });

    test('already grouped transaction is skipped', () {
      final withdrawal =
          TxnView(id: 1, accountId: 1, amountCents: -50000, occurredAt: _dt(3));
      final grouped = TxnView(
          id: 2,
          accountId: 2,
          amountCents: 50000,
          occurredAt: _dt(4),
          transferGroupId: 99);
      expect(findTransferCandidates(withdrawal, [grouped]), isEmpty);
    });
  });

  group('merchants', () {
    test('normalizes to a display name, stripping store numbers and noise', () {
      expect(normalizeMerchant('TRADER JOES #123'), 'Trader Joes');
      expect(normalizeMerchant('SQ *Coffee Bar'), 'Coffee Bar');
      expect(normalizeMerchant(null), isNull);
      expect(normalizeMerchant('   '), isNull);
    });
  });
}
