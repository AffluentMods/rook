// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Rook';

  @override
  String get navOverview => 'Overview';

  @override
  String get navAccounts => 'Accounts';

  @override
  String get navTransactions => 'Transactions';

  @override
  String get navQueue => 'Queue';

  @override
  String get navSettings => 'Settings';

  @override
  String get actionRetry => 'Retry';

  @override
  String get actionRefresh => 'Refresh';

  @override
  String get actionSave => 'Save';

  @override
  String get actionCancel => 'Cancel';

  @override
  String get actionClose => 'Close';

  @override
  String get actionEdit => 'Edit';

  @override
  String get loading => 'Loading';

  @override
  String get errorGeneric => 'Something went wrong';

  @override
  String get errorLoadBody => 'Could not load your data. Pull down to refresh.';

  @override
  String get errorNoServer => 'No server configured';

  @override
  String get errorNoServerBody =>
      'Add your server address and access token in Settings to start syncing.';

  @override
  String get errorUnauthorized => 'Access was refused';

  @override
  String get errorUnauthorizedBody =>
      'The access token was rejected. Check the token in Settings.';

  @override
  String get errorNetwork => 'Cannot reach the server';

  @override
  String get errorNetworkBody =>
      'The ledger service did not respond. It may be offline, or the device may be off the private network.';

  @override
  String get errorCertPin => 'Server identity did not match';

  @override
  String get errorCertPinBody =>
      'The server certificate did not match the pinned identity. This can happen after a certificate rotation, or it can indicate an interception attempt.';

  @override
  String get overviewNetWorth => 'Net worth';

  @override
  String get overviewSpendThisMonth => 'Spending this month';

  @override
  String get overviewSpendEmpty => 'No spending recorded yet this month';

  @override
  String overviewOpenItems(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count items need attention',
      one: '1 item needs attention',
      zero: 'No items need attention',
    );
    return '$_temp0';
  }

  @override
  String get overviewViewQueue => 'Review';

  @override
  String driftBannerBody(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count balances are out of date',
      one: '1 balance is out of date',
    );
    return '$_temp0';
  }

  @override
  String get accountsTitle => 'Accounts';

  @override
  String get accountsEmpty => 'No accounts configured';

  @override
  String get accountTypeDepository => 'Bank accounts';

  @override
  String get accountTypeCredit => 'Credit cards';

  @override
  String accountStaleWarning(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return 'Not confirmed in $_temp0';
  }

  @override
  String get accountUnconfiguredNote =>
      'No feed is configured for this account. The balance shown may be from a file import, or absent.';

  @override
  String get accountsNet => 'Net';

  @override
  String get accountRename => 'Rename account';

  @override
  String get transactionsTitle => 'Transactions';

  @override
  String get transactionsEmpty => 'No transactions to show';

  @override
  String get txnStatusProvisional => 'Provisional';

  @override
  String get txnStatusConfirmed => 'Confirmed';

  @override
  String get txnStatusVoided => 'Voided';

  @override
  String get txnTransfer => 'Transfer';

  @override
  String get txnPending => 'Pending';

  @override
  String get txnUncategorized => 'Uncategorized';

  @override
  String get txnEditTitle => 'Edit transaction';

  @override
  String get txnFieldCategory => 'Category';

  @override
  String get txnFieldMerchant => 'Merchant';

  @override
  String get txnFieldNotes => 'Notes';

  @override
  String get txnMarkTransfer => 'Mark as transfer';

  @override
  String get txnSaved => 'Transaction updated';

  @override
  String get txnFilterAllAccounts => 'All accounts';

  @override
  String get txnIncludeTransfers => 'Show transfers';

  @override
  String get txnDayToday => 'today';

  @override
  String get queueTitle => 'Queue';

  @override
  String queueOpenCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count open',
      one: '1 open',
    );
    return '$_temp0';
  }

  @override
  String get queueEmpty => 'Nothing needs attention';

  @override
  String get queueResolve => 'Resolve';

  @override
  String get queueViewEmail => 'View email';

  @override
  String get queueEmailReason => 'Reason';

  @override
  String get queueEmailEmpty => 'No stored text for this message.';

  @override
  String get queueCopy => 'Copy';

  @override
  String get queueCopied => 'Copied to clipboard';

  @override
  String get queueResolved => 'Item resolved';

  @override
  String get queueKindParseFailure => 'Parse failure';

  @override
  String get queueKindUnmatchedTransfer => 'Unmatched transfer';

  @override
  String get queueKindBoundaryAmbiguous => 'Boundary ambiguity';

  @override
  String get queueKindFeedSilent => 'Silent feed';

  @override
  String get queueKindUnattributed => 'Unexplained drift';

  @override
  String get settingsTitle => 'Settings';

  @override
  String get settingsConnectionSection => 'Connection';

  @override
  String get settingsServerUrl => 'Server address';

  @override
  String get settingsServerUrlHint => 'https://ledger.your-tailnet.ts.net:8420';

  @override
  String get settingsToken => 'Access token';

  @override
  String get settingsTokenHint => 'Paste the bearer token';

  @override
  String get settingsTestConnection => 'Test connection';

  @override
  String get settingsConnectionOk => 'Connected';

  @override
  String get settingsConnectionFailed => 'Connection failed';

  @override
  String get settingsSaved => 'Settings saved';

  @override
  String get settingsGmailSection => 'Email sync';

  @override
  String get settingsGmailExplainer =>
      'Rook reads issuer alert emails from this Gmail over IMAP using an app password (needs 2-step verification on the account). Nothing leaves your phone.';

  @override
  String get settingsGmailAddress => 'Gmail address';

  @override
  String get settingsGmailAddressHint => 'youralerts@gmail.com';

  @override
  String get settingsGmailAppPassword => 'App password';

  @override
  String get settingsGmailAppPasswordHint => '16-character app password';

  @override
  String get settingsSyncNow => 'Sync now';

  @override
  String get settingsSyncing => 'Syncing';

  @override
  String get settingsSyncOk => 'Sync complete';

  @override
  String get settingsSyncFailed => 'Sync failed';

  @override
  String settingsLastSynced(String time) {
    return 'Last synced $time';
  }

  @override
  String get settingsNeverSynced => 'Not synced yet';

  @override
  String get settingsSendersLabel => 'Issuer sender addresses';

  @override
  String get settingsSendersHint => 'One email address per line';

  @override
  String get settingsOnDeviceNote =>
      'Everything runs on this phone. Nothing is uploaded.';

  @override
  String get settingsCaptureSection => 'Notification capture';

  @override
  String get settingsCaptureStatus => 'Capture permission';

  @override
  String get settingsCaptureGranted => 'Granted';

  @override
  String get settingsCaptureDenied => 'Not granted';

  @override
  String get settingsGrantCapture => 'Open capture settings';

  @override
  String get settingsCaptureExplainer =>
      'The push capture layer runs on the device even when this app is closed. It reads issuer notifications only and adds them to your local ledger. It never depends on this app being open.';

  @override
  String get settingsDiscoveryMode => 'Discovery mode';

  @override
  String get settingsDiscoveryModeExplainer =>
      'Logs the package name of every notification for a short period so the issuer apps can be identified. Leave this off during normal use.';

  @override
  String get settingsAboutSection => 'About';

  @override
  String settingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String get settingsReadOnlyNote =>
      'This app is read only. All ledger logic runs on the server.';

  @override
  String get timeJustNow => 'just now';

  @override
  String timeMinutesAgo(int minutes) {
    String _temp0 = intl.Intl.pluralLogic(
      minutes,
      locale: localeName,
      other: '$minutes minutes ago',
      one: '1 minute ago',
    );
    return '$_temp0';
  }

  @override
  String timeHoursAgo(int hours) {
    String _temp0 = intl.Intl.pluralLogic(
      hours,
      locale: localeName,
      other: '$hours hours ago',
      one: '1 hour ago',
    );
    return '$_temp0';
  }

  @override
  String timeDaysAgo(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days ago',
      one: '1 day ago',
    );
    return '$_temp0';
  }

  @override
  String get categoryUnattributed => 'Unattributed';

  @override
  String get categoryGroceries => 'Groceries';

  @override
  String get categoryDining => 'Dining';

  @override
  String get categoryTransport => 'Transport';

  @override
  String get categoryShopping => 'Shopping';

  @override
  String get categoryUtilities => 'Utilities';

  @override
  String get categoryIncome => 'Income';

  @override
  String get categoryTransfers => 'Transfers';

  @override
  String get categoryOther => 'Other';

  @override
  String get categoryHousehold => 'Household';

  @override
  String get categoryEntertainment => 'Entertainment';

  @override
  String get categoryFrom => 'assigned by default';

  @override
  String get reconcileBadgeDone => 'reconciled';

  @override
  String get reconcileBadgeOpening => 'opening reconcile';

  @override
  String reconcileWindow(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return '$_temp0';
  }

  @override
  String get reconcileFirstBalance => 'first balance ever received';

  @override
  String get reconcileOpeningNote =>
      'The ledger only holds activity since Rook started running. This adjustment is the difference between that and your real balance. It is expected once per account.';

  @override
  String get reconcileLineOpeningBalance => 'Opening balance';

  @override
  String get reconcileLineActivity => 'Ledger activity';

  @override
  String get reconcileLineExpected => 'Expected';

  @override
  String get reconcileLineObserved => 'Observed';

  @override
  String get reconcileLineDrift => 'Drift';

  @override
  String get reconcileLedgerSays => 'Ledger says';

  @override
  String get reconcileBankSays => 'Bank says';

  @override
  String get reconcileOpeningAdjustment => 'Opening adjustment';

  @override
  String get reconcileWhatChanged => 'what changed';

  @override
  String reconcileTxnsConfirmed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count transactions confirmed',
      one: '1 transaction confirmed',
    );
    return '$_temp0';
  }

  @override
  String get reconcileNowVerified => 'now counted as verified';

  @override
  String get reconcileUnattributedBooked => 'Unattributed booked';

  @override
  String get reconcileNoAction => 'below the threshold, no action';

  @override
  String get reconcileOpeningBooked => 'Opening adjustment booked';

  @override
  String get reconcileOpeningExcluded => 'excluded from drift baseline';

  @override
  String get reconcileBaseline => 'drift baseline';

  @override
  String get reconcileNextCheck =>
      'Next balance is the first real check. Drift should be small from there.';

  @override
  String get reconcileDone => 'Done';

  @override
  String get reconcileSetOpening => 'Set opening balance';

  @override
  String get reconcileReviewInQueue => 'Review in queue';

  @override
  String correctionRemember(String merchant) {
    return 'Remember for all $merchant';
  }

  @override
  String correctionBlastRadius(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count past transactions',
      one: '1 past transaction',
    );
    return 'Applies to $_temp0 and everything future. Overrides any rule.';
  }

  @override
  String get correctionCurrentTag => 'current';

  @override
  String get accountCloseDay => 'Statement close day';

  @override
  String get accountCloseDayStated => 'stated by issuer';

  @override
  String get accountCloseDayEstimated => 'estimated';

  @override
  String get settingsMailboxSection => 'mailbox';

  @override
  String get settingsConnection => 'connection';

  @override
  String get settingsConnected => 'IMAP idle, connected';

  @override
  String get settingsKeystoreNote => 'Held in Android Keystore';

  @override
  String get settingsSendersSection => 'issuer senders';

  @override
  String settingsSenderParsed(int count, String time) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count parsed',
      one: '1 parsed',
    );
    return '$_temp0 $time';
  }

  @override
  String settingsSenderWaiting(String time) {
    return 'nothing yet, added $time';
  }

  @override
  String settingsSenderSilent(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days silent',
      one: '1 day silent',
    );
    return '$_temp0';
  }

  @override
  String settingsSenderFailing(int arrived, int parsed) {
    return '$arrived arrived, $parsed parsed';
  }

  @override
  String get settingsAddSender => 'Add sender';

  @override
  String get settingsAddSenderAddress => 'address';

  @override
  String settingsAddSenderMatches(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count messages already in your archive from this sender',
      one: '1 message already in your archive from this sender',
      zero: 'No messages from this sender in your archive',
    );
    return '$_temp0';
  }

  @override
  String get settingsReparseOnAdd => 'Re-parse the archive';

  @override
  String get settingsReparseOnAddNote =>
      'Runs the new sender against held messages. Adds history immediately.';

  @override
  String get settingsDeleteSender => 'Remove sender';

  @override
  String get settingsDeleteSenderNote =>
      'Its archived messages and the transactions parsed from them stay. Only future mail from this sender stops being read.';

  @override
  String get settingsHealthSection => 'ledger health';

  @override
  String get settingsHealthBacklog => 'Unparsed backlog';

  @override
  String get settingsHealthQueue => 'Open queue';

  @override
  String get settingsHealthDefaulted => 'Rows defaulted this month';

  @override
  String get settingsHealthNeverConfirmed => 'Accounts never confirmed';

  @override
  String get settingsReparseArchive => 'Re-parse archive';

  @override
  String get settingsDataSection => 'data';

  @override
  String get settingsExport => 'Export ledger';

  @override
  String get settingsExportNote =>
      'Save a copy of your ledger as a backup. It holds your financial data, so keep it private.';

  @override
  String get settingsExportFailed => 'Could not export';

  @override
  String get settingsSenderNothingYet => 'nothing received yet';

  @override
  String get settingsNotConfigured => 'not configured';

  @override
  String get settingsAddDefaults => 'Add default issuers';

  @override
  String get settingsHealthLastGap => 'Last capture gap';

  @override
  String get settingsHealthNone => 'none';

  @override
  String settingsEditField(String field) {
    return 'Edit $field';
  }

  @override
  String get widgetNetWorth => 'Net worth';

  @override
  String widgetSpentIn(String month) {
    return 'Spent in $month';
  }

  @override
  String widgetBalancesAllConfirmed(int total) {
    String _temp0 = intl.Intl.pluralLogic(
      total,
      locale: localeName,
      other: 'All $total balances confirmed',
      one: 'Balance confirmed',
    );
    return '$_temp0';
  }

  @override
  String widgetBalancesSomeConfirmed(int confirmed, int total) {
    return '$confirmed of $total balances confirmed';
  }

  @override
  String get actionUndo => 'Undo';

  @override
  String get amountInvalid => 'Enter an amount, like 1,234.56';

  @override
  String accountStatusConfirmed(String time) {
    return 'Confirmed $time';
  }

  @override
  String accountStatusSetByYou(String time) {
    return 'Set by you $time';
  }

  @override
  String get accountStatusNotConfirmed => 'Not confirmed yet';

  @override
  String accountStatusNoEmail(int days) {
    String _temp0 = intl.Intl.pluralLogic(
      days,
      locale: localeName,
      other: '$days days',
      one: '1 day',
    );
    return 'No balance email in $_temp0';
  }

  @override
  String get accountStatusNoBalance => 'No balance yet';

  @override
  String get accountUpdateBalance => 'Update balance';

  @override
  String get accountRecentTransactions => 'Recent transactions';

  @override
  String get accountBalanceHistory => 'Balance history';

  @override
  String get accountSeeAllTransactions => 'See all transactions';

  @override
  String get accountNoTransactions => 'No transactions yet';

  @override
  String get accountNoBalanceHistory =>
      'No balance yet. Update the balance to start counting from it.';

  @override
  String get balanceSourceEmail => 'From an email';

  @override
  String get balanceSourceManual => 'Set by you';

  @override
  String get balanceOpening => 'Opening balance';

  @override
  String balanceAdjusted(String amount) {
    return 'Adjusted $amount';
  }

  @override
  String get balanceNotApplied => 'Older than the balance in use';

  @override
  String get balanceFieldOwed => 'Amount owed';

  @override
  String get balanceFieldCurrent => 'Current balance';

  @override
  String get balanceSheetNote =>
      'Enter what your bank shows right now. Rook counts from this figure and books any difference as an adjustment.';

  @override
  String balanceAdjustmentPreview(String amount) {
    return 'Books an adjustment of $amount';
  }

  @override
  String get balanceNoAdjustment => 'Matches the balance Rook has';

  @override
  String get balanceSave => 'Save balance';

  @override
  String get balanceSaved => 'Balance updated';

  @override
  String get txnAdd => 'Add transaction';

  @override
  String get txnSaveChanges => 'Save changes';

  @override
  String get txnAdded => 'Transaction added';

  @override
  String get txnEditDetails => 'Edit details';

  @override
  String get txnRemove => 'Remove';

  @override
  String get txnRemoved => 'Transaction removed';

  @override
  String get txnFieldAmount => 'Amount';

  @override
  String get txnFieldDate => 'Date';

  @override
  String get txnFieldAccount => 'Account';

  @override
  String get txnSpent => 'Spent';

  @override
  String get txnReceived => 'Received';

  @override
  String get txnCategoryAutomatic => 'Automatic';

  @override
  String get txnMerchantRequired => 'Add a merchant or description';

  @override
  String get txnBeforeBalanceNote =>
      'This is dated before the latest balance, so it will not change the balance.';

  @override
  String get txnSourceEmail => 'From an email alert';

  @override
  String get txnSourcePush => 'From a notification';

  @override
  String get txnSourceManual => 'Added by you';

  @override
  String get txnSourceImport => 'Imported';

  @override
  String get txnTitleOpening => 'Opening balance';

  @override
  String get txnTitleBalanceSet => 'Balance update';

  @override
  String get txnTitleUnexplained => 'Unexplained difference';

  @override
  String get txnAdjustmentNote =>
      'Rook booked this so the ledger matches the balance your bank reported.';

  @override
  String get txnManualAdjustmentNote =>
      'Booked when you updated the balance, so the ledger matches it.';

  @override
  String get txnTransferNote =>
      'A transfer between your own accounts, so it is not counted as spending.';

  @override
  String get accountMerge => 'Merge into another account';

  @override
  String accountMergePick(String name) {
    return 'Merge $name into';
  }

  @override
  String accountMergeNone(String bank) {
    return 'There is no other $bank account to merge with.';
  }

  @override
  String accountMergeConfirmTitle(String target) {
    return 'Merge into $target?';
  }

  @override
  String accountMergeConfirmBody(String source, String target) {
    return 'Use this when both are the same card. Every transaction and balance of $source moves to $target, and $source is removed. This can\'t be undone.';
  }

  @override
  String get accountMergeAction => 'Merge accounts';

  @override
  String accountMerged(String target) {
    return 'Merged into $target';
  }

  @override
  String get txnExplainPayment => 'It was a payment or transfer';

  @override
  String get paymentSheetTitle => 'Record a payment';

  @override
  String get paymentSheetFrom => 'Paid from';

  @override
  String get paymentSheetTo => 'Paid to';

  @override
  String get paymentSheetNote =>
      'Turns this difference into a payment between your accounts. The other account gets the matching side, so its balance changes too.';

  @override
  String get paymentSheetSave => 'Record payment';

  @override
  String get paymentRecorded => 'Payment recorded';

  @override
  String get queueExplainPayment => 'It was a payment';

  @override
  String get queueOpenAccount => 'Open account';

  @override
  String get queueBodyUnattributed =>
      'A large difference was booked as unexplained. Check the balance and recent transactions.';

  @override
  String get queueBodyBoundary =>
      'Two transactions near the balance date could explain a difference.';

  @override
  String get queueBodyTransfer =>
      'A payment matches more than one possible transfer.';

  @override
  String get queueBodyFeedSilent => 'Balance emails have stopped arriving.';
}
