# Rook

A personal finance ledger that lives entirely on your phone. No server, no paid
aggregator, no stored bank credentials. Rook builds one ledger from two things
your institutions already send you, and reconciles it against the balances they
state.

- **Push notifications** (real time): a notification listener captures issuer
  alerts on the device, even when the app is closed.
- **Email** (complete): the app reads issuer alert emails from a Gmail over IMAP
  and reconciles against them.

Everything is stored in a local SQLite database and processed on the device.
Nothing is uploaded anywhere.

## The idea

Every other finance app renders a balance as if it were gospel. Rook treats the
transaction stream and the periodic balance alert as two different things: the
stream is the running ledger, and each balance alert is a free correctness check
on it. When Rook's computed balance and the stated balance disagree, the
difference (drift) localizes exactly where ingest missed or duplicated
something, instead of quietly poisoning every number forever.

Consequences that shape the whole design:

- **Balances are append only.** A new figure is a new observation, never an
  overwrite. The displayed balance is the latest observation plus the
  transactions since.
- **Integer cents everywhere.** No floating point touches money at any layer.
- **Parsers never guess.** A parser that cannot extract its data returns nothing
  (which shows up as drift and gets fixed) rather than inventing a number.
- **Certainty is visible.** The left rule on every row encodes confirmed,
  provisional, drift, transfer, or broken. Color is reserved for the direction
  of money; chrome is bone and outlines; every figure is monospaced with tabular
  digits.

## Supported institutions

Parsers ship for Capital One, American Express, Citi, Synchrony, and Sound Credit
Union, plus Amazon order/shipment mail for enriching card charges with item
names. Accounts are **not** configured in the source: Rook discovers them from
your own mail at runtime, keyed by institution and the last four the alert
prints, and names them (for example "Capital One ••1234") until you
rename them (long press an account).

Adding another institution is a parser plus a routing entry; see
[Adding an issuer](#adding-an-issuer).

## Requirements

- Flutter (stable, Dart 3.10+)
- An Android device or emulator (Android 7.0 / API 24+)

## Build and run

```bash
flutter pub get
flutter run
```

To build an installable APK and install it on a connected device:

```bash
flutter build apk --release
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Use `adb install -r` for updates too: it replaces the app and keeps its data.
`flutter install` uninstalls the previous version first, which erases the
ledger and forces a full re-sync from Gmail.

### Release signing

Release builds are signed from `android/key.properties` (gitignored). Without
it, they fall back to the debug key, which is fine for local use but means a
reinstall can wipe app data (a different signature is treated as a different
app). To sign with your own key, create a keystore and point `key.properties` at
it:

```bash
keytool -genkeypair -v -keystore android/rook-release.jks \
  -keyalg RSA -keysize 2048 -validity 10000 -alias rook
```

```properties
# android/key.properties
storePassword=<your store password>
keyPassword=<your key password>
keyAlias=rook
storeFile=rook-release.jks
```

Back up the keystore and `key.properties` safely and never commit them. Losing
the keystore means you can no longer update an installed build under the same
signature.

## First time setup on the phone

1. **Mailbox** (Settings tab):
   - Set the Gmail address that receives your issuer alerts.
   - Set a Gmail **app password** (not your normal password). Turn on 2 step
     verification for the account, then create one at Google Account, Security,
     App passwords. It is a 16 character code. Note: do not enroll the account in
     Advanced Protection, which disables app passwords.
2. **Issuer senders**: tap **Add default issuers** to seed the known issuer
   addresses, or **Add sender** to add your own. Only mail from these senders is
   read, so Rook never touches your other email.
3. **Notification capture** (optional, for real time): tap **Open capture
   settings** and grant notification access so the push layer runs even when the
   app is closed. Rook reads notifications only from the issuer apps it knows
   (American Express, Capital One, Citi, Synchrony and Sound Credit Union) and
   ignores every other app's unread. Today it reads the Amex account snapshot,
   which states the card's balance; the others are kept so a parser can read
   them later. A notification still in the shade when access is granted counts
   too.

Pull to refresh, or wait for the periodic background sync. The first sync pulls
roughly the last five months of issuer mail and rebuilds the ledger from it, so
the archive in Gmail is the source of truth: a reinstall loses nothing that mail
still holds.

## Home screen widget

A translucent Glance widget shows net worth and this month's spending. As it
grows taller it adds spending by category (in the app's category colors), how
many balances are confirmed (by the same certainty rule as the app), and recent
transactions. Tapping it opens the app. It renders from a local snapshot, so it
works with the app closed and no network.

## Fixing things by hand

Tap an account to update its balance from what your bank's app shows, add a
transaction the alerts missed, or see every balance it has recorded. Tap a
transaction to change its category, correct its amount, date or name, or remove
it (with undo).

Edits follow the same rules as everything else. A balance you enter is a new
balance, not an overwrite: the difference is booked as an adjustment, so the
ledger still adds up. A corrected or removed transaction is voided rather than
deleted, so it stays in the ledger and its alert cannot bring it back.

A card paid from a bank account often reaches Rook only as the card's next
balance: less owed than expected, booked as an unexplained difference, while
the bank still counts the money. Tap that difference (or its review item) and
choose "It was a payment": the difference becomes a payment, and the bank
account gets the matching side, so its balance goes down too.

Two accounts that are really one card (one made from a message that printed no
card number, one from a message that did) can be merged from the account's
menu. Messages that could not be placed while there were two get read again on
the next sync.

## Adding an issuer

1. Write `lib/ingest/parsers/<issuer>.dart` implementing `MailParser`. Extract
   the `last4`, amounts as integer cents, and the issuer's stated date. Return
   nothing rather than guess.
2. Register it in `lib/ingest/registry.dart` with `(sender, subject) -> kind`
   routes, and add the issuer to `institutionDisplayNames` /
   `institutionAccountTypes` in `lib/ingest/parser.dart`.
3. Add a redacted fixture and a test in `test/parsers_test.dart` using **fake**
   amounts, merchants, and card numbers.

## Privacy and security

- Everything runs on the device. Nothing is uploaded.
- The Gmail app password is held in the Android Keystore (EncryptedShared\
  Preferences), never in plain preferences or the database.
- No secrets are committed to this repository; credentials are entered on the
  device at runtime.
- No real account numbers, balances, or merchant history belong in the source or
  tests. Fixtures use fake values.

## License

MIT. See [LICENSE](LICENSE).
