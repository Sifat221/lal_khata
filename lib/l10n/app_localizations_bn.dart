// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for Bengali Bangla (`bn`).
class AppLocalizationsBn extends AppLocalizations {
  AppLocalizationsBn([String locale = 'bn']) : super(locale);

  @override
  String get appTitle => 'লাল খাতা';

  @override
  String get coverSubtitleEn => 'LAL KHATA';

  @override
  String get coverTagline => 'আপনার হিসাব, আপনার খাতায়';

  @override
  String get coverLabelName => 'নাম';

  @override
  String get coverLabelVolume => 'খণ্ড';

  @override
  String get coverLabelPage => 'পাতা';

  @override
  String get coverDefaultName => 'রাফি';

  @override
  String get coverOldBooks => 'পুরনো খাতা';

  @override
  String get coverOpenTodayButton => 'আজকের পাতা খুলুন';

  @override
  String get coverAccountSheetTitle => 'খাতার সেটিংস';

  @override
  String get coverLanguageLabel => 'ভাষা';

  @override
  String get coverLangBangla => 'বাংলা';

  @override
  String get coverLangEnglish => 'English';

  @override
  String get coverSignOutButton => 'বেরিয়ে যান';

  @override
  String get coverLoadDemoTitle => 'ডেমো ডেটা লোড করবেন?';

  @override
  String get coverLoadDemoBody =>
      '২১ ডিসেম্বর ২০২৬-এর নমুনা এন্ট্রি, বাকি এবং মাসিক যোগফল আপনার খাতায় লেখা হবে।';

  @override
  String get coverLoadDemoConfirm => 'ডেমো ডেটা লোড করুন';

  @override
  String get coverLoadDemoSuccess => 'ডেমো ডেটা লোড হয়েছে';

  @override
  String get welcomeTitle => 'স্বাগতম';

  @override
  String get welcomeSubtitle => 'আপনার নতুন লাল খাতা শুরু করুন';

  @override
  String get welcomeNameLabel => 'আপনার নাম';

  @override
  String get welcomeNameHint => 'যেমন: রাফি';

  @override
  String get welcomeOpeningSection => 'শুরুর ব্যালেন্স (ঐচ্ছিক)';

  @override
  String get welcomeOpeningCash => 'হাতে নগদ';

  @override
  String get welcomeOpeningBkash => 'বিকাশ';

  @override
  String get welcomeOpeningCard => 'কার্ড';

  @override
  String get welcomeStartButton => 'খাতা শুরু করুন';

  @override
  String get navToday => 'আজ';

  @override
  String get navBaki => 'বাকি';

  @override
  String get navMilan => 'মিলান';

  @override
  String get navKhata => 'খাতা';

  @override
  String get todaysPageTitle => 'আজকের পাতা';

  @override
  String get otherDayPageTitle => 'খাতার পাতা';

  @override
  String pageBadge(String day) {
    return 'পাতা $day';
  }

  @override
  String get colNo => 'নং';

  @override
  String get colDescription => 'বিবরণ';

  @override
  String get colJoma => 'জমা';

  @override
  String get colKhoroch => 'খরচ';

  @override
  String get carryForwardLabel => 'পূর্বের জের';

  @override
  String get todaysTotalLabel => 'আজকের যোগফল';

  @override
  String get daysTotalLabel => 'দিনের যোগফল';

  @override
  String get nextPageCarryLabel => 'পরের পাতায় জের';

  @override
  String get writeFabLabel => 'লিখুন';

  @override
  String get entryDeleted => 'লেখা মুছে ফেলা হয়েছে';

  @override
  String get undo => 'ফিরিয়ে আনুন';

  @override
  String get deleteAction => 'মুছুন';

  @override
  String get pageEmptyTitle => 'এই পাতায় এখনো কোনো লেখা নেই';

  @override
  String get pageEmptySubtitle =>
      'নিচের \"লিখুন\" বোতামে চাপ দিয়ে প্রথম হিসাব লিখুন';

  @override
  String get pageTomorrowLimit => 'আগামীকালের পরের পাতা এখনো খোলা হয়নি';

  @override
  String get retryButton => 'আবার চেষ্টা করুন';

  @override
  String get newEntryTitle => 'নতুন লেখা';

  @override
  String get editEntryTitle => 'লেখা সম্পাদনা';

  @override
  String writeSubtitleToday(String day) {
    return 'পাতা $day · আজ';
  }

  @override
  String writeSubtitleDate(String day, String dateLabel) {
    return 'পাতা $day · $dateLabel';
  }

  @override
  String get typeJoma => 'জমা';

  @override
  String get typeKhoroch => 'খরচ';

  @override
  String get descriptionLabel => 'বিবরণ';

  @override
  String get descriptionHint => 'যেমন: দুপুরের খাবার';

  @override
  String get amountLabel => 'টাকার অঙ্ক';

  @override
  String get catFood => 'খাবার';

  @override
  String get catTransport => 'যাতায়াত';

  @override
  String get catBill => 'বিল';

  @override
  String get catEducation => 'পড়াশোনা';

  @override
  String get catBazar => 'বাজার';

  @override
  String get catMedicine => 'ঔষধ';

