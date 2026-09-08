/// A parser-facing view of one email: just the fields a parser needs, decoupled
/// from the IMAP library so parsers stay pure and testable.
class EmailView {
  const EmailView({
    required this.fromAddress,
    required this.subject,
    required this.text,
    required this.date,
  });

  final String fromAddress;
  final String subject;
  final String text;
  final DateTime date;
}
