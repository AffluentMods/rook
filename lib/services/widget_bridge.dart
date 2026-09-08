import 'dart:convert';

import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../data/ledger_repository.dart';
import '../models/account.dart';

/// Writes the home-screen widget's snapshot and asks it to redraw.
///
/// The widget renders from this snapshot alone, never from the network, so it
/// works with the app force stopped. Currency is formatted here, where the
/// locale is known, and passed as ready strings; the widget only lays them out.
class WidgetBridge {
  static const _receiver = 'labs.affluent.rook.widget.RookGlanceWidgetReceiver';

  static Future<void> update(LedgerRepository repo) async {
    try {
      final accounts =
          repo.accountsWithBalances().where((a) => a.isActive).toList();
      final money = NumberFormat.simpleCurrency();

      final net = accounts.fold<int>(0, (s, a) => s + a.currentBalanceCents);

      // Marks are ordered by absolute balance so the accounts that matter sit
      // left, and coloured by the same status vocabulary as the app.
      final byMagnitude = [...accounts]
        ..sort((a, b) =>
            b.currentBalanceCents.abs().compareTo(a.currentBalanceCents.abs()));
      final marks = [for (final a in byMagnitude) _markState(a)];

      final recent = [
        for (final t in repo.transactions(includeTransfers: false).take(5))
          {
            'merchant': t.merchantDisplay ?? '',
            'amount': _signed(money, t.amountCents),
          }
      ];

      final spend = repo.spendSummary();
      final weights = [for (final cat in spend.categories) cat.amountCents.abs()]
        ..sort((a, b) => b.compareTo(a));

      await HomeWidget.saveWidgetData<String>(
          'net_worth', money.format(net / 100));
      await HomeWidget.saveWidgetData<String>(
          'month_spend', money.format(spend.totalCents.abs() / 100));
      await HomeWidget.saveWidgetData<String>('account_marks', jsonEncode(marks));
      await HomeWidget.saveWidgetData<String>('recent', jsonEncode(recent));
      await HomeWidget.saveWidgetData<String>(
          'ramp', jsonEncode(weights.take(5).toList()));
      await HomeWidget.updateWidget(qualifiedAndroidName: _receiver);
    } catch (_) {
      // The widget is a nicety; never let its failure disrupt a sync.
    }
  }

  /// Mirrors the account card's status rule so the marks match the app exactly.
  static String _markState(Account a) {
    switch (a.feedHealth) {
      case FeedHealth.silent:
        return 'broken';
      case FeedHealth.unconfigured:
        return 'none';
      default:
        final confirmedAt = a.lastConfirmedAt;
        if (a.feedHealth == FeedHealth.stale ||
            (confirmedAt != null &&
                DateTime.now().difference(confirmedAt).inDays >= 30)) {
          return 'stale';
        }
        return confirmedAt == null ? 'provisional' : 'confirmed';
    }
  }

  static String _signed(NumberFormat money, int cents) {
    final s = money.format(cents.abs() / 100);
    return cents < 0 ? '-$s' : s;
  }
}