  @override
  String get catOther => 'অন্যান্য';

  @override
  String get sourceCash => 'হাতে নগদ';

  @override
  String get sourceBkash => 'বিকাশ';

  @override
  String get sourceCard => 'কার্ড';

  @override
  String writeFooterNote(String day, String dateText) {
    return 'পাতা $day-এ লেখা হবে · $dateText';
  }

  @override
  String get writeSubmitButton => 'খাতায় লিখুন';

  @override
  String get writeSaveChangesButton => 'সংরক্ষণ করুন';

  @override
  String get writeDeleteConfirmTitle => 'লেখাটি মুছে ফেলবেন?';

  @override
  String get writeDeleteConfirmBody =>
      'এই লেখাটি খাতা থেকে মুছে যাবে এবং যোগফল নতুন করে হিসাব হবে।';

  @override
  String get writeDeleteConfirmAction => 'মুছে ফেলুন';

  @override
  String get writeChangeDateTooltip => 'তারিখ বদলান';

  @override
  String get errorEnterDescription => 'বিবরণ লিখুন';

  @override
  String get errorEnterAmount => 'টাকার অঙ্ক লিখুন';

  @override
  String get bakiTitle => 'বাকির খাতা';

  @override
  String get bakiSubtitle => 'পাবো আর দেবো, এক জায়গায়';

  @override
  String get bakiTotalPabo => 'মোট পাবো';

  @override
  String get bakiTotalDebo => 'মোট দেবো';

  @override
  String bakiNetMoreReceive(String amount) {
    return 'নিট: $amount টাকা বেশি পাবেন';
  }

  @override
  String bakiNetMorePay(String amount) {
    return 'নিট: $amount টাকা বেশি দেবেন';
  }

  @override
  String get bakiNetBalanced => 'নিট: সব হিসাব সমান';

  @override
  String get bakiFilterAll => 'সবাই';

  @override
  String get bakiFilterPabo => 'পাবো';

  @override
  String get bakiFilterDebo => 'দেবো';

  @override
  String get bakiTagPabo => 'পাবো';

  @override
  String get bakiTagDebo => 'দেবো';

  @override
  String bakiDaysAgo(String days) {
    return '$days দিন ধরে';
  }

  @override
  String get bakiOngoing => 'এখনও চলছে';

  @override
  String get bakiSendReminder => 'তাগাদা পাঠান';

  @override
  String get bakiNoPhoneTooltip => 'তাগাদা পাঠাতে ফোন নম্বর যোগ করুন';

  @override
  String get bakiMoneyReceived => 'টাকা পেলাম';

  @override
  String get bakiMoneyPaid => 'শোধ করলাম';

  @override
  String get bakiAddMore => 'আরও বাকি';

  @override
  String bakiAddMoreTitle(String name) {
    return '$name · আরও বাকি';
  }

  @override
  String bakiReminderSmsBody(String name, String amount) {
    return 'আসসালামু আলাইকুম $name, লাল খাতার হিসাব অনুযায়ী আপনার কাছে ৳ $amount বাকি আছে। সুবিধামতো পরিশোধ করলে কৃতজ্ঞ থাকব।';
  }

  @override
  String get bakiSmsError => 'SMS অ্যাপ খোলা যায়নি';

  @override
  String get bakiEmptyState => 'এখনো কোনো বাকি লেখা হয়নি';

  @override
  String get bakiAddTitle => 'নতুন বাকি যোগ করুন';

  @override
  String get bakiEditPersonTitle => 'তথ্য সম্পাদনা';

  @override
  String get bakiPersonNameLabel => 'ব্যক্তি বা দোকানের নাম';

  @override
  String get bakiPersonNameHint => 'যেমন: তানভীর ভাই';

  @override
  String get bakiPhoneLabel => 'ফোন নম্বর (ঐচ্ছিক)';

  @override
  String get bakiPhoneHint => '01XXXXXXXXX';

  @override
  String get bakiNoteLabel => 'বিবরণ';

  @override
  String get bakiNoteHint => 'যেমন: মেসের বাজার';

  @override
  String get bakiDirectionLabel => 'ধরন';

  @override
  String get bakiSaveButton => 'সংরক্ষণ করুন';

  @override
  String get bakiCancelButton => 'বাতিল';

  @override
  String get bakiSettleTitle => 'বাকি পরিশোধ';

  @override
  String bakiSettlePromptPabo(String name) {
    return '$name-এর কাছ থেকে কত টাকা পেলেন?';
  }

  @override
  String bakiSettlePromptDebo(String name) {
    return '$name-কে কত টাকা শোধ করলেন?';
  }

  @override
  String get bakiSettleFullButton => 'সব টাকা মিটিয়ে দিন';

  @override
  String get bakiOverpayError => 'বাকির চেয়ে বেশি লেখা যাবে না';

  @override
  String get bakiSettleConfirm => 'নিশ্চিত করুন';

  @override
  String get bakiSettleAlsoRecordLedger => 'আজকের খাতাতেও লিখুন';

  @override
  String bakiSettleEntryDescPabo(String name) {
    return 'বাকি আদায় · $name';
  }

  @override
  String bakiSettleEntryDescDebo(String name) {
    return 'বাকি শোধ · $name';
  }

