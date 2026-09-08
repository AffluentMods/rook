import '../l10n/app_localizations.dart';

/// Renders a localized relative time such as "3 days ago".
///
/// All wording resolves through [AppLocalizations] with ICU plural forms, so
/// there is no manual pluralization or string concatenation. A null [when]
/// yields the "never confirmed" wording chosen by the caller, so callers pass
/// a non null value here.
String relativeTime(
  AppLocalizations l10n,
  DateTime when, {
  DateTime? now,
}) {
  final reference = now ?? DateTime.now();
  final delta = reference.difference(when);

  if (delta.inSeconds < 60) {
    return l10n.timeJustNow;
  }
  if (delta.inMinutes < 60) {
    return l10n.timeMinutesAgo(delta.inMinutes);
  }
  if (delta.inHours < 24) {
    return l10n.timeHoursAgo(delta.inHours);
  }
  return l10n.timeDaysAgo(delta.inDays);
}

/// Whole days between [when] and now, floored at zero. Used to decide when an
/// account should render as stale.
int daysSince(DateTime when, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  final days = reference.difference(when).inDays;
  return days < 0 ? 0 : days;
}
