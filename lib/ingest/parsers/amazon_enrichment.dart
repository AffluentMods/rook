import '../email_view.dart';
import '../parser.dart';

/// One parsed Amazon order line, awaiting a match to a card transaction.
class AmazonShipment {
  const AmazonShipment({
    required this.itemTitle,
    required this.orderedAt,
    this.orderId,
    this.amountCents,
    this.extraItems = 0,
  });

  final String itemTitle;
  final DateTime orderedAt;
  final String? orderId;

  /// Nullable: not every email states a shipment total. The matcher tolerates
  /// a null amount by simply not matching that shipment.
  final int? amountCents;

  /// Count of further items in the same shipment beyond [itemTitle], joined
  /// into the detail line as "and N more".
  final int extraItems;
}

/// Produces [AmazonShipment] rows, never transactions. Amazon never charges the
/// card; the issuer does, so creating a transaction here would double count.
/// Coverage is expected to be partial: an order splits into one charge per
/// shipment, so an order total often equals no single charge. Misses are fine
/// and never raise a queue item.
///
/// Note: this extractor is intentionally conservative and is written against
/// the documented shape of Amazon order and shipment mail. It should be tuned
/// against a real captured fixture; until then it returns nothing rather than
/// guess a wrong item title.
class AmazonEnrichmentParser {
  static final RegExp _orderId = RegExp(r'(\d{3}-\d{7}-\d{7})');
  static final RegExp _total = RegExp(
    r'(?:Order Total|Grand Total|Total Before Tax|Item Subtotal|Total)\s*:?\s*\$\s*([\d,]+\.\d{2})',
    caseSensitive: false,
  );

  List<AmazonShipment> parse(EmailView email) {
    final orderId = _orderId.firstMatch(email.text)?.group(1);
    final totalMatch = _total.firstMatch(email.text);
    final amount = totalMatch != null ? centsFromString(totalMatch.group(1)!) : null;

    final titles = _extractTitles(email.text);
    if (titles.isEmpty) return const [];

    return [
      AmazonShipment(
        itemTitle: titles.first,
        extraItems: titles.length - 1,
        orderId: orderId,
        amountCents: amount,
        orderedAt: email.date,
      ),
    ];
  }

  /// Candidate item titles: non-empty lines that read like a product name
  /// rather than a label, a price, or boilerplate. Deliberately strict so a
  /// wrong title never lands in the detail line.
  List<String> _extractTitles(String text) {
    final out = <String>[];
    for (final rawLine in text.split('\n')) {
      final line = rawLine.trim();
      if (line.length < 10 || line.length > 120) continue;
      if (line.contains(r'$')) continue;
      if (!RegExp(r'[A-Za-z]').hasMatch(line)) continue;
      if (RegExp(
        r'(order|shipp|deliver|arriv|track|total|tax|thank|amazon\.com|view|return|account|confirm)',
        caseSensitive: false,
      ).hasMatch(line)) {
        continue;
      }
      // A title usually has several words.
      if (line.split(RegExp(r'\s+')).length < 2) continue;
      out.add(line);
    }
    return out;
  }
}