  @override
  String get bakiSettleDefaultNotePabo => 'টাকা পেলাম';

  @override
  String get bakiSettleDefaultNoteDebo => 'শোধ করলাম';

  @override
  String get bakiMenuEdit => 'সম্পাদনা';

  @override
  String get bakiMenuArchive => 'আর্কাইভ করুন';

  @override
  String get bakiMenuDelete => 'মুছে ফেলুন';

  @override
  String bakiDeleteConfirmTitle(String name) {
    return '$name-কে মুছে ফেলবেন?';
  }

  @override
  String get bakiDeleteConfirmBody =>
      'এই ব্যক্তির সব বাকির হিসাব স্থায়ীভাবে মুছে যাবে।';

  @override
  String bakiArchivedMessage(String name) {
    return '$name-কে আর্কাইভ করা হয়েছে';
  }

  @override
  String get milanTitle => 'হিসাব মিলান';

  @override
  String milanSubtitle(String monthYear) {
    return '$monthYear · হাতে নগদ';
  }

  @override
  String get milanBookCashLabel => 'খাতায় আছে';

  @override
  String get milanCountedCashLabel => 'আপনি গুনলেন';

  @override
  String get milanColNote => 'নোট';

  @override
  String get milanColCount => 'সংখ্যা';

  @override
  String get milanColTotal => 'মোট';

  @override
  String get milanTotalCounted => 'মোট গুনলাম';

  @override
  String milanNotesCount(String count) {
    return '$countটি নোট';
  }

  @override
  String milanShortfallTitle(String amount) {
    return '৳ $amount কম পাওয়া গেছে';
  }

  @override
  String get milanShortfallSubtitle => 'কোনো খরচ লিখতে ভুলে গেছেন?';

  @override
  String get milanShortfallButton => 'অজানা খরচ হিসেবে লিখুন';

  @override
  String get milanUnknownExpenseDesc => 'অজানা খরচ';

  @override
  String milanSurplusTitle(String amount) {
    return '৳ $amount বেশি পাওয়া গেছে';
  }

  @override
  String get milanSurplusSubtitle => 'কোনো জমা লিখতে ভুলে গেছেন?';

  @override
  String get milanSurplusButton => 'অজানা জমা হিসেবে লিখুন';

  @override
  String get milanUnknownIncomeDesc => 'অজানা জমা';

  @override
  String get milanMatchedTitle => 'হিসাব মিলেছে';

  @override
  String get milanMatchedSubtitle => 'খাতা আর হাতে নগদ একদম ঠিক আছে';

  @override
  String get milanSealButton => 'সিল দিন';

  @override
  String get milanSealedButton => 'সিল দেওয়া হয়েছে';

  @override
  String get milanSealPlaceholder => 'মিললে\nসিল';

  @override
  String get milanSealMatched => 'হিসাব\nমিলেছে';

  @override
  String get milanSealDoneMessage => 'আজকের হিসাবে সিল দেওয়া হয়েছে';

  @override
  String get authSignInTitle => 'খাতায় প্রবেশ করুন';

  @override
  String get authSignUpTitle => 'নতুন খাতা খুলুন';

  @override
  String get authNameLabel => 'আপনার নাম';

  @override
  String get authEmailLabel => 'ইমেইল';

  @override
  String get authPasswordLabel => 'পাসওয়ার্ড';

  @override
  String get authForgotPassword => 'পাসওয়ার্ড ভুলে গেছেন?';

  @override
  String get authResetTitle => 'পাসওয়ার্ড রিসেট করুন';

  @override
  String get authResetSubtitle => 'আপনার ইমেইল লিখুন, রিসেট লিংক পাঠানো হবে।';

  @override
  String get authResetSendButton => 'লিংক পাঠান';

  @override
  String get authResetSentMessage =>
      'পাসওয়ার্ড রিসেট লিংক আপনার ইমেইলে পাঠানো হয়েছে';

  @override
  String get authSignInButton => 'প্রবেশ করুন';

  @override
  String get authSignUpButton => 'নতুন খাতা খুলুন';

  @override
  String get authGoogleButton => 'গুগল দিয়ে প্রবেশ করুন';

  @override
  String get authSwitchToSignUp => 'নতুন ব্যবহারকারী? নতুন খাতা খুলুন';

  @override
  String get authSwitchToSignIn => 'আগে থেকেই অ্যাকাউন্ট আছে? প্রবেশ করুন';

  @override
  String get authDemoButton => 'ডেমো খাতা খুলুন';

  @override
  String get authDemoNotice =>
      'Firebase এখনো কনফিগার করা হয়নি — ডিবাগ প্রিভিউতে ডেমো ডেটা দেখুন।';

  @override
  String get authSignOut => 'বেরিয়ে যান';

  @override
  String get authErrorInvalidEmail => 'ইমেইল ঠিকানাটি সঠিক নয়';

  @override
  String get authErrorShortPassword => 'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে';

  @override
  String get authErrorEnterName => 'আপনার নাম লিখুন';

  @override
  String get authErrorUserDisabled => 'এই অ্যাকাউন্টটি নিষ্ক্রিয় করা হয়েছে';

