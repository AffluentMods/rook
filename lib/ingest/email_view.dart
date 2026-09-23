/// A parser-facing view of one email: just the fields a parser needs, decoupled
/// from the IMAP library so parsers stay pure and testable.
class EmailView {
  const EmailView({
    required this.fromAddress,
    required this.subject,
    required this.text,
    required this.date,
    this.alternateText,
  });

  final String fromAddress;
  final String subject;
  final String text;
  final DateTime date;

  /// The message's other rendering, when it has two: the HTML part as text,
  /// where [text] came from the plain part. Issuers' plain parts are sometimes
  /// worded differently from the HTML a template was written against, so a
  /// failed parse gets a second try on this.
  final String? alternateText;

  /// The same message read through its other rendering.
  EmailView withText(String text) => EmailView(
        fromAddress: fromAddress,
        subject: subject,
        text: text,
        date: date,
      );
}
