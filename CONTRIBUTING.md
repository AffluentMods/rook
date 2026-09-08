# Contributing to Rook

Rook reads a handful of institutions' alert emails and reconciles them into one
on-device ledger. The two things you are most likely to do are **fix a parser
that an issuer changed** and **add a new issuer**. Both are small.

## A feed went red: fixing a broken parser

When an issuer changes their email layout, the parser stops matching. Rook does
not guess, so this surfaces loudly rather than silently corrupting numbers:

- Settings shows that sender's row **red**: "N arrived, 0 parsed".
- A **parse failure** appears in the Queue tab.
- Reconciliation drift flags the affected account and week.

To fix it:

1. Open the **Queue** tab, find the parse failure, and tap **View email**. That
   shows the exact text the parser saw (and the failure reason). Copy it.
2. Update the pattern in `lib/ingest/parsers/<issuer>.dart` so it matches the
   new wording. Prefer adding a fallback pattern over replacing the old one, so
   both the old and new layouts parse (see `synchrony.dart` and `citi.dart` for
   examples).
3. **Bump the parser's `version`** getter. This is what makes the fix
   retroactive.
4. Add the new redacted sample to `test/fixtures/mail/` and run the tests.
5. Reinstall. On the next sync, Rook re-fetches and re-parses the messages that
   failed before; they parse, and their queue items clear automatically.

Nothing is lost: the archive is re-parsed, so history backfills.

## Adding an issuer

1. Write `lib/ingest/parsers/<issuer>.dart` implementing `MailParser`. Rules:
   - Extract the account's `last4`, amounts as **integer cents**, and the
     issuer's **stated date** (never the receipt time).
   - Return an empty `ParseResult` only for a template that genuinely carries no
     data. Otherwise `throw ParseError(...)`. Never return a partial or guessed
     result.
2. Register routes in `lib/ingest/registry.dart` as `(sender, subject) -> kind`.
   A subject may be a substring or a `RegExp`.
3. Add the institution to `institutionDisplayNames` and
   `institutionAccountTypes` in `lib/ingest/parser.dart`. Accounts are created
   automatically from the first email; nothing else is needed.
4. Add a redacted `.eml` to `test/fixtures/mail/` and, for precise assertions, a
   test in `test/parsers_test.dart`.

## Project rules

- **No real data in the repo.** Fixtures and tests use fake amounts, merchants,
  and card numbers. Never commit a real account number, balance, or a keystore.
- **Integer cents only.** No floating point touches money, anywhere.
- **Append-only ledger.** Corrections are new rows; balances are never
  overwritten.
- **All user-facing strings go through l10n** (`lib/l10n/app_en.arb`, then
  `flutter gen-l10n`). Each key needs an `@description`.
- **No em dashes** anywhere: source, UI strings, comments, docs.

## Before opening a PR

```bash
flutter pub get
flutter gen-l10n
flutter analyze
flutter test
```

CI runs analyze and test on every pull request.