  @override
  String get authErrorUserNotFound => 'এই ইমেইলে কোনো খাতা পাওয়া যায়নি';

  @override
  String get authErrorWrongPassword => 'ইমেইল বা পাসওয়ার্ড ভুল হয়েছে';

  @override
  String get authErrorEmailInUse => 'এই ইমেইল দিয়ে আগেই খাতা খোলা আছে';

  @override
  String get authErrorWeakPassword =>
      'পাসওয়ার্ডটি খুবই দুর্বল — কমপক্ষে ৬ অক্ষর দিন';

  @override
  String get authErrorTooManyRequests =>
      'অনেকবার চেষ্টা করা হয়েছে, কিছুক্ষণ পরে আবার চেষ্টা করুন';

  @override
  String get authErrorNetwork => 'ইন্টারনেট সংযোগ নেই, পরে আবার চেষ্টা করুন';

  @override
  String get authErrorOperationNotAllowed => 'এই লগইন পদ্ধতিটি চালু করা নেই';

  @override
  String get authErrorDifferentCredential =>
      'এই ইমেইল অন্য লগইন পদ্ধতিতে যুক্ত আছে';

  @override
  String get authErrorPopupBlocked =>
      'ব্রাউজার পপ-আপ ব্লক করেছে। পপ-আপ চালু করুন অথবা ইমেইল দিয়ে প্রবেশ করুন।';

  @override
  String get authErrorGeneric => 'প্রবেশ করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get loadingLabel => 'লোড হচ্ছে...';

  @override
  String get genericError => 'কিছু একটা সমস্যা হয়েছে';

  @override
  String get backTooltip => 'ফিরে যান';

  @override
  String get closeTooltip => 'বন্ধ করুন';

  @override
  String get addBakiTooltip => 'নতুন বাকি যোগ করুন';

  @override
  String get decreaseNoteTooltip => 'নোট কমান';

  @override
  String get increaseNoteTooltip => 'নোট বাড়ান';

  @override
  String get backspaceTooltip => 'মুছুন';

  @override
  String semanticsEntryRow(String description, String type, String amount) {
    return '$description, $type, $amount টাকা';
  }

  @override
  String semanticsCoverNameTap(String name) {
    return 'খাতার নাম $name, ভাষা ও লগ আউট সেটিংস খুলতে ট্যাপ করুন';
  }

  @override
  String get writeSaveError => 'সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get monthSummaryTitle => 'খণ্ডের যোগফল';

  @override
  String get monthSummaryOpeningCarry => 'শুরুর জের';

  @override
  String get monthSummaryTotalJoma => 'মোট জমা';

  @override
  String get monthSummaryTotalKhoroch => 'মোট খরচ';

  @override
  String get monthSummaryClosingCarry => 'শেষ জের';

  @override
  String get monthSummaryCategoriesHeading => 'খরচের খাত';

  @override
  String get monthSummaryColCategory => 'খাত';

  @override
  String get monthSummaryColCount => 'সংখ্যা';

  @override
  String get monthSummaryColTotal => 'মোট';

  @override
  String get monthSummaryColShare => 'ভাগ';

  @override
  String get monthSummaryTotalRow => 'মোট';

  @override
  String get monthSummarySourcesHeading => 'কোথায় কত';

  @override
  String get monthSummaryColSource => 'মাধ্যম';

  @override
  String get monthSummaryOpenFirstPage => 'প্রথম পাতা খুলুন';

  @override
  String get monthSummaryEmpty => 'এই খণ্ডে এখনও কিছু লেখা হয়নি';

  @override
  String get monthSummaryPrevTooltip => 'আগের খণ্ড';

  @override
  String get monthSummaryNextTooltip => 'পরের খণ্ড';

  @override
  String get dateJumpTitle => 'তারিখে যান';

  @override
  String get dateJumpSearchHint => 'লেখা খুঁজুন';

  @override
  String get dateJumpToday => 'আজ';

  @override
  String get dateJumpNoResults => 'কিছু পাওয়া যায়নি';

  @override
  String get dateJumpPrevMonthTooltip => 'আগের মাস';

  @override
  String get dateJumpNextMonthTooltip => 'পরের মাস';

  @override
  String get settingsSectionSecurity => 'নিরাপত্তা';

  @override
  String get settingsSectionOpening => 'শুরুর টাকা';

  @override
  String get settingsSectionAccount => 'অ্যাকাউন্ট';

  @override
  String get appLockTitle => 'অ্যাপ লক';

  @override
  String get appLockHelperEnabled => 'ফোনের স্ক্রিন লক দিয়ে খাতা খুলতে হবে';

  @override
  String get appLockHelperUnavailable => 'আগে ফোনে স্ক্রিন লক চালু করুন';

  @override
  String get appLockLockedText => 'খাতা বন্ধ আছে';

  @override
  String get appLockUnlockButton => 'খুলুন';

  @override
  String get appLockAuthReason => 'খাতা খুলতে আপনার পরিচয় দিন';

  @override
  String get appLockAuthFailed => 'খোলা যায়নি। আবার চেষ্টা করুন।';

  @override
  String get openingEditTitle => 'শুরুর টাকা';

