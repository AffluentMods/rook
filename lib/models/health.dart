/// Feed state of one issuer sender, mapped to the app's status rule.
enum SenderState {
  ok, // parsing normally: solid bone
  waiting, // configured, nothing received yet: dashed grey
  silent, // received before, nothing for longer than expected: solid amber
  failing, // mail arriving but failing to parse: solid red
}

/// One issuer sender's archive health, for a Settings row.
class SenderHealth {
  const SenderHealth({
    required this.address,
    required this.state,
    required this.arrived,
    required this.parsed,
    required this.failed,
    this.lastActivity,
    this.silentDays,
  });

  final String address;
  final SenderState state;
  final int arrived;
  final int parsed;
  final int failed;
  final DateTime? lastActivity;
  final int? silentDays;
}

/// The five figures that say whether the ledger can be trusted.
class LedgerHealth {
  const LedgerHealth({
    required this.unparsedBacklog,
    required this.openQueue,
    required this.defaultedThisMonth,
    required this.neverConfirmed,
    this.lastGapStart,
    this.lastGapEnd,
  });

  final int unparsedBacklog;
  final int openQueue;
  final int defaultedThisMonth;
  final int neverConfirmed;
  final DateTime? lastGapStart;
  final DateTime? lastGapEnd;
}
