/// Small, defensive accessors for decoding API JSON.
///
/// The API is the single source of truth, but the app should never crash on a
/// field that is missing, null, or a slightly different numeric type than
/// expected. These helpers coerce conservatively and fall back rather than
/// throw, so a malformed field degrades one value instead of a whole screen.
class Json {
  const Json._();

  static int asInt(Object? value, {int fallback = 0}) {
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value) ?? fallback;
    return fallback;
  }

  static int? asIntOrNull(Object? value) {
    if (value == null) return null;
    if (value is int) return value;
    if (value is num) return value.round();
    if (value is String) return int.tryParse(value);
    return null;
  }

  static String? asStringOrNull(Object? value) {
    if (value == null) return null;
    return value.toString();
  }

  static String asString(Object? value, {String fallback = ''}) {
    if (value == null) return fallback;
    return value.toString();
  }

  static bool asBool(Object? value, {bool fallback = false}) {
    if (value is bool) return value;
    if (value is String) return value.toLowerCase() == 'true';
    if (value is num) return value != 0;
    return fallback;
  }

  /// Parses an ISO 8601 timestamp to local time. Returns null on any failure so
  /// callers can render a "never" or "unknown" state instead of a wrong date.
  static DateTime? asDateTimeOrNull(Object? value) {
    if (value == null) return null;
    if (value is DateTime) return value.toLocal();
    final text = value.toString();
    if (text.isEmpty) return null;
    return DateTime.tryParse(text)?.toLocal();
  }
}