  @override
  String get openingEditSubtitle =>
      'হাতে নগদ, বিকাশ ও কার্ডের শুরুর পরিমাণ বদলান';

  @override
  String get openingEditWarning => 'এতে সব পাতার জের বদলে যাবে।';

  @override
  String get openingEditSaved => 'শুরুর টাকা সংরক্ষণ করা হয়েছে';

  @override
  String get deleteAccountTitle => 'অ্যাকাউন্ট মুছে ফেলুন';

  @override
  String get deleteAccountConfirmBody =>
      'সব লেখা চিরতরে মুছে যাবে। এটা ফেরানো যাবে না।';

  @override
  String get deleteAccountRequiresRecentLogin => 'আবার ঢুকে চেষ্টা করুন';

  @override
  String get reminderTitle => 'রোজ মনে করিয়ে দিন';

  @override
  String get reminderTimeLabel => 'সময়';

  @override
  String get reminderNotificationBody => 'আজকের খরচ লিখেছেন?';

  @override
  String get reminderChannelName => 'দৈনিক হিসাব মনে করানো';

  @override
  String get reminderChannelDesc => 'প্রতিদিন লাল খাতায় খরচ লেখার স্মারক';

  @override
  String get reminderPermissionDenied => 'নোটিফিকেশন অনুমতি দেওয়া হয়নি';

  @override
  String get bakiSettledLabel => 'পরিশোধিত';

  @override
  String get monthSummaryMilanHeading => 'হিসাব মিলান';

  @override
  String get monthSummarySealedDays => 'সিল দেওয়া দিন';

  @override
  String get monthSummaryUnknownExpense => 'অজানা খরচ';

  @override
  String get monthSummaryUnknownIncome => 'অজানা জমা';

  @override
  String milanStreakBanner(String days) {
    return 'টানা $days দিন সিল দিয়েছেন';
  }

  @override
  String semanticsDaySealed(String date) {
    return '$date, সিল দেওয়া হয়েছে';
  }

  @override
  String semanticsDayUnsealed(String date) {
    return '$date, সিল দেওয়া হয়নি';
  }

  @override
  String semanticsDayFuture(String date) {
    return '$date, আগামী দিন';
  }

  @override
  String get bazarListTitle => 'বাজারের ফর্দ';

  @override
  String get bazarListSubtitle => 'কী কিনবেন, লিখে রাখুন';

  @override
  String get bazarListCheckedSemantics => 'কেনা হয়েছে';

  @override
  String get bazarListItemHint => 'জিনিসের নাম';

  @override
  String get bazarListEstimateHint => 'আনুমানিক দাম (ঐচ্ছিক)';

  @override
  String get bazarListAddButton => 'যোগ করুন';

  @override
  String bazarListEstimatedTotal(String amount) {
    return 'আনুমানিক মোট $amount';
  }

  @override
  String get bazarListFinishButton => 'বাজার শেষ, খাতায় লিখুন';

  @override
  String get bazarListEmpty => 'ফর্দ ফাঁকা। কেনার জিনিস যোগ করুন।';

  @override
  String get bazarListErrorEnterName => 'জিনিসের নাম লিখুন';

  @override
  String get smsPasteTitle => 'মেসেজ থেকে লিখুন';

  @override
  String get smsPasteHint => 'বিকাশের মেসেজ এখানে পেস্ট করুন';

  @override
  String get smsPasteReadButton => 'পড়ুন';

  @override
  String get smsPasteFillButton => 'ফর্মে নিন';

  @override
  String get smsPasteNoAmount => 'মেসেজ থেকে টাকা পাওয়া যায়নি';

  @override
  String get smsPasteNumberLabel => 'নম্বর';

  @override
  String get smsDescReceived => 'বিকাশ পেলাম';

  @override
  String get smsDescSent => 'বিকাশ পাঠালাম';

  @override
  String get deleteAccountReauthTitle => 'পরিচয় নিশ্চিত করুন';

  @override
  String get deleteAccountReauthPasswordBody =>
      'অ্যাকাউন্ট মুছে ফেলার আগে আপনার পাসওয়ার্ড দিন।';

  @override
  String get deleteAccountReauthCancelled =>
      'পরিচয় যাচাই বাতিল হয়েছে। কোনো লেখা মুছে যায়নি।';

  @override
  String get deleteAccountReauthFailed =>
      'পরিচয় যাচাই করা যায়নি। কোনো লেখা মুছে যায়নি।';

  @override
  String get deleteAccountDataDeletedAuthFailed =>
      'সব লেখা মুছে ফেলা হয়েছে, তবে অ্যাকাউন্টটি মুছতে সমস্যা হয়েছে। আবার ঢুকে চেষ্টা করুন।';

  @override
  String get openingDateLabel => 'শুরুর তারিখ';

  @override
  String get errorDateBeforeOpening =>
      'খাতা শুরুর তারিখের আগের তারিখে লেখা যাবে না';

  @override
  String get errorOpeningDateAfterEntries =>
      'আগের তারিখে লেখা আছে, তাই শুরুর তারিখ এর পরে দেওয়া যাবে না';

  @override
  String get bakiTxnEditTitle => 'লেনদেন সম্পাদনা';

