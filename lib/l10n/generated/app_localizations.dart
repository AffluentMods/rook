import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'generated/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[Locale('en')];

  /// Application name shown in the app bar and task switcher.
  ///
  /// In en, this message translates to:
  /// **'Rook'**
  String get appTitle;

  /// Bottom navigation label for the overview screen.
  ///
  /// In en, this message translates to:
  /// **'Overview'**
  String get navOverview;

  /// Bottom navigation label for the accounts screen.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get navAccounts;

  /// Bottom navigation label for the transactions screen.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get navTransactions;

  /// Bottom navigation label for the review queue screen.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get navQueue;

  /// Bottom navigation label for the settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get navSettings;

  /// Button that retries a failed load.
  ///
  /// In en, this message translates to:
  /// **'Retry'**
  String get actionRetry;

  /// Button that refreshes the current data.
  ///
  /// In en, this message translates to:
  /// **'Refresh'**
  String get actionRefresh;

  /// Button that saves the current form.
  ///
  /// In en, this message translates to:
  /// **'Save'**
  String get actionSave;

  /// Button that dismisses a dialog without saving.
  ///
  /// In en, this message translates to:
  /// **'Cancel'**
  String get actionCancel;

  /// Button that closes a sheet or dialog.
  ///
  /// In en, this message translates to:
  /// **'Close'**
  String get actionClose;

  /// Button that opens an editor for the selected item.
  ///
  /// In en, this message translates to:
  /// **'Edit'**
  String get actionEdit;

  /// Generic loading indicator label.
  ///
  /// In en, this message translates to:
  /// **'Loading'**
  String get loading;

  /// Fallback error title when no specific cause is known.
  ///
  /// In en, this message translates to:
  /// **'Something went wrong'**
  String get errorGeneric;

  /// Body shown when a local data load fails.
  ///
  /// In en, this message translates to:
  /// **'Could not load your data. Pull down to refresh.'**
  String get errorLoadBody;

  /// Shown when the server address has not been set in settings.
  ///
  /// In en, this message translates to:
  /// **'No server configured'**
  String get errorNoServer;

  /// Guidance shown alongside the no server configured error.
  ///
  /// In en, this message translates to:
  /// **'Add your server address and access token in Settings to start syncing.'**
  String get errorNoServerBody;

  /// Shown when the API rejects the bearer token.
  ///
  /// In en, this message translates to:
  /// **'Access was refused'**
  String get errorUnauthorized;

  /// Guidance for a rejected bearer token.
  ///
  /// In en, this message translates to:
  /// **'The access token was rejected. Check the token in Settings.'**
  String get errorUnauthorizedBody;

  /// Shown when the server is unreachable over the network.
  ///
  /// In en, this message translates to:
  /// **'Cannot reach the server'**
  String get errorNetwork;

  /// Guidance for an unreachable server.
  ///
  /// In en, this message translates to:
  /// **'The ledger service did not respond. It may be offline, or the device may be off the private network.'**
  String get errorNetworkBody;

  /// Shown when the pinned certificate hash does not match.
  ///
  /// In en, this message translates to:
  /// **'Server identity did not match'**
  String get errorCertPin;

  /// Guidance for a certificate pin mismatch.
  ///
  /// In en, this message translates to:
  /// **'The server certificate did not match the pinned identity. This can happen after a certificate rotation, or it can indicate an interception attempt.'**
  String get errorCertPinBody;

  /// Label above the total net worth figure on the overview.
  ///
  /// In en, this message translates to:
  /// **'Net worth'**
  String get overviewNetWorth;

  /// Heading for the current month spend breakdown.
  ///
  /// In en, this message translates to:
  /// **'Spending this month'**
  String get overviewSpendThisMonth;

  /// Empty state for the spend breakdown when there is nothing to show.
  ///
  /// In en, this message translates to:
  /// **'No spending recorded yet this month'**
  String get overviewSpendEmpty;

  /// Queue summary shown on the overview, links to the queue screen.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No items need attention} =1{1 item needs attention} other{{count} items need attention}}'**
  String overviewOpenItems(int count);

  /// Button that opens the review queue from the overview.
  ///
  /// In en, this message translates to:
  /// **'Review'**
  String get overviewViewQueue;

  /// Banner on the overview when accounts have had no recent balance. The accounts are named on the line below it.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 balance is out of date} other{{count} balances are out of date}}'**
  String driftBannerBody(int count);

  /// Title of the accounts screen.
  ///
  /// In en, this message translates to:
  /// **'Accounts'**
  String get accountsTitle;

  /// Empty state when the API returns no accounts.
  ///
  /// In en, this message translates to:
  /// **'No accounts configured'**
  String get accountsEmpty;

  /// Heading over checking and savings accounts in the accounts list.
  ///
  /// In en, this message translates to:
  /// **'Bank accounts'**
  String get accountTypeDepository;

  /// Heading over credit card accounts in the accounts list.
  ///
  /// In en, this message translates to:
  /// **'Credit cards'**
  String get accountTypeCredit;

  /// Stale indicator for an account whose balance has not been confirmed recently.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed in {days, plural, =1{1 day} other{{days} days}}'**
  String accountStaleWarning(int days);

  /// Explains that an account has no live feed, for example Synchrony.
  ///
  /// In en, this message translates to:
  /// **'No feed is configured for this account. The balance shown may be from a file import, or absent.'**
  String get accountUnconfiguredNote;

  /// Label for the net total across all accounts.
  ///
  /// In en, this message translates to:
  /// **'Net'**
  String get accountsNet;

  /// Title of the dialog for renaming an account, and its long-press action.
  ///
  /// In en, this message translates to:
  /// **'Rename account'**
  String get accountRename;

  /// Title of the transactions screen.
  ///
  /// In en, this message translates to:
  /// **'Transactions'**
  String get transactionsTitle;

  /// Empty state for the transactions list.
  ///
  /// In en, this message translates to:
  /// **'No transactions to show'**
  String get transactionsEmpty;

  /// Badge for a transaction that has not been reconciled against a balance.
  ///
  /// In en, this message translates to:
  /// **'Provisional'**
  String get txnStatusProvisional;

  /// Badge for a transaction confirmed by reconciliation or import.
  ///
  /// In en, this message translates to:
  /// **'Confirmed'**
  String get txnStatusConfirmed;

  /// Badge for a transaction that was voided.
  ///
  /// In en, this message translates to:
  /// **'Voided'**
  String get txnStatusVoided;

  /// Badge marking a transaction as an internal transfer, excluded from spend.
  ///
  /// In en, this message translates to:
  /// **'Transfer'**
  String get txnTransfer;

  /// Shown for an authorization that has not yet posted.
  ///
  /// In en, this message translates to:
  /// **'Pending'**
  String get txnPending;

  /// Placeholder category for a transaction with no category set.
  ///
  /// In en, this message translates to:
  /// **'Uncategorized'**
  String get txnUncategorized;

  /// Title of the transaction edit sheet.
  ///
  /// In en, this message translates to:
  /// **'Edit transaction'**
  String get txnEditTitle;

  /// Label for the category field in the edit sheet.
  ///
  /// In en, this message translates to:
  /// **'Category'**
  String get txnFieldCategory;

  /// Label for the merchant field in the edit sheet.
  ///
  /// In en, this message translates to:
  /// **'Merchant'**
  String get txnFieldMerchant;

  /// Label for the notes field in the edit sheet.
  ///
  /// In en, this message translates to:
  /// **'Notes'**
  String get txnFieldNotes;

  /// Toggle that marks a transaction as an internal transfer.
  ///
  /// In en, this message translates to:
  /// **'Mark as transfer'**
  String get txnMarkTransfer;

  /// Confirmation shown after saving a transaction edit.
  ///
  /// In en, this message translates to:
  /// **'Transaction updated'**
  String get txnSaved;

  /// Filter option that shows transactions across every account.
  ///
  /// In en, this message translates to:
  /// **'All accounts'**
  String get txnFilterAllAccounts;

  /// Toggle that includes internal transfers in the list.
  ///
  /// In en, this message translates to:
  /// **'Show transfers'**
  String get txnIncludeTransfers;

  /// Day-group label for transactions that occurred today.
  ///
  /// In en, this message translates to:
  /// **'today'**
  String get txnDayToday;

  /// Title of the review queue screen.
  ///
  /// In en, this message translates to:
  /// **'Queue'**
  String get queueTitle;

  /// Count of open queue items shown next to the title.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 open} other{{count} open}}'**
  String queueOpenCount(int count);

  /// Empty state for the review queue.
  ///
  /// In en, this message translates to:
  /// **'Nothing needs attention'**
  String get queueEmpty;

  /// Button that marks a queue item resolved.
  ///
  /// In en, this message translates to:
  /// **'Resolve'**
  String get queueResolve;

  /// Button on a parse failure that opens the archived email text.
  ///
  /// In en, this message translates to:
  /// **'View email'**
  String get queueViewEmail;

  /// Label for the parser's failure reason above the email text.
  ///
  /// In en, this message translates to:
  /// **'Reason'**
  String get queueEmailReason;

  /// Shown when a failing message has no archived body text to view.
  ///
  /// In en, this message translates to:
  /// **'No stored text for this message.'**
  String get queueEmailEmpty;

  /// Button that copies the failing email text to the clipboard.
  ///
  /// In en, this message translates to:
  /// **'Copy'**
  String get queueCopy;

  /// Confirmation after copying the email text.
  ///
  /// In en, this message translates to:
  /// **'Copied to clipboard'**
  String get queueCopied;

  /// Confirmation shown after resolving a queue item.
  ///
  /// In en, this message translates to:
  /// **'Item resolved'**
  String get queueResolved;

  /// Queue item type for a message that could not be parsed.
  ///
  /// In en, this message translates to:
  /// **'Parse failure'**
  String get queueKindParseFailure;

  /// Queue item type for a transfer that could not be paired automatically.
  ///
  /// In en, this message translates to:
  /// **'Unmatched transfer'**
  String get queueKindUnmatchedTransfer;

  /// Queue item type for drift that two boundary transactions could explain.
  ///
  /// In en, this message translates to:
  /// **'Boundary ambiguity'**
  String get queueKindBoundaryAmbiguous;

  /// Queue item type for an account whose feed stopped arriving.
  ///
  /// In en, this message translates to:
  /// **'Silent feed'**
  String get queueKindFeedSilent;

  /// Queue item type for a large unattributed reconciliation remainder.
  ///
  /// In en, this message translates to:
  /// **'Unexplained drift'**
  String get queueKindUnattributed;

  /// Title of the settings screen.
  ///
  /// In en, this message translates to:
  /// **'Settings'**
  String get settingsTitle;

  /// Section header for server connection settings.
  ///
  /// In en, this message translates to:
  /// **'Connection'**
  String get settingsConnectionSection;

  /// Label for the server base URL field.
  ///
  /// In en, this message translates to:
  /// **'Server address'**
  String get settingsServerUrl;

  /// Placeholder example for the server address field.
  ///
  /// In en, this message translates to:
  /// **'https://ledger.your-tailnet.ts.net:8420'**
  String get settingsServerUrlHint;

  /// Label for the bearer token field.
  ///
  /// In en, this message translates to:
  /// **'Access token'**
  String get settingsToken;

  /// Placeholder for the access token field.
  ///
  /// In en, this message translates to:
  /// **'Paste the bearer token'**
  String get settingsTokenHint;

  /// Button that checks reachability and authentication.
  ///
  /// In en, this message translates to:
  /// **'Test connection'**
  String get settingsTestConnection;

  /// Shown when the test connection succeeds.
  ///
  /// In en, this message translates to:
  /// **'Connected'**
  String get settingsConnectionOk;

  /// Shown when the test connection fails.
  ///
  /// In en, this message translates to:
  /// **'Connection failed'**
  String get settingsConnectionFailed;

  /// Confirmation shown after saving settings.
  ///
  /// In en, this message translates to:
  /// **'Settings saved'**
  String get settingsSaved;

  /// Section header for the Gmail sync settings.
  ///
  /// In en, this message translates to:
  /// **'Email sync'**
  String get settingsGmailSection;

  /// Explains how email sync works.
  ///
  /// In en, this message translates to:
  /// **'Rook reads issuer alert emails from this Gmail over IMAP using an app password (needs 2-step verification on the account). Nothing leaves your phone.'**
  String get settingsGmailExplainer;

  /// Label for the Gmail address field.
  ///
  /// In en, this message translates to:
  /// **'Gmail address'**
  String get settingsGmailAddress;

  /// Placeholder for the Gmail address field.
  ///
  /// In en, this message translates to:
  /// **'youralerts@gmail.com'**
  String get settingsGmailAddressHint;

  /// Label for the Gmail app password field.
  ///
  /// In en, this message translates to:
  /// **'App password'**
  String get settingsGmailAppPassword;

  /// Placeholder for the app password field.
  ///
  /// In en, this message translates to:
  /// **'16-character app password'**
  String get settingsGmailAppPasswordHint;

  /// Button that runs an email sync immediately.
  ///
  /// In en, this message translates to:
  /// **'Sync now'**
  String get settingsSyncNow;

  /// Shown while a sync is in progress.
  ///
  /// In en, this message translates to:
  /// **'Syncing'**
  String get settingsSyncing;

  /// Shown when a sync succeeds.
  ///
  /// In en, this message translates to:
  /// **'Sync complete'**
  String get settingsSyncOk;

  /// Shown when a sync fails.
  ///
  /// In en, this message translates to:
  /// **'Sync failed'**
  String get settingsSyncFailed;

  /// Shows how recently email was synced.
  ///
  /// In en, this message translates to:
  /// **'Last synced {time}'**
  String settingsLastSynced(String time);

  /// Shown when no sync has happened.
  ///
  /// In en, this message translates to:
  /// **'Not synced yet'**
  String get settingsNeverSynced;

  /// Label for the issuer sender allowlist field.
  ///
  /// In en, this message translates to:
  /// **'Issuer sender addresses'**
  String get settingsSendersLabel;

  /// Hint for the issuer senders field.
  ///
  /// In en, this message translates to:
  /// **'One email address per line'**
  String get settingsSendersHint;

  /// Reassurance that all data stays on the device.
  ///
  /// In en, this message translates to:
  /// **'Everything runs on this phone. Nothing is uploaded.'**
  String get settingsOnDeviceNote;

  /// Section header for the Android capture settings.
  ///
  /// In en, this message translates to:
  /// **'Notification capture'**
  String get settingsCaptureSection;

  /// Label for the notification listener permission status.
  ///
  /// In en, this message translates to:
  /// **'Capture permission'**
  String get settingsCaptureStatus;

  /// Shown when the notification listener permission is active.
  ///
  /// In en, this message translates to:
  /// **'Granted'**
  String get settingsCaptureGranted;

  /// Shown when the notification listener permission is missing.
  ///
  /// In en, this message translates to:
  /// **'Not granted'**
  String get settingsCaptureDenied;

  /// Button that deep links to the system notification access settings.
  ///
  /// In en, this message translates to:
  /// **'Open capture settings'**
  String get settingsGrantCapture;

  /// Explains what the notification capture layer does.
  ///
  /// In en, this message translates to:
  /// **'The push capture layer runs on the device even when this app is closed. It reads issuer notifications only and adds them to your local ledger. It never depends on this app being open.'**
  String get settingsCaptureExplainer;

  /// Toggle label for notification package discovery mode.
  ///
  /// In en, this message translates to:
  /// **'Discovery mode'**
  String get settingsDiscoveryMode;

  /// Explains the discovery mode toggle.
  ///
  /// In en, this message translates to:
  /// **'Logs the package name of every notification for a short period so the issuer apps can be identified. Leave this off during normal use.'**
  String get settingsDiscoveryModeExplainer;

  /// Section header for app information.
  ///
  /// In en, this message translates to:
  /// **'About'**
  String get settingsAboutSection;

  /// Displays the app version string.
  ///
  /// In en, this message translates to:
  /// **'Version {version}'**
  String settingsVersion(String version);

  /// Reminder that the app does not mutate ledger state beyond corrections.
  ///
  /// In en, this message translates to:
  /// **'This app is read only. All ledger logic runs on the server.'**
  String get settingsReadOnlyNote;

  /// Relative time for a moment within the last minute.
  ///
  /// In en, this message translates to:
  /// **'just now'**
  String get timeJustNow;

  /// Relative time in minutes.
  ///
  /// In en, this message translates to:
  /// **'{minutes, plural, =1{1 minute ago} other{{minutes} minutes ago}}'**
  String timeMinutesAgo(int minutes);

  /// Relative time in hours.
  ///
  /// In en, this message translates to:
  /// **'{hours, plural, =1{1 hour ago} other{{hours} hours ago}}'**
  String timeHoursAgo(int hours);

  /// Relative time in days.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day ago} other{{days} days ago}}'**
  String timeDaysAgo(int days);

  /// Category for reconciliation remainder that could not be matched to a real transaction.
  ///
  /// In en, this message translates to:
  /// **'Unattributed'**
  String get categoryUnattributed;

  /// Spending category for grocery stores.
  ///
  /// In en, this message translates to:
  /// **'Groceries'**
  String get categoryGroceries;

  /// Spending category for restaurants and food service.
  ///
  /// In en, this message translates to:
  /// **'Dining'**
  String get categoryDining;

  /// Spending category for fuel, transit, and rideshare.
  ///
  /// In en, this message translates to:
  /// **'Transport'**
  String get categoryTransport;

  /// Spending category for general retail.
  ///
  /// In en, this message translates to:
  /// **'Shopping'**
  String get categoryShopping;

  /// Spending category for utility bills.
  ///
  /// In en, this message translates to:
  /// **'Utilities'**
  String get categoryUtilities;

  /// Category for money entering net worth.
  ///
  /// In en, this message translates to:
  /// **'Income'**
  String get categoryIncome;

  /// Category grouping internal transfers.
  ///
  /// In en, this message translates to:
  /// **'Transfers'**
  String get categoryTransfers;

  /// Catch all spending category.
  ///
  /// In en, this message translates to:
  /// **'Other'**
  String get categoryOther;

  /// Spending category for general retail and household goods.
  ///
  /// In en, this message translates to:
  /// **'Household'**
  String get categoryHousehold;

  /// Spending category for dining, streaming, games, and the catch all.
  ///
  /// In en, this message translates to:
  /// **'Entertainment'**
  String get categoryEntertainment;

  /// Note under a transaction whose category came from the catch all rather than a rule.
  ///
  /// In en, this message translates to:
  /// **'assigned by default'**
  String get categoryFrom;

  /// Header badge on the reconcile result sheet after a normal reconcile.
  ///
  /// In en, this message translates to:
  /// **'reconciled'**
  String get reconcileBadgeDone;

  /// Header badge on the reconcile result sheet for the first ever balance on an account.
  ///
  /// In en, this message translates to:
  /// **'opening reconcile'**
  String get reconcileBadgeOpening;

  /// Length of the reconcile window in days.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day} other{{days} days}}'**
  String reconcileWindow(int days);

  /// Subtitle on the opening reconcile sheet.
  ///
  /// In en, this message translates to:
  /// **'first balance ever received'**
  String get reconcileFirstBalance;

  /// Explanatory note on the opening reconcile sheet.
  ///
  /// In en, this message translates to:
  /// **'The ledger only holds activity since Rook started running. This adjustment is the difference between that and your real balance. It is expected once per account.'**
  String get reconcileOpeningNote;

  /// Arithmetic line label for the balance carried in from the previous anchor.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get reconcileLineOpeningBalance;

  /// Arithmetic line label for the sum of transactions in the window.
  ///
  /// In en, this message translates to:
  /// **'Ledger activity'**
  String get reconcileLineActivity;

  /// Arithmetic line label for the expected balance.
  ///
  /// In en, this message translates to:
  /// **'Expected'**
  String get reconcileLineExpected;

  /// Arithmetic line label for the balance the issuer stated.
  ///
  /// In en, this message translates to:
  /// **'Observed'**
  String get reconcileLineObserved;

  /// Arithmetic line label for observed minus expected.
  ///
  /// In en, this message translates to:
  /// **'Drift'**
  String get reconcileLineDrift;

  /// Opening reconcile line label for the running ledger balance.
  ///
  /// In en, this message translates to:
  /// **'Ledger says'**
  String get reconcileLedgerSays;

  /// Opening reconcile line label for the balance the issuer stated.
  ///
  /// In en, this message translates to:
  /// **'Bank says'**
  String get reconcileBankSays;

  /// Opening reconcile line label for the one time adjustment booked.
  ///
  /// In en, this message translates to:
  /// **'Opening adjustment'**
  String get reconcileOpeningAdjustment;

  /// Section label listing what the reconcile changed.
  ///
  /// In en, this message translates to:
  /// **'what changed'**
  String get reconcileWhatChanged;

  /// Count of transactions confirmed by this reconcile.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 transaction confirmed} other{{count} transactions confirmed}}'**
  String reconcileTxnsConfirmed(int count);

  /// Secondary line under the confirmed transactions row.
  ///
  /// In en, this message translates to:
  /// **'now counted as verified'**
  String get reconcileNowVerified;

  /// Row shown when a small drift is booked to unattributed.
  ///
  /// In en, this message translates to:
  /// **'Unattributed booked'**
  String get reconcileUnattributedBooked;

  /// Secondary line for a small unattributed drift that needs no action.
  ///
  /// In en, this message translates to:
  /// **'below the threshold, no action'**
  String get reconcileNoAction;

  /// Row shown when the opening adjustment is booked.
  ///
  /// In en, this message translates to:
  /// **'Opening adjustment booked'**
  String get reconcileOpeningBooked;

  /// Secondary line noting the opening adjustment is excluded from the baseline.
  ///
  /// In en, this message translates to:
  /// **'excluded from drift baseline'**
  String get reconcileOpeningExcluded;

  /// Section label above the drift baseline chart.
  ///
  /// In en, this message translates to:
  /// **'drift baseline'**
  String get reconcileBaseline;

  /// Closing note on the opening reconcile sheet.
  ///
  /// In en, this message translates to:
  /// **'Next balance is the first real check. Drift should be small from there.'**
  String get reconcileNextCheck;

  /// Primary button dismissing the reconcile result sheet.
  ///
  /// In en, this message translates to:
  /// **'Done'**
  String get reconcileDone;

  /// Primary button confirming the opening reconcile.
  ///
  /// In en, this message translates to:
  /// **'Set opening balance'**
  String get reconcileSetOpening;

  /// Secondary action when drift is large enough to review.
  ///
  /// In en, this message translates to:
  /// **'Review in queue'**
  String get reconcileReviewInQueue;

  /// Toggle label to apply the correction to every transaction of a merchant.
  ///
  /// In en, this message translates to:
  /// **'Remember for all {merchant}'**
  String correctionRemember(String merchant);

  /// Explains how many rows a merchant wide correction affects.
  ///
  /// In en, this message translates to:
  /// **'Applies to {count, plural, =1{1 past transaction} other{{count} past transactions}} and everything future. Overrides any rule.'**
  String correctionBlastRadius(int count);

  /// Tag marking the currently selected category in the correction sheet.
  ///
  /// In en, this message translates to:
  /// **'current'**
  String get correctionCurrentTag;

  /// Label for the statement closing day field on account detail.
  ///
  /// In en, this message translates to:
  /// **'Statement close day'**
  String get accountCloseDay;

  /// Note that the closing day comes from the issuer, for Citi.
  ///
  /// In en, this message translates to:
  /// **'stated by issuer'**
  String get accountCloseDayStated;

  /// Note that the closing day is an estimate.
  ///
  /// In en, this message translates to:
  /// **'estimated'**
  String get accountCloseDayEstimated;

  /// Section label for mailbox settings.
  ///
  /// In en, this message translates to:
  /// **'mailbox'**
  String get settingsMailboxSection;

  /// Label for the IMAP connection status row.
  ///
  /// In en, this message translates to:
  /// **'connection'**
  String get settingsConnection;

  /// Shown when the mailbox connection is healthy.
  ///
  /// In en, this message translates to:
  /// **'IMAP idle, connected'**
  String get settingsConnected;

  /// Note under the app password field.
  ///
  /// In en, this message translates to:
  /// **'Held in Android Keystore'**
  String get settingsKeystoreNote;

  /// Section label for the issuer sender list.
  ///
  /// In en, this message translates to:
  /// **'issuer senders'**
  String get settingsSendersSection;

  /// Secondary line for a healthy sender row: count parsed and time since last.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =1{1 parsed} other{{count} parsed}} {time}'**
  String settingsSenderParsed(int count, String time);

  /// Secondary line for a newly added sender with nothing received.
  ///
  /// In en, this message translates to:
  /// **'nothing yet, added {time}'**
  String settingsSenderWaiting(String time);

  /// Secondary line for a sender that has gone quiet.
  ///
  /// In en, this message translates to:
  /// **'{days, plural, =1{1 day silent} other{{days} days silent}}'**
  String settingsSenderSilent(int days);

  /// Secondary line for a sender whose mail is failing to parse.
  ///
  /// In en, this message translates to:
  /// **'{arrived} arrived, {parsed} parsed'**
  String settingsSenderFailing(int arrived, int parsed);

  /// Button and sheet title to add an issuer sender.
  ///
  /// In en, this message translates to:
  /// **'Add sender'**
  String get settingsAddSender;

  /// Label for the address field in the add sender sheet.
  ///
  /// In en, this message translates to:
  /// **'address'**
  String get settingsAddSenderAddress;

  /// Live count of archived messages matching the address being added.
  ///
  /// In en, this message translates to:
  /// **'{count, plural, =0{No messages from this sender in your archive} =1{1 message already in your archive from this sender} other{{count} messages already in your archive from this sender}}'**
  String settingsAddSenderMatches(int count);

  /// Toggle to re-parse held messages when adding a sender.
  ///
  /// In en, this message translates to:
  /// **'Re-parse the archive'**
  String get settingsReparseOnAdd;

  /// Explains the re-parse on add toggle.
  ///
  /// In en, this message translates to:
  /// **'Runs the new sender against held messages. Adds history immediately.'**
  String get settingsReparseOnAddNote;

  /// Action to remove an issuer sender.
  ///
  /// In en, this message translates to:
  /// **'Remove sender'**
  String get settingsDeleteSender;

  /// Confirmation note explaining that removing a sender keeps existing data.
  ///
  /// In en, this message translates to:
  /// **'Its archived messages and the transactions parsed from them stay. Only future mail from this sender stops being read.'**
  String get settingsDeleteSenderNote;

  /// Section label for the ledger health figures.
  ///
  /// In en, this message translates to:
  /// **'ledger health'**
  String get settingsHealthSection;

  /// Health figure: messages archived but not yet parsed.
  ///
  /// In en, this message translates to:
  /// **'Unparsed backlog'**
  String get settingsHealthBacklog;

  /// Health figure: open review queue items.
  ///
  /// In en, this message translates to:
  /// **'Open queue'**
  String get settingsHealthQueue;

  /// Health figure: transactions the catch all categorized this month.
  ///
  /// In en, this message translates to:
  /// **'Rows defaulted this month'**
  String get settingsHealthDefaulted;

  /// Health figure: accounts that have never reconciled.
  ///
  /// In en, this message translates to:
  /// **'Accounts never confirmed'**
  String get settingsHealthNeverConfirmed;

  /// Action that re-runs parsing over every held message.
  ///
  /// In en, this message translates to:
  /// **'Re-parse archive'**
  String get settingsReparseArchive;

  /// Section label for data backup and maintenance actions.
  ///
  /// In en, this message translates to:
  /// **'data'**
  String get settingsDataSection;

  /// Action that shares out a backup copy of the ledger database.
  ///
  /// In en, this message translates to:
  /// **'Export ledger'**
  String get settingsExport;

  /// Explains the export action and its sensitivity.
  ///
  /// In en, this message translates to:
  /// **'Save a copy of your ledger as a backup. It holds your financial data, so keep it private.'**
  String get settingsExportNote;

  /// Shown when exporting the ledger fails.
  ///
  /// In en, this message translates to:
  /// **'Could not export'**
  String get settingsExportFailed;

  /// Secondary line for a configured sender that has received nothing.
  ///
  /// In en, this message translates to:
  /// **'nothing received yet'**
  String get settingsSenderNothingYet;

  /// Shown for the mailbox connection when credentials are missing.
  ///
  /// In en, this message translates to:
  /// **'not configured'**
  String get settingsNotConfigured;

  /// Button that seeds the known issuer sender addresses when none are configured.
  ///
  /// In en, this message translates to:
  /// **'Add default issuers'**
  String get settingsAddDefaults;

  /// Health figure label for the most recent capture gap.
  ///
  /// In en, this message translates to:
  /// **'Last capture gap'**
  String get settingsHealthLastGap;

  /// Value shown for a health figure that has no entry, such as no capture gap.
  ///
  /// In en, this message translates to:
  /// **'none'**
  String get settingsHealthNone;

  /// Title of the dialog for editing a settings field.
  ///
  /// In en, this message translates to:
  /// **'Edit {field}'**
  String settingsEditField(String field);

  /// Home-screen widget: label above the net worth figure.
  ///
  /// In en, this message translates to:
  /// **'Net worth'**
  String get widgetNetWorth;

  /// Home-screen widget: label above this month's spending; month is the month's name.
  ///
  /// In en, this message translates to:
  /// **'Spent in {month}'**
  String widgetSpentIn(String month);

  /// Home-screen widget status line when a recent balance email has confirmed every account.
  ///
  /// In en, this message translates to:
  /// **'{total, plural, =1{Balance confirmed} other{All {total} balances confirmed}}'**
  String widgetBalancesAllConfirmed(int total);

  /// Home-screen widget status line when some accounts have no recently confirmed balance.
  ///
  /// In en, this message translates to:
  /// **'{confirmed} of {total} balances confirmed'**
  String widgetBalancesSomeConfirmed(int confirmed, int total);

  /// Snackbar action that reverses what was just done.
  ///
  /// In en, this message translates to:
  /// **'Undo'**
  String get actionUndo;

  /// Error under an amount field that does not hold a valid amount.
  ///
  /// In en, this message translates to:
  /// **'Enter an amount, like 1,234.56'**
  String get amountInvalid;

  /// Account status when a balance email recently confirmed the balance. time is a relative time such as '2 days ago'.
  ///
  /// In en, this message translates to:
  /// **'Confirmed {time}'**
  String accountStatusConfirmed(String time);

  /// Account status when the latest balance was entered by hand. time is a relative time such as '2 days ago'.
  ///
  /// In en, this message translates to:
  /// **'Set by you {time}'**
  String accountStatusSetByYou(String time);

  /// Account status when no balance has confirmed the account's figure yet.
  ///
  /// In en, this message translates to:
  /// **'Not confirmed yet'**
  String get accountStatusNotConfirmed;

  /// Account status when the balance emails for the account have stopped arriving.
  ///
  /// In en, this message translates to:
  /// **'No balance email in {days, plural, =1{1 day} other{{days} days}}'**
  String accountStatusNoEmail(int days);

  /// Account status when no balance has been recorded for the account.
  ///
  /// In en, this message translates to:
  /// **'No balance yet'**
  String get accountStatusNoBalance;

  /// Button and sheet title for entering an account's current balance by hand.
  ///
  /// In en, this message translates to:
  /// **'Update balance'**
  String get accountUpdateBalance;

  /// Section heading on the account screen.
  ///
  /// In en, this message translates to:
  /// **'Recent transactions'**
  String get accountRecentTransactions;

  /// Section heading on the account screen, listing every recorded balance.
  ///
  /// In en, this message translates to:
  /// **'Balance history'**
  String get accountBalanceHistory;

  /// Button on the account screen that opens the transactions list filtered to the account.
  ///
  /// In en, this message translates to:
  /// **'See all transactions'**
  String get accountSeeAllTransactions;

  /// Shown on the account screen when the account has no transactions.
  ///
  /// In en, this message translates to:
  /// **'No transactions yet'**
  String get accountNoTransactions;

  /// Shown on the account screen when no balance has been recorded.
  ///
  /// In en, this message translates to:
  /// **'No balance yet. Update the balance to start counting from it.'**
  String get accountNoBalanceHistory;

  /// Balance history row: the balance came from an issuer email.
  ///
  /// In en, this message translates to:
  /// **'From an email'**
  String get balanceSourceEmail;

  /// Balance history row: the balance was entered by hand.
  ///
  /// In en, this message translates to:
  /// **'Set by you'**
  String get balanceSourceManual;

  /// Balance history row: the account's first recorded balance.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get balanceOpening;

  /// Balance history row: the difference booked when this balance was applied. amount is a signed figure.
  ///
  /// In en, this message translates to:
  /// **'Adjusted {amount}'**
  String balanceAdjusted(String amount);

  /// Balance history row for a balance that arrived after a newer one and so did not change anything.
  ///
  /// In en, this message translates to:
  /// **'Older than the balance in use'**
  String get balanceNotApplied;

  /// Label of the balance field for a credit card.
  ///
  /// In en, this message translates to:
  /// **'Amount owed'**
  String get balanceFieldOwed;

  /// Label of the balance field for a bank account.
  ///
  /// In en, this message translates to:
  /// **'Current balance'**
  String get balanceFieldCurrent;

  /// Explains what saving a hand-entered balance does.
  ///
  /// In en, this message translates to:
  /// **'Enter what your bank shows right now. Rook counts from this figure and books any difference as an adjustment.'**
  String get balanceSheetNote;

  /// Live preview of the difference that saving this balance will book. amount is a signed figure.
  ///
  /// In en, this message translates to:
  /// **'Books an adjustment of {amount}'**
  String balanceAdjustmentPreview(String amount);

  /// Live preview when the entered balance equals the current one.
  ///
  /// In en, this message translates to:
  /// **'Matches the balance Rook has'**
  String get balanceNoAdjustment;

  /// Button that saves a hand-entered balance.
  ///
  /// In en, this message translates to:
  /// **'Save balance'**
  String get balanceSave;

  /// Snackbar after a hand-entered balance is saved.
  ///
  /// In en, this message translates to:
  /// **'Balance updated'**
  String get balanceSaved;

  /// Action, sheet title and button for adding a transaction by hand.
  ///
  /// In en, this message translates to:
  /// **'Add transaction'**
  String get txnAdd;

  /// Button that saves an edited transaction.
  ///
  /// In en, this message translates to:
  /// **'Save changes'**
  String get txnSaveChanges;

  /// Snackbar after a transaction is added by hand.
  ///
  /// In en, this message translates to:
  /// **'Transaction added'**
  String get txnAdded;

  /// Button on a transaction that opens its amount, date and name for editing.
  ///
  /// In en, this message translates to:
  /// **'Edit details'**
  String get txnEditDetails;

  /// Button on a transaction that removes it. It can be undone.
  ///
  /// In en, this message translates to:
  /// **'Remove'**
  String get txnRemove;

  /// Snackbar after a transaction is removed, with an undo action.
  ///
  /// In en, this message translates to:
  /// **'Transaction removed'**
  String get txnRemoved;

  /// Label of the amount field when adding or editing a transaction.
  ///
  /// In en, this message translates to:
  /// **'Amount'**
  String get txnFieldAmount;

  /// Label of the date field when adding or editing a transaction.
  ///
  /// In en, this message translates to:
  /// **'Date'**
  String get txnFieldDate;

  /// Label of the account field when adding a transaction.
  ///
  /// In en, this message translates to:
  /// **'Account'**
  String get txnFieldAccount;

  /// Choice for a transaction where money went out.
  ///
  /// In en, this message translates to:
  /// **'Spent'**
  String get txnSpent;

  /// Choice for a transaction where money came in.
  ///
  /// In en, this message translates to:
  /// **'Received'**
  String get txnReceived;

  /// Category choice that lets Rook's rules pick the category.
  ///
  /// In en, this message translates to:
  /// **'Automatic'**
  String get txnCategoryAutomatic;

  /// Error when the merchant field is left empty.
  ///
  /// In en, this message translates to:
  /// **'Add a merchant or description'**
  String get txnMerchantRequired;

  /// Note on the transaction form when the date falls before the account's latest recorded balance.
  ///
  /// In en, this message translates to:
  /// **'This is dated before the latest balance, so it will not change the balance.'**
  String get txnBeforeBalanceNote;

  /// Where a transaction came from.
  ///
  /// In en, this message translates to:
  /// **'From an email alert'**
  String get txnSourceEmail;

  /// Where a transaction came from.
  ///
  /// In en, this message translates to:
  /// **'From a notification'**
  String get txnSourcePush;

  /// Where a transaction came from: entered or corrected by hand.
  ///
  /// In en, this message translates to:
  /// **'Added by you'**
  String get txnSourceManual;

  /// Where a transaction came from.
  ///
  /// In en, this message translates to:
  /// **'Imported'**
  String get txnSourceImport;

  /// Title of the adjustment booked by an account's first balance.
  ///
  /// In en, this message translates to:
  /// **'Opening balance'**
  String get txnTitleOpening;

  /// Title of the adjustment booked when the balance is entered by hand.
  ///
  /// In en, this message translates to:
  /// **'Balance update'**
  String get txnTitleBalanceSet;

  /// Title of the adjustment booked when a bank's balance differs from the transactions.
  ///
  /// In en, this message translates to:
  /// **'Unexplained difference'**
  String get txnTitleUnexplained;

  /// Explains an adjustment row on its detail sheet.
  ///
  /// In en, this message translates to:
  /// **'Rook booked this so the ledger matches the balance your bank reported.'**
  String get txnAdjustmentNote;

  /// Explains the adjustment booked by a hand-entered balance.
  ///
  /// In en, this message translates to:
  /// **'Booked when you updated the balance, so the ledger matches it.'**
  String get txnManualAdjustmentNote;

  /// Explains a transfer on its detail sheet.
  ///
  /// In en, this message translates to:
  /// **'A transfer between your own accounts, so it is not counted as spending.'**
  String get txnTransferNote;

  /// Account screen menu item that folds this account into another one, for two accounts that are one card.
  ///
  /// In en, this message translates to:
  /// **'Merge into another account'**
  String get accountMerge;

  /// Title of the list of accounts to merge into.
  ///
  /// In en, this message translates to:
  /// **'Merge {name} into'**
  String accountMergePick(String name);

  /// Shown when the bank has no other account to merge into.
  ///
  /// In en, this message translates to:
  /// **'There is no other {bank} account to merge with.'**
  String accountMergeNone(String bank);

  /// Title of the dialog confirming a merge.
  ///
  /// In en, this message translates to:
  /// **'Merge into {target}?'**
  String accountMergeConfirmTitle(String target);

  /// Body of the dialog confirming a merge.
  ///
  /// In en, this message translates to:
  /// **'Use this when both are the same card. Every transaction and balance of {source} moves to {target}, and {source} is removed. This can\'t be undone.'**
  String accountMergeConfirmBody(String source, String target);

  /// Button that carries out a merge.
  ///
  /// In en, this message translates to:
  /// **'Merge accounts'**
  String get accountMergeAction;

  /// Snackbar after two accounts are merged.
  ///
  /// In en, this message translates to:
  /// **'Merged into {target}'**
  String accountMerged(String target);

  /// Button on an unexplained difference that records it as money moved between two of the person's accounts, such as paying a card from a bank account.
  ///
  /// In en, this message translates to:
  /// **'It was a payment or transfer'**
  String get txnExplainPayment;

  /// Title of the sheet that records an unexplained difference as a payment between accounts.
  ///
  /// In en, this message translates to:
  /// **'Record a payment'**
  String get paymentSheetTitle;

  /// Field for the account the money came from, when this account received it (a card that was paid).
  ///
  /// In en, this message translates to:
  /// **'Paid from'**
  String get paymentSheetFrom;

  /// Field for the account the money went to, when this account paid it (a bank account that paid a card).
  ///
  /// In en, this message translates to:
  /// **'Paid to'**
  String get paymentSheetTo;

  /// Explains what recording a payment does.
  ///
  /// In en, this message translates to:
  /// **'Turns this difference into a payment between your accounts. The other account gets the matching side, so its balance changes too.'**
  String get paymentSheetNote;

  /// Button that records the payment.
  ///
  /// In en, this message translates to:
  /// **'Record payment'**
  String get paymentSheetSave;

  /// Snackbar after a payment between accounts is recorded.
  ///
  /// In en, this message translates to:
  /// **'Payment recorded'**
  String get paymentRecorded;

  /// Queue card button on an unexplained difference that records it as a payment between the person's accounts.
  ///
  /// In en, this message translates to:
  /// **'It was a payment'**
  String get queueExplainPayment;

  /// Queue card button that opens the account the item is about.
  ///
  /// In en, this message translates to:
  /// **'Open account'**
  String get queueOpenAccount;

  /// Queue card text for a large unexplained difference.
  ///
  /// In en, this message translates to:
  /// **'A large difference was booked as unexplained. Check the balance and recent transactions.'**
  String get queueBodyUnattributed;

  /// Queue card text when the reconcile could not tell which of two transactions explains a difference.
  ///
  /// In en, this message translates to:
  /// **'Two transactions near the balance date could explain a difference.'**
  String get queueBodyBoundary;

  /// Queue card text when a transfer has several possible matching legs.
  ///
  /// In en, this message translates to:
  /// **'A payment matches more than one possible transfer.'**
  String get queueBodyTransfer;

  /// Queue card text when an account's balance feed went quiet.
  ///
  /// In en, this message translates to:
  /// **'Balance emails have stopped arriving.'**
  String get queueBodyFeedSilent;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
