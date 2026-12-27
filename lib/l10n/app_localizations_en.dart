// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Lal Khata';

  @override
  String get coverSubtitleEn => 'LAL KHATA';

  @override
  String get coverTagline => 'Your accounts, in your book';

  @override
  String get coverLabelName => 'Name';

  @override
  String get coverLabelVolume => 'Volume';

  @override
  String get coverLabelPage => 'Page';

  @override
  String get coverDefaultName => 'Rafi';

  @override
  String get coverOldBooks => 'Past Volumes';

  @override
  String get coverOpenTodayButton => 'Open Today\'s Page';

  @override
  String get coverAccountSheetTitle => 'Khata Settings';

  @override
  String get coverLanguageLabel => 'Language';

  @override
  String get coverLangBangla => 'বাংলা';

  @override
  String get coverLangEnglish => 'English';

  @override
  String get coverSignOutButton => 'Sign Out';

  @override
  String get coverLoadDemoTitle => 'Load demo data?';

  @override
  String get coverLoadDemoBody =>
      'Sample 21 Dec 2026 entries, Baki accounts, and rebuilt month summaries will be written to your ledger.';

  @override
  String get coverLoadDemoConfirm => 'Load Demo Data';

  @override
  String get coverLoadDemoSuccess => 'Demo data loaded';

  @override
  String get welcomeTitle => 'Welcome';

  @override
  String get welcomeSubtitle => 'Set up your new Lal Khata';

  @override
  String get welcomeNameLabel => 'Your Name';

  @override
  String get welcomeNameHint => 'e.g. Rafi';

  @override
  String get welcomeOpeningSection => 'Opening Balances (Optional)';

  @override
  String get welcomeOpeningCash => 'Cash in Hand';

  @override
  String get welcomeOpeningBkash => 'bKash';

  @override
  String get welcomeOpeningCard => 'Card';

  @override
  String get welcomeStartButton => 'Start My Khata';

  @override
  String get navToday => 'Today';

  @override
  String get navBaki => 'Baki';

  @override
  String get navMilan => 'Reconcile';

  @override
  String get navKhata => 'Khata';

  @override
  String get todaysPageTitle => 'Today\'s Page';

  @override
  String get otherDayPageTitle => 'Ledger Page';

  @override
  String pageBadge(String day) {
    return 'Page $day';
  }

  @override
  String get colNo => 'No.';

  @override
  String get colDescription => 'Description';

  @override
  String get colJoma => 'In';

  @override
  String get colKhoroch => 'Out';

  @override
  String get carryForwardLabel => 'Brought forward';

  @override
  String get todaysTotalLabel => 'Today\'s total';

  @override
  String get daysTotalLabel => 'Day\'s total';

  @override
  String get nextPageCarryLabel => 'Carried forward';

  @override
  String get writeFabLabel => 'Write';

  @override
  String get entryDeleted => 'Entry deleted';

  @override
  String get undo => 'Undo';

  @override
  String get deleteAction => 'Delete';

  @override
  String get pageEmptyTitle => 'No entries on this page yet';

  @override
  String get pageEmptySubtitle =>
      'Tap \"Write\" below to record your first entry';

  @override
  String get pageTomorrowLimit => 'Pages beyond tomorrow are not open yet';

  @override
  String get retryButton => 'Try Again';

  @override
  String get newEntryTitle => 'New Entry';

  @override
  String get editEntryTitle => 'Edit Entry';

  @override
  String writeSubtitleToday(String day) {
    return 'Page $day · Today';
  }

  @override
  String writeSubtitleDate(String day, String dateLabel) {
    return 'Page $day · $dateLabel';
  }

  @override
  String get typeJoma => 'In';

  @override
  String get typeKhoroch => 'Out';

  @override
  String get descriptionLabel => 'Description';

  @override
  String get descriptionHint => 'e.g. Lunch';

  @override
  String get amountLabel => 'Amount';

  @override
  String get catFood => 'Food';

  @override
  String get catTransport => 'Transport';

  @override
  String get catBill => 'Bill';

  @override
  String get catEducation => 'Education';

  @override
  String get catBazar => 'Bazar';

  @override
  String get catMedicine => 'Medicine';

  @override
  String get catOther => 'Other';

  @override
  String get sourceCash => 'Cash';

  @override
  String get sourceBkash => 'bKash';

  @override
  String get sourceCard => 'Card';

  @override
  String writeFooterNote(String day, String dateText) {
    return 'Will be written on page $day · $dateText';
  }

  @override
  String get writeSubmitButton => 'Write in Ledger';

  @override
  String get writeSaveChangesButton => 'Save';

  @override
  String get writeDeleteConfirmTitle => 'Delete this entry?';

  @override
  String get writeDeleteConfirmBody =>
      'This entry will be removed and totals will recalculate.';

  @override
  String get writeDeleteConfirmAction => 'Delete';

  @override
  String get writeChangeDateTooltip => 'Change date';

  @override
  String get errorEnterDescription => 'Please enter a description';

  @override
  String get errorEnterAmount => 'Please enter an amount';

  @override
  String get bakiTitle => 'Baki Ledger';

  @override
  String get bakiSubtitle => 'Receivable & payable in one place';

  @override
  String get bakiTotalPabo => 'Total Receivable';

  @override
  String get bakiTotalDebo => 'Total Payable';

  @override
  String bakiNetMoreReceive(String amount) {
    return 'Net: $amount Tk more to receive';
  }

  @override
  String bakiNetMorePay(String amount) {
    return 'Net: $amount Tk more to pay';
  }

  @override
  String get bakiNetBalanced => 'Net: All settled';

  @override
  String get bakiFilterAll => 'All';

  @override
  String get bakiFilterPabo => 'Receive';

  @override
  String get bakiFilterDebo => 'Pay';

  @override
  String get bakiTagPabo => 'Receive';

  @override
  String get bakiTagDebo => 'Pay';

  @override
  String bakiDaysAgo(String days) {
    return 'For $days days';
  }

  @override
  String get bakiOngoing => 'Ongoing';

  @override
  String get bakiSendReminder => 'Send Reminder';

  @override
  String get bakiNoPhoneTooltip => 'Add a phone number to send a reminder';

  @override
  String get bakiMoneyReceived => 'Got Paid';

  @override
  String get bakiMoneyPaid => 'Settled';

  @override
  String get bakiAddMore => 'Add More';

  @override
  String bakiAddMoreTitle(String name) {
    return '$name · Add More';
  }

  @override
  String bakiReminderSmsBody(String name, String amount) {
    return 'Assalamu Alaikum $name, per Lal Khata you have a due balance of ৳ $amount. Kindly settle at your convenience.';
  }

  @override
  String get bakiSmsError => 'Could not open SMS app';

  @override
  String get bakiEmptyState => 'No baki records yet';

  @override
  String get bakiAddTitle => 'Add New Baki';

  @override
  String get bakiEditPersonTitle => 'Edit Person';

  @override
  String get bakiPersonNameLabel => 'Person or shop name';

  @override
  String get bakiPersonNameHint => 'e.g. Tanvir Bhai';

  @override
  String get bakiPhoneLabel => 'Phone number (optional)';

  @override
  String get bakiPhoneHint => '01XXXXXXXXX';

  @override
  String get bakiNoteLabel => 'Description';

  @override
  String get bakiNoteHint => 'e.g. Mess groceries';

  @override
  String get bakiDirectionLabel => 'Type';

  @override
  String get bakiSaveButton => 'Save';

  @override
  String get bakiCancelButton => 'Cancel';

  @override
  String get bakiSettleTitle => 'Settle Baki';

  @override
  String bakiSettlePromptPabo(String name) {
    return 'How much did you receive from $name?';
  }

  @override
  String bakiSettlePromptDebo(String name) {
    return 'How much did you pay back to $name?';
  }

  @override
  String get bakiSettleFullButton => 'Settle Full Balance';

  @override
  String get bakiOverpayError => 'Amount cannot exceed due balance';

  @override
  String get bakiSettleConfirm => 'Confirm';

  @override
  String get bakiSettleAlsoRecordLedger => 'Also record on today\'s page';

  @override
  String bakiSettleEntryDescPabo(String name) {
    return 'Baki received · $name';
  }

  @override
  String bakiSettleEntryDescDebo(String name) {
    return 'Baki settled · $name';
  }

  @override
  String get bakiSettleDefaultNotePabo => 'Payment received';

  @override
  String get bakiSettleDefaultNoteDebo => 'Settled payment';

  @override
  String get bakiMenuEdit => 'Edit';

  @override
  String get bakiMenuArchive => 'Archive';

  @override
  String get bakiMenuDelete => 'Delete';

  @override
  String bakiDeleteConfirmTitle(String name) {
    return 'Delete $name?';
  }

  @override
  String get bakiDeleteConfirmBody =>
      'All Baki records for this person will be permanently deleted.';

  @override
  String bakiArchivedMessage(String name) {
    return '$name has been archived';
  }

  @override
  String get milanTitle => 'Hisab Milan';

  @override
  String milanSubtitle(String monthYear) {
    return '$monthYear · Cash in hand';
  }

  @override
  String get milanBookCashLabel => 'In Ledger';

  @override
  String get milanCountedCashLabel => 'You Counted';

  @override
  String get milanColNote => 'Note';

  @override
  String get milanColCount => 'Qty';

  @override
  String get milanColTotal => 'Total';

  @override
  String get milanTotalCounted => 'Total Counted';

  @override
  String milanNotesCount(String count) {
    return '$count notes';
  }

  @override
  String milanShortfallTitle(String amount) {
    return '৳ $amount short';
  }

  @override
  String get milanShortfallSubtitle => 'Forgot to write an expense?';

  @override
  String get milanShortfallButton => 'Record as Unknown Expense';

  @override
  String get milanUnknownExpenseDesc => 'Unknown expense';

  @override
  String milanSurplusTitle(String amount) {
    return '৳ $amount extra';
  }

  @override
  String get milanSurplusSubtitle => 'Forgot to write an income?';

  @override
  String get milanSurplusButton => 'Record as Unknown Income';

  @override
  String get milanUnknownIncomeDesc => 'Unknown income';

  @override
  String get milanMatchedTitle => 'Accounts Match';

  @override
  String get milanMatchedSubtitle => 'Ledger and cash in hand match perfectly';

  @override
  String get milanSealButton => 'Stamp Seal';

  @override
  String get milanSealedButton => 'Sealed';

  @override
  String get milanSealPlaceholder => 'Seal on\nmatch';

  @override
  String get milanSealMatched => 'Matched';

  @override
  String get milanSealDoneMessage =>
      'Today\'s cash reconciliation has been sealed';

  @override
  String get authSignInTitle => 'Sign In to Ledger';

  @override
  String get authSignUpTitle => 'Open New Ledger';

  @override
  String get authNameLabel => 'Your Name';

  @override
  String get authEmailLabel => 'Email';

  @override
  String get authPasswordLabel => 'Password';

  @override
  String get authForgotPassword => 'Forgot password?';

  @override
  String get authResetTitle => 'Reset Password';

  @override
  String get authResetSubtitle =>
      'Enter your email to receive a password reset link.';

  @override
  String get authResetSendButton => 'Send Link';

  @override
  String get authResetSentMessage => 'Password reset link sent to your email';

  @override
  String get authSignInButton => 'Sign In';

  @override
  String get authSignUpButton => 'Open New Ledger';

  @override
  String get authGoogleButton => 'Continue with Google';

  @override
  String get authSwitchToSignUp => 'New user? Open a new ledger';

  @override
  String get authSwitchToSignIn => 'Already have an account? Sign in';

  @override
  String get authDemoButton => 'Open Demo Ledger';

  @override
  String get authDemoNotice =>
      'Firebase is not configured yet — preview demo data in debug mode.';

  @override
  String get authSignOut => 'Sign Out';

  @override
  String get authErrorInvalidEmail => 'Enter a valid email address';

  @override
  String get authErrorShortPassword => 'Password must be at least 6 characters';

  @override
  String get authErrorEnterName => 'Enter your name';

  @override
  String get authErrorUserDisabled => 'This account has been disabled';

  @override
  String get authErrorUserNotFound => 'No account found with this email';

  @override
  String get authErrorWrongPassword => 'Incorrect email or password';

  @override
  String get authErrorEmailInUse => 'An account already exists with this email';

  @override
  String get authErrorWeakPassword =>
      'Password is too weak — use at least 6 characters';

  @override
  String get authErrorTooManyRequests =>
      'Too many attempts — please try again later';

  @override
  String get authErrorNetwork =>
      'No internet connection — please try again later';

  @override
  String get authErrorOperationNotAllowed =>
      'This sign-in method is not enabled';

  @override
  String get authErrorDifferentCredential =>
      'This email is linked to another sign-in method';

  @override
  String get authErrorPopupBlocked =>
      'Your browser blocked the sign-in popup. Allow popups or sign in with email instead.';

  @override
  String get authErrorGeneric => 'Sign in failed. Please try again.';

  @override
  String get loadingLabel => 'Loading...';

  @override
  String get genericError => 'Something went wrong';

  @override
  String get backTooltip => 'Back';

  @override
  String get closeTooltip => 'Close';

  @override
  String get addBakiTooltip => 'Add new baki';

  @override
  String get decreaseNoteTooltip => 'Decrease note count';

  @override
  String get increaseNoteTooltip => 'Increase note count';

  @override
  String get backspaceTooltip => 'Backspace';

  @override
  String semanticsEntryRow(String description, String type, String amount) {
    return '$description, $type, $amount taka';
  }

  @override
  String semanticsCoverNameTap(String name) {
    return 'Owner name $name, tap to open language and sign-out settings';
  }

  @override
  String get writeSaveError => 'Could not save changes. Please try again.';

  @override
  String get monthSummaryTitle => 'Volume Summary';

  @override
  String get monthSummaryOpeningCarry => 'Opening Balance';

  @override
  String get monthSummaryTotalJoma => 'Total In';

  @override
  String get monthSummaryTotalKhoroch => 'Total Out';

  @override
  String get monthSummaryClosingCarry => 'Closing Balance';

  @override
  String get monthSummaryCategoriesHeading => 'Expense Categories';

  @override
  String get monthSummaryColCategory => 'Category';

  @override
  String get monthSummaryColCount => 'Count';

  @override
  String get monthSummaryColTotal => 'Total';

  @override
  String get monthSummaryColShare => 'Share';

  @override
  String get monthSummaryTotalRow => 'Total';

  @override
  String get monthSummarySourcesHeading => 'By Source';

  @override
  String get monthSummaryColSource => 'Source';

  @override
  String get monthSummaryOpenFirstPage => 'Open First Page';

  @override
  String get monthSummaryEmpty => 'No entries in this volume yet';

  @override
  String get monthSummaryPrevTooltip => 'Previous volume';

  @override
  String get monthSummaryNextTooltip => 'Next volume';

  @override
  String get dateJumpTitle => 'Go to Date';

  @override
  String get dateJumpSearchHint => 'Search entries';

  @override
  String get dateJumpToday => 'Today';

  @override
  String get dateJumpNoResults => 'Nothing found';

  @override
  String get dateJumpPrevMonthTooltip => 'Previous month';

  @override
  String get dateJumpNextMonthTooltip => 'Next month';

  @override
  String get settingsSectionSecurity => 'Security';

  @override
  String get settingsSectionOpening => 'Opening Balance';

  @override
  String get settingsSectionAccount => 'Account';

  @override
  String get appLockTitle => 'App Lock';

  @override
  String get appLockHelperEnabled =>
      'Phone screen lock will be required to open the ledger';

  @override
  String get appLockHelperUnavailable => 'Turn on phone screen lock first';

  @override
  String get appLockLockedText => 'Ledger is locked';

  @override
  String get appLockUnlockButton => 'Unlock';

  @override
  String get appLockAuthReason => 'Verify your identity to open the ledger';

  @override
  String get appLockAuthFailed => 'Could not unlock. Please try again.';

  @override
  String get openingEditTitle => 'Opening Balance';

  @override
  String get openingEditSubtitle =>
      'Edit starting Cash, bKash, and Card amounts';

  @override
  String get openingEditWarning =>
      'This will change the carried balance on all pages.';

  @override
  String get openingEditSaved => 'Opening balances updated';

  @override
  String get deleteAccountTitle => 'Delete Account';

  @override
  String get deleteAccountConfirmBody =>
      'All entries will be permanently deleted. This cannot be undone.';

  @override
  String get deleteAccountRequiresRecentLogin => 'Please sign in again and try';

  @override
  String get reminderTitle => 'Daily Reminder';

  @override
  String get reminderTimeLabel => 'Time';

  @override
  String get reminderNotificationBody => 'Have you written today\'s expenses?';

  @override
  String get reminderChannelName => 'Daily Ledger Reminder';

  @override
  String get reminderChannelDesc =>
      'Daily reminder to write today\'s expenses in Lal Khata';

  @override
  String get reminderPermissionDenied =>
      'Notification permission was not granted';

  @override
  String get bakiSettledLabel => 'Settled';

  @override
  String get monthSummaryMilanHeading => 'Cash Reconciliation';

  @override
  String get monthSummarySealedDays => 'Days Sealed';

  @override
  String get monthSummaryUnknownExpense => 'Unknown Expense';

  @override
  String get monthSummaryUnknownIncome => 'Unknown Income';

  @override
  String milanStreakBanner(String days) {
    return '$days-day seal streak';
  }

  @override
  String semanticsDaySealed(String date) {
    return '$date, sealed';
  }

  @override
  String semanticsDayUnsealed(String date) {
    return '$date, not sealed';
  }

  @override
  String semanticsDayFuture(String date) {
    return '$date, upcoming day';
  }

  @override
  String get bazarListTitle => 'Bazar List';

  @override
  String get bazarListSubtitle => 'Write down what to buy';

  @override
  String get bazarListCheckedSemantics => 'Purchased';

  @override
  String get bazarListItemHint => 'Item name';

  @override
  String get bazarListEstimateHint => 'Estimated price (optional)';

  @override
  String get bazarListAddButton => 'Add';

  @override
  String bazarListEstimatedTotal(String amount) {
    return 'Estimated total $amount';
  }

  @override
  String get bazarListFinishButton => 'Done shopping, write to ledger';

  @override
  String get bazarListEmpty => 'List is empty. Add items to buy.';

  @override
  String get bazarListErrorEnterName => 'Enter item name';

  @override
  String get smsPasteTitle => 'Write from Message';

  @override
  String get smsPasteHint => 'Paste bKash message here';

  @override
  String get smsPasteReadButton => 'Read';

  @override
  String get smsPasteFillButton => 'Fill Form';

  @override
  String get smsPasteNoAmount => 'Could not find an amount in the message';

  @override
  String get smsPasteNumberLabel => 'Number';

  @override
  String get smsDescReceived => 'bKash received';

  @override
  String get smsDescSent => 'bKash sent';

  @override
  String get deleteAccountReauthTitle => 'Verify Your Identity';

  @override
  String get deleteAccountReauthPasswordBody =>
      'Enter your password before deleting your account.';

  @override
  String get deleteAccountReauthCancelled =>
      'Verification cancelled. No data was deleted.';

  @override
  String get deleteAccountReauthFailed =>
      'Verification failed. No data was deleted.';

  @override
  String get deleteAccountDataDeletedAuthFailed =>
      'All data was deleted, but removing the account failed. Please sign in again and try.';

  @override
  String get openingDateLabel => 'Opening Date';

  @override
  String get errorDateBeforeOpening =>
      'Cannot write on a date before the opening date';

  @override
  String get errorOpeningDateAfterEntries =>
      'Entries exist on earlier dates, so the opening date cannot be moved later';

  @override
  String get bakiTxnEditTitle => 'Edit Transaction';

  @override
  String get bakiTxnDeleteConfirmTitle => 'Delete this transaction?';

  @override
  String get bakiTxnDeleteConfirmBody =>
      'This transaction will be removed and the balance will recalculate.';

  @override
  String get bakiTxnDeleteConfirmLinkedBody =>
      'This transaction and its linked ledger entry will both be removed. Your Baki and ledger totals will recalculate.';

  @override
  String creditCopyrightLine(String years, String owner) {
    return '© $years $owner. All rights reserved.';
  }

  @override
  String get creditEngineeredPrefix => 'Engineered with ';

  @override
  String get creditEngineeredSuffix => ' for Mobile Software Engineering';

  @override
  String get creditEngineeredSemantics =>
      'Engineered with love for Mobile Software Engineering';

  @override
  String get aboutAppTitle => 'About this app';

  @override
  String aboutVersionLabel(String version) {
    return 'Version $version';
  }

  @override
  String get aboutGithubLabel => 'GitHub';

  @override
  String get aboutGithubOpenError => 'Could not open link';

  @override
  String get authSessionExpired =>
      'Your session expired. Please sign in again.';

  @override
  String get e2eeSetupTitle => 'Set Secret Passphrase';

  @override
  String get e2eeSetupSubtitle => 'Only you can read your ledger';

  @override
  String get e2eeSetupWarning =>
      'Warning: If you lose both your passphrase and your recovery code, nobody can recover your data—not even the app developer.';

  @override
  String get e2eePassphraseLabel =>
      'Secret passphrase (at least 12 characters)';

  @override
  String get e2eePassphraseConfirmLabel => 'Confirm passphrase';

  @override
  String get e2eeCurrentPassphraseLabel => 'Current passphrase';

  @override
  String get e2eeNewPassphraseLabel =>
      'New passphrase (at least 12 characters)';

  @override
  String get e2eeSuggestPassphraseButton => 'Suggest random passphrase';

  @override
  String get e2eeStrengthWeak => 'Weak';

  @override
  String get e2eeStrengthFair => 'Fair';

  @override
  String get e2eeStrengthGood => 'Good';

  @override
  String get e2eeStrengthStrong => 'Strong';

  @override
  String get e2eeErrTooShort => 'Enter a passphrase of at least 12 characters';

  @override
  String get e2eeErrAllDigits =>
      'Digits-only PINs are not allowed — use words or letters';

  @override
  String get e2eeErrRepetitive => 'Avoid repeating the same characters';

  @override
  String get e2eeErrCommon =>
      'This password is too common — choose a stronger phrase';

  @override
  String get e2eeErrPersonal =>
      'Do not use your name or email as your passphrase';

  @override
  String get e2eeErrMismatch => 'Passphrases do not match';

  @override
  String get e2eeErrWrongPassphrase => 'Wrong passphrase. Please try again.';

  @override
  String get e2eeErrWrongRecovery =>
      'Invalid recovery code. Please check and try again.';

  @override
  String get e2eeErrWeakStoredKdf =>
      'Stored encryption parameters do not meet security minimums.';

  @override
  String get e2eeRememberDeviceTitle => 'Remember on this device';

  @override
  String get e2eeRememberDeviceHelper =>
      'Skip entering your passphrase on every launch';

  @override
  String get e2eeContinueButton => 'Continue';

  @override
  String get e2eeRecoveryTitle => 'Save Your Recovery Code';

  @override
  String get e2eeRecoverySubtitle => 'Shown once only';

  @override
  String get e2eeRecoveryWarning =>
      'If you forget your passphrase, this recovery code is the only way to unlock your ledger. Write it down safely. Losing both means permanent data loss.';

  @override
  String get e2eeRecoveryCopyButton => 'Copy code';

  @override
  String get e2eeRecoveryCopiedMessage => 'Recovery code copied';

  @override
  String get e2eeRecoveryConfirmPrompt =>
      'Confirm by entering these two groups';

  @override
  String e2eeRecoveryGroupLabel(String index) {
    return 'Group $index';
  }

  @override
  String get e2eeRecoveryConfirmErr =>
      'Entered groups do not match your recovery code';

  @override
  String get e2eeRecoverySavedCheckbox =>
      'I have safely written down my recovery code';

  @override
  String get e2eeRecoveryFinishButton => 'Lock & Protect Khata';

  @override
  String get e2eeUnlockTitle => 'Unlock Your Khata';

  @override
  String get e2eeUnlockSubtitle => 'Enter your secret passphrase';

  @override
  String get e2eeUnlockButton => 'Unlock Khata';

  @override
  String get e2eeUnlockUseRecoveryLink =>
      'Forgot passphrase? Use recovery code';

  @override
  String get e2eeUnlockResetLink => 'Lost everything? Reset and start fresh';

  @override
  String get e2eeRecoveryUnlockTitle => 'Unlock with Recovery Code';

  @override
  String get e2eeRecoveryUnlockSubtitle =>
      'Enter your recovery code and set a new passphrase';

  @override
  String get e2eeRecoveryCodeLabel => 'Recovery code';

  @override
  String get e2eeRecoveryUnlockButton => 'Verify & Set New Passphrase';

  @override
  String get e2eeChangePassphraseTitle => 'Change Passphrase';

  @override
  String get e2eeChangePassphraseSubtitle =>
      'Re-wraps only your key; all entries stay intact';

  @override
  String get e2eeChangePassphraseSaved => 'Passphrase updated';

  @override
  String get e2eeResetTitle1 => 'Erase all encrypted data?';

  @override
  String get e2eeResetBody1 =>
      'Without your passphrase or recovery code, existing entries, Baki, Milan, and Bazar items cannot be recovered. Starting fresh permanently deletes all encrypted data.';

  @override
  String get e2eeResetContinueButton => 'I understand, continue';

  @override
  String get e2eeResetTitle2 => 'Final confirmation';

  @override
  String e2eeResetBody2(String keyword) {
    return 'Type \"$keyword\" below to confirm.';
  }

  @override
  String get e2eeResetKeyword => 'DELETE';

  @override
  String get e2eeResetConfirmButton => 'Erase permanently & start fresh';

  @override
  String get e2eeResetDoneMessage =>
      'Encrypted data erased. You can now start fresh.';

  @override
  String get e2eeMigrationTitle => 'Encrypting Your Khata';

  @override
  String get e2eeMigrationSubtitle =>
      'Safely moving existing records to encrypted storage';

  @override
  String get e2eeMigrationBackupButton => 'Download backup first (JSON)';

  @override
  String get e2eeMigrationBackupHint =>
      'This backup file is unencrypted — keep it private or delete it after verifying.';

  @override
  String get e2eeMigrationBackupSuccess => 'Backup exported';

  @override
  String get e2eeMigrationStartButton => 'Start Encryption';

  @override
  String e2eeMigrationProgress(String done, String total) {
    return '$done / $total documents encrypted';
  }

  @override
  String get e2eeMigrationDoneMessage => 'All records encrypted safely';

  @override
  String get settingsSectionBackup => 'Backup & Restore';

  @override
  String get backupDownloadTitle => 'Download backup (JSON)';

  @override
  String get backupDownloadWarning =>
      'This file stores your ledger unencrypted. Keep it in a safe place.';

  @override
  String get backupDownloadConfirmButton => 'Download';

  @override
  String get backupDownloadSuccess => 'Backup saved';

  @override
  String get backupRestoreTitle => 'Restore from backup';

  @override
  String get backupRestoreSubtitle =>
      'Restore missing records from a previous JSON backup';

  @override
  String get restorePreviewTitle => 'Backup verified';

  @override
  String restorePreviewRecordsSummary(
    String entries,
    String people,
    String txns,
    String recs,
    String items,
  ) {
    return 'Entries: $entries · People: $people · Baki txns: $txns · Milan: $recs · List: $items';
  }

  @override
  String restorePreviewToAdd(String count) {
    return 'Will add: $count records';
  }

  @override
  String restorePreviewSkipped(String count) {
    return 'Already present (skipped): $count records';
  }

  @override
  String restorePreviewDateRange(String start, String end) {
    return 'Date range: $start — $end';
  }

  @override
  String get restorePreviewDeletedReturnNotice =>
      'Any records deleted after this backup will come back. Existing records will not be overwritten or deleted.';

  @override
  String get restorePreviewOpeningImport =>
      'Since this ledger is empty, opening balances and date will be imported from the backup.';

  @override
  String get restorePreviewOpeningKeep =>
      'Your current opening balances and opening date will be kept.';

  @override
  String get restoreDifferentAccountWarning =>
      'Warning: This backup file comes from a different account. Continue only if you are sure.';

  @override
  String restoreBlockedOpeningDateError(String openingDate) {
    return 'This backup contains records earlier than your current opening date ($openingDate), so it cannot be restored.';
  }

  @override
  String get restoreConfirmButton => 'Restore';

  @override
  String get restoreNothingToAdd =>
      'All records in this backup are already in your ledger.';

  @override
  String restoreSuccessMessage(String count) {
    return 'Restored $count records safely';
  }

  @override
  String restoreProgressLabel(String done, String total) {
    return 'Saving $done / $total records...';
  }

  @override
  String get restoreErrInvalidFile =>
      'This file is not a valid Lal Khata backup. Nothing was changed.';

  @override
  String get restoreErrTooLarge =>
      'Backup file is too large (max 10 MB). Nothing was changed.';

  @override
  String get restoreErrUnsupportedVersion =>
      'This backup format version is not supported. Nothing was changed.';

  @override
  String get restoreErrInvalidAmount =>
      'Backup contains an invalid amount. Nothing was changed.';

  @override
  String get restoreErrInvalidDate =>
      'Backup contains an invalid date. Nothing was changed.';

  @override
  String get restoreErrBrokenReference =>
      'Backup has broken references between Baki and ledger entries. Nothing was changed.';

  @override
  String get bakiPoliteReminderButton => 'Remind';

  @override
  String get bakiPoliteReminderTitle => 'Gentle reminder';

  @override
  String bakiPoliteReminderTemplate(String name, String amount) {
    return '$name, how are you? According to my records, you owe me $amount. It would be great if you could settle it at your convenience. Thank you.';
  }

  @override
  String get bakiPoliteReminderShareButton => 'Share';

  @override
  String get bakiPoliteReminderCopied => 'Message copied to clipboard';

  @override
  String get bakiPoliteReminderEmptyError =>
      'Please enter a message before sharing';

  @override
  String get bakiPoliteReminderHelper =>
      'You can edit the message before sharing. It is never saved.';
}