  @override
  String get bakiTxnDeleteConfirmTitle => 'লেনদেনটি মুছে ফেলবেন?';

  @override
  String get bakiTxnDeleteConfirmBody =>
      'এই লেনদেনটি মুছে যাবে এবং বাকির হিসাব নতুন করে মিলবে।';

  @override
  String get bakiTxnDeleteConfirmLinkedBody =>
      'এই লেনদেনটি এবং এর সাথে যুক্ত খাতার লেখাটিও মুছে যাবে। বাকি ও খাতার হিসাব নতুন করে মিলবে।';

  @override
  String creditCopyrightLine(String years, String owner) {
    return '© $years $owner। সর্বস্বত্ব সংরক্ষিত।';
  }

  @override
  String get creditEngineeredPrefix =>
      'মোবাইল সফটওয়্যার ইঞ্জিনিয়ারিংয়ের জন্য ';

  @override
  String get creditEngineeredSuffix => ' দিয়ে তৈরি';

  @override
  String get creditEngineeredSemantics =>
      'মোবাইল সফটওয়্যার ইঞ্জিনিয়ারিংয়ের জন্য ভালোবাসা দিয়ে তৈরি';

  @override
  String get aboutAppTitle => 'এই অ্যাপ সম্পর্কে';

  @override
  String aboutVersionLabel(String version) {
    return 'সংস্করণ $version';
  }

  @override
  String get aboutGithubLabel => 'GitHub';

  @override
  String get aboutGithubOpenError => 'লিংক খোলা যায়নি';

  @override
  String get authSessionExpired =>
      'আপনার সেশন শেষ হয়ে গেছে। আবার প্রবেশ করুন।';

  @override
  String get e2eeSetupTitle => 'গোপন পাসফ্রেজ সেট করুন';

  @override
  String get e2eeSetupSubtitle => 'শুধু আপনিই আপনার খাতা পড়তে পারবেন';

  @override
  String get e2eeSetupWarning =>
      'সতর্কতা: পাসফ্রেজ এবং রিকভারি কোড—দুটোই হারিয়ে ফেললে আপনার হিসাব আর কেউ ফিরিয়ে দিতে পারবে না, এমনকি অ্যাপের নির্মাতাও নন।';

  @override
  String get e2eePassphraseLabel => 'গোপন পাসফ্রেজ (কমপক্ষে ১২ অক্ষর)';

  @override
  String get e2eePassphraseConfirmLabel => 'পাসফ্রেজ আবার লিখুন';

  @override
  String get e2eeCurrentPassphraseLabel => 'বর্তমান পাসফ্রেজ';

  @override
  String get e2eeNewPassphraseLabel => 'নতুন পাসফ্রেজ (কমপক্ষে ১২ অক্ষর)';

  @override
  String get e2eeSuggestPassphraseButton => 'এলোমেলো পাসফ্রেজ তৈরি করুন';

  @override
  String get e2eeStrengthWeak => 'দুর্বল';

  @override
  String get e2eeStrengthFair => 'মোটামুটি';

  @override
  String get e2eeStrengthGood => 'ভালো';

  @override
  String get e2eeStrengthStrong => 'শক্তিশালী';

  @override
  String get e2eeErrTooShort => 'কমপক্ষে ১২ অক্ষরের পাসফ্রেজ দিন';

  @override
  String get e2eeErrAllDigits =>
      'শুধু সংখ্যা (পিন) দেওয়া যাবে না — অক্ষর বা শব্দ ব্যবহার করুন';

  @override
  String get e2eeErrRepetitive => 'একই অক্ষর বারবার ব্যবহার করা যাবে না';

  @override
  String get e2eeErrCommon =>
      'এটি খুব পরিচিত পাসওয়ার্ড — আরও ভিন্ন শব্দ বেছে নিন';

  @override
  String get e2eeErrPersonal =>
      'আপনার নাম বা ইমেইল পাসফ্রেজ হিসেবে দেওয়া যাবে না';

  @override
  String get e2eeErrMismatch => 'দুটি পাসফ্রেজ মিলছে না';

  @override
  String get e2eeErrWrongPassphrase => 'পাসফ্রেজ ভুল হয়েছে। আবার চেষ্টা করুন।';

  @override
  String get e2eeErrWrongRecovery => 'রিকভারি কোড সঠিক নয়। আবার যাচাই করুন।';

  @override
  String get e2eeErrWeakStoredKdf =>
      'সার্ভারে রাখা এনক্রিপশন সেটিংস নিরাপদ নয়। অনুগ্রহ করে অ্যাপ আপডেট করুন বা যাচাই করুন।';

  @override
  String get e2eeRememberDeviceTitle => 'এই ডিভাইসে মনে রাখুন';

  @override
  String get e2eeRememberDeviceHelper =>
      'চালু থাকলে প্রতিবার পাসফ্রেজ লিখতে হবে না';

  @override
  String get e2eeContinueButton => 'পরবর্তী';

  @override
  String get e2eeRecoveryTitle => 'রিকভারি কোড সংরক্ষণ করুন';

  @override
  String get e2eeRecoverySubtitle => 'এটি শুধু একবারই দেখানো হবে';

