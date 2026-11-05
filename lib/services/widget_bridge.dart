import 'dart:convert';
import 'dart:ui' show Color, Locale, PlatformDispatcher;

import 'package:home_widget/home_widget.dart';
import 'package:intl/intl.dart';

import '../data/ledger_repository.dart';
import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../util/category_colors.dart';
import '../util/category_labels.dart';

/// Writes the home-screen widget's snapshot and asks it to redraw.
///
/// The widget renders from this snapshot alone, never from the network, so it
/// works with the app force stopped. Every string is formatted and localized
/// here, where the locale is known, and passed ready to show; the widget only
/// lays them out.
class WidgetBridge {
  static const _receiver = 'labs.affluent.rook.widget.RookGlanceWidgetReceiver';

  /// How many categories get their own segment and legend entry; the rest are
  /// grouped into one.
  static const _shownCategories = 3;

  static Future<void> update(LedgerRepository repo) async {
    try {
      final l10n = _localizations();
      final money = NumberFormat.simpleCurrency();
      final wholeMoney = NumberFormat.simpleCurrency(decimalDigits: 0);
      final accounts =
          repo.accountsWithBalances().where((a) => a.isActive).toList();
      final net = accounts.fold<int>(0, (s, a) => s + a.currentBalanceCents);

      // One line in words, in place of a mark per account: how many balances a
      // recent balance email has confirmed, and how worried to be about the
      // rest, in the same status vocabulary as the account cards.
      final states = [for (final a in accounts) _markState(a)];
      final confirmed = states.where((s) => s == 'confirmed').length;
      final status = states.isEmpty
          ? ''
          : confirmed == states.length
              ? l10n.widgetBalancesAllConfirmed(states.length)
              : l10n.widgetBalancesSomeConfirmed(confirmed, states.length);
      final level = states.contains('broken')
          ? 'broken'
          : confirmed == states.length
              ? 'ok'
              : 'attention';

      // This month's spending by category, largest first, each in the same
      // color as the app's spend donut.
      final spend = repo.spendSummary();
      final entries = spend.categories.where((e) => e.amountCents != 0).toList()
        ..sort((a, b) => b.amountCents.abs().compareTo(a.amountCents.abs()));
      final rest = entries
          .skip(_shownCategories)
          .fold<int>(0, (s, e) => s + e.amountCents.abs());
      final categories = [
        for (var i = 0; i < entries.length && i < _shownCategories; i++)
          _category(
            categoryLabel(l10n, entries[i].category),
            entries[i].amountCents.abs(),
            categoryColor(entries[i].category, i),
            wholeMoney,
          ),
        if (rest > 0)
          _category(l10n.categoryOther, rest, otherCategoryColor, wholeMoney),
      ];

      // Purchases and deposits only: reconciliation entries are bookkeeping,
      // not something that happened at a store.
      final recent = [
        for (final t in repo
            .transactions(includeTransfers: false)
            .where((t) => t.category != 'unattributed')
            .take(4))
          {
            'merchant': t.merchantDisplay ?? '',
            'amount': _signed(money, t.amountCents),
            'inflow': t.amountCents > 0,
          }
      ];

      await HomeWidget.saveWidgetData<String>(
          'label_net_worth', l10n.widgetNetWorth);
      await HomeWidget.saveWidgetData<String>(
          'net_worth', money.format(net / 100));
      await HomeWidget.saveWidgetData<String>('label_spent',
          l10n.widgetSpentIn(DateFormat.MMMM().format(DateTime.now())));
      await HomeWidget.saveWidgetData<String>(
          'month_spend', money.format(spend.totalCents.abs() / 100));
      await HomeWidget.saveWidgetData<String>('status', status);
      await HomeWidget.saveWidgetData<String>('status_level', level);
      await HomeWidget.saveWidgetData<String>(
          'categories', jsonEncode(categories));
      await HomeWidget.saveWidgetData<String>('recent', jsonEncode(recent));
      // Keys from the previous layout, which drew a mark per account and an
      // unlabeled ramp.
      await HomeWidget.saveWidgetData<String>('account_marks', null);
      await HomeWidget.saveWidgetData<String>('ramp', null);
      await HomeWidget.updateWidget(qualifiedAndroidName: _receiver);
    } catch (_) {
      // The widget is a nicety; never let its failure disrupt a sync.
    }
  }

  /// The app's strings in the device language, falling back to the first
  /// supported one. The bridge also runs from background sync, outside any
  /// widget tree, so it cannot read them from a BuildContext.
  static AppLocalizations _localizations() {
    final device = PlatformDispatcher.instance.locale;
    const supported = AppLocalizations.supportedLocales;
    final match = supported.firstWhere(
      (l) => l.languageCode == device.languageCode,
      orElse: () => supported.first,
    );
    return lookupAppLocalizations(Locale(match.languageCode));
  }

  static Map<String, Object> _category(
          String label, int cents, Color color, NumberFormat format) =>
      {
        'label': label,
        'amount': format.format(cents / 100),
        'cents': cents,
        'color': color.toARGB32(),
      };

  /// Mirrors the account card's status rule so the status line matches the
  /// app exactly.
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

  /// Money with a sign: a minus for money out, a plus for money in, as the
  /// transaction list shows it.
  static String _signed(NumberFormat money, int cents) {
    final s = money.format(cents.abs() / 100);
    return cents < 0 ? '-$s' : '+$s';
  }
}
