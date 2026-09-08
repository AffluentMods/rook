import '../util/json.dart';

/// The type of a review queue item, mirroring the server `queue_kind` enum.
///
/// The queue is the reason the ledger stays honest. Each kind marks a specific
/// gap the automated pipeline could not resolve on its own.
enum QueueKind {
  parseFailure,
  unmatchedTransfer,
  boundaryAmbiguous,
  feedSilent,
  unattributed,
  unknown;

  static QueueKind fromSlug(String? slug) {
    switch (slug) {
      case 'parse_failure':
        return QueueKind.parseFailure;
      case 'unmatched_transfer':
        return QueueKind.unmatchedTransfer;
      case 'boundary_ambiguous':
        return QueueKind.boundaryAmbiguous;
      case 'feed_silent':
        return QueueKind.feedSilent;
      case 'unattributed':
        return QueueKind.unattributed;
      default:
        return QueueKind.unknown;
    }
  }
}

/// An open item awaiting human review, from GET /v1/queue.
class QueueItem {
  const QueueItem({
    required this.id,
    required this.kind,
    required this.summary,
    required this.createdAt,
    this.accountId,
    this.payload,
  });

  final int id;
  final QueueKind kind;
  final String summary;
  final DateTime createdAt;
  final int? accountId;
  final Map<String, dynamic>? payload;

  factory QueueItem.fromJson(Map<String, dynamic> json) {
    final rawPayload = json['payload'];
    return QueueItem(
      id: Json.asInt(json['id']),
      kind: QueueKind.fromSlug(Json.asStringOrNull(json['kind'])),
      summary: Json.asString(json['summary']),
      createdAt: Json.asDateTimeOrNull(json['created_at']) ?? DateTime.now(),
      accountId: Json.asIntOrNull(json['account_id']),
      payload: rawPayload is Map<String, dynamic> ? rawPayload : null,
    );
  }
}