  @override
  String get e2eeRecoveryWarning =>
      'পাসফ্রেজ ভুলে গেলে শুধু এই কোড দিয়েই খাতা খোলা যাবে। কাগজে লিখে বা নিরাপদ জায়গায় রাখুন। দুটোই হারালে কেউ ডেটা ফেরাতে পারবে না।';

  @override
  String get e2eeRecoveryCopyButton => 'কোড কপি করুন';

  @override
  String get e2eeRecoveryCopiedMessage => 'রিকভারি কোড কপি হয়েছে';

  @override
  String get e2eeRecoveryConfirmPrompt => 'নিশ্চিত করতে নিচের দুটি অংশ লিখুন';

  @override
  String e2eeRecoveryGroupLabel(String index) {
    return 'অংশ $index';
  }

  @override
  String get e2eeRecoveryConfirmErr => 'লিখে রাখা কোডের সাথে অংশ দুটি মিলছে না';

  @override
  String get e2eeRecoverySavedCheckbox => 'আমি রিকভারি কোড নিরাপদে লিখে রেখেছি';

  @override
  String get e2eeRecoveryFinishButton => 'খাতা তালাবদ্ধ করুন';

  @override
  String get e2eeUnlockTitle => 'খাতা খুলুন';

  @override
  String get e2eeUnlockSubtitle => 'আপনার গোপন পাসফ্রেজ দিন';

  @override
  String get e2eeUnlockButton => 'খাতা খুলুন';

  @override
  String get e2eeUnlockUseRecoveryLink =>
      'পাসফ্রেজ ভুলে গেছেন? রিকভারি কোড দিন';

  @override
  String get e2eeUnlockResetLink => 'সব ভুলে গেছি, নতুন খাতা শুরু করুন';

  @override
  String get e2eeRecoveryUnlockTitle => 'রিকভারি কোড দিয়ে খুলুন';

  @override
  String get e2eeRecoveryUnlockSubtitle =>
      'রিকভারি কোড দিন এবং নতুন পাসফ্রেজ সেট করুন';

  @override
  String get e2eeRecoveryCodeLabel => 'রিকভারি কোড';

  @override
  String get e2eeRecoveryUnlockButton => 'যাচাই করে নতুন পাসফ্রেজ দিন';

  @override
  String get e2eeChangePassphraseTitle => 'পাসফ্রেজ বদলান';

  @override
  String get e2eeChangePassphraseSubtitle =>
      'শুধু তালার চাবি বদলাবে, সব লেখা ঠিক থাকবে';

  @override
  String get e2eeChangePassphraseSaved => 'পাসফ্রেজ বদলানো হয়েছে';

  @override
  String get e2eeResetTitle1 => 'সব এনক্রিপ্টেড লেখা মুছে ফেলবেন?';

  @override
  String get e2eeResetBody1 =>
      'পাসফ্রেজ ও রিকভারি কোড ছাড়া পুরনো কোনো হিসাব, বাকি বা বাজারের ফর্দ উদ্ধার করা সম্ভব নয়। নতুন করে শুরু করলে আগের সব লেখা চিরতরে মুছে যাবে।';

  @override
  String get e2eeResetContinueButton => 'বুঝেছি, এগিয়ে যান';

  @override
  String get e2eeResetTitle2 => 'চূড়ান্ত নিশ্চিতকরণ';

  @override
  String e2eeResetBody2(String keyword) {
    return 'এগিয়ে যেতে নিচের ঘরে \"$keyword\" লিখুন।';
  }

  @override
  String get e2eeResetKeyword => 'মুছে ফেলুন';

  @override
  String get e2eeResetConfirmButton => 'চিরতরে মুছে নতুন শুরু করুন';

  @override
  String get e2eeResetDoneMessage =>
      'আগের এনক্রিপ্টেড ডেটা মুছে নতুন খাতা শুরু হয়েছে';

  @override
  String get e2eeMigrationTitle => 'খাতা এনক্রিপ্ট হচ্ছে';

  @override
  String get e2eeMigrationSubtitle =>
      'পুরনো লেখা নিরাপদভাবে নতুন তালায় সরানো হচ্ছে';

  @override
  String get e2eeMigrationBackupButton => 'আগে ব্যাকআপ ডাউনলোড করুন (JSON)';

  @override
  String get e2eeMigrationBackupHint =>
      'ব্যাকআপ ফাইলটি এনক্রিপ্টেড নয় — নিরাপদ স্থানে রাখুন বা কাজ শেষে মুছে দিন।';

  @override
  String get e2eeMigrationBackupSuccess => 'ব্যাকআপ তৈরি হয়েছে';

  @override
  String get e2eeMigrationStartButton => 'এনক্রিপশন শুরু করুন';

  @override
  String e2eeMigrationProgress(String done, String total) {
    return '$done / $total নথি নিরাপদ হয়েছে';
  }

  @override
  String get e2eeMigrationDoneMessage => 'সব হিসাব নিরাপদভাবে এনক্রিপ্ট হয়েছে';

  @override
  String get settingsSectionBackup => 'ব্যাকআপ ও পুনরুদ্ধার';

  @override
  String get backupDownloadTitle => 'ব্যাকআপ ডাউনলোড করুন (JSON)';

  @override
  String get backupDownloadWarning =>
      'এই ফাইলে আপনার হিসাব খোলা অবস্থায় থাকবে। নিরাপদ জায়গায় রাখুন।';

  @override
  String get backupDownloadConfirmButton => 'ডাউনলোড করুন';

  @override
  String get backupDownloadSuccess => 'ব্যাকআপ তৈরি হয়েছে';

  @override
  String get backupRestoreTitle => 'ব্যাকআপ থেকে ফেরত আনুন';

  @override
  String get backupRestoreSubtitle =>
      'আগের JSON ফাইল থেকে হারানো লেখা ফেরত আনুন';

  @override
  String get restorePreviewTitle => 'ব্যাকআপ যাচাই হয়েছে';

  @override
  String restorePreviewRecordsSummary(
    String entries,
    String people,
    String txns,
    String recs,
    String items,
  ) {
    return 'এন্ট্রি $entriesটি · ব্যক্তি $peopleজন · বাকি লেনদেন $txnsটি · মিলান $recsটি · ফর্দ $itemsটি';
  }

  @override
  String restorePreviewToAdd(String count) {
    return 'নতুন যোগ হবে: $countটি নথি';
  }

  @override
  String restorePreviewSkipped(String count) {
    return 'আগে থেকেই আছে (বাদ যাবে): $countটি নথি';
  }

  @override
  String restorePreviewDateRange(String start, String end) {
    return 'তারিখের সীমা: $start — $end';
  }

  @override
  String get restorePreviewDeletedReturnNotice =>
      'ব্যাকআপ নেওয়ার পর মুছে ফেলা কোনো লেখা থাকলে সেগুলো আবার ফিরে আসবে। আগে থেকে থাকা কোনো লেখা মুছবে বা বদলাবে না।';

  @override
  String get restorePreviewOpeningImport =>
      'খাতা ফাঁকা থাকায় শুরুর টাকা ও তারিখ ব্যাকআপ থেকে নেওয়া হবে।';

  @override
  String get restorePreviewOpeningKeep =>
      'আপনার বর্তমান শুরুর টাকা ও তারিখ অপরিবর্তিত থাকবে।';

  @override
  String get restoreDifferentAccountWarning =>
      'সতর্কতা: এই ব্যাকআপ ফাইলটি অন্য অ্যাকাউন্ট থেকে নেওয়া হয়েছে। নিশ্চিত হলেই কেবল এগিয়ে যান।';

  @override
  String restoreBlockedOpeningDateError(String openingDate) {
    return 'ব্যাকআপে আপনার খাতার শুরুর তারিখ ($openingDate)-এর আগের লেখা আছে, তাই এটি ফেরত আনা যাবে না।';
  }

  @override
  String get restoreConfirmButton => 'ফেরত আনুন';

  @override
  String get restoreNothingToAdd =>
      'এই ব্যাকআপের সব লেখা আগে থেকেই আপনার খাতায় আছে।';

  @override
  String restoreSuccessMessage(String count) {
    return '$countটি নথি নিরাপদভাবে ফেরত আনা হয়েছে';
  }

  @override
  String restoreProgressLabel(String done, String total) {
    return '$done / $total নথি সংরক্ষণ হচ্ছে...';
  }

  @override
  String get restoreErrInvalidFile =>
      'ফাইলটি সঠিক লাল খাতা ব্যাকআপ নয়। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get restoreErrTooLarge =>
      'ব্যাকআপ ফাইলটি অনেক বড় (সর্বোচ্চ ১০ মেগাবাইট)। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get restoreErrUnsupportedVersion =>
      'এই ব্যাকআপের সংস্করণ সমর্থিত নয়। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get restoreErrInvalidAmount =>
      'ব্যাকআপে ভুল টাকার অঙ্ক পাওয়া গেছে। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get restoreErrInvalidDate =>
      'ব্যাকআপে ভুল তারিখ পাওয়া গেছে। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get restoreErrBrokenReference =>
      'ব্যাকআপে বাকি ও খাতার লেখার যোগসূত্র ভেঙে গেছে। কোনো লেখা পরিবর্তন করা হয়নি।';

  @override
  String get bakiPoliteReminderButton => 'মনে করিয়ে দিন';

  @override
  String get bakiPoliteReminderTitle => 'মনে করিয়ে দিন';

  @override
  String bakiPoliteReminderTemplate(String name, String amount) {
    return '$name, কেমন আছেন? আমার হিসাবে আপনার কাছে $amount বাকি আছে। সুবিধামতো দিয়ে দিলে ভালো হয়। ধন্যবাদ।';
  }

  @override
  String get bakiPoliteReminderShareButton => 'শেয়ার করুন';

  @override
  String get bakiPoliteReminderCopied => 'মেসেজ কপি করা হয়েছে';

  @override
  String get bakiPoliteReminderEmptyError => 'শেয়ার করার আগে মেসেজ লিখুন';

  @override
  String get bakiPoliteReminderHelper =>
      'পাঠানোর আগে চাইলে মেসেজটি বদলে নিতে পারেন। এটি কোথাও সংরক্ষণ করা হবে না।';
}
