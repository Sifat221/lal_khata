import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_bn.dart';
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
/// import 'l10n/app_localizations.dart';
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
  static const List<Locale> supportedLocales = <Locale>[
    Locale('bn'),
    Locale('en'),
  ];

  /// No description provided for @appTitle.
  ///
  /// In bn, this message translates to:
  /// **'লাল খাতা'**
  String get appTitle;

  /// No description provided for @coverSubtitleEn.
  ///
  /// In bn, this message translates to:
  /// **'LAL KHATA'**
  String get coverSubtitleEn;

  /// No description provided for @coverTagline.
  ///
  /// In bn, this message translates to:
  /// **'আপনার হিসাব, আপনার খাতায়'**
  String get coverTagline;

  /// No description provided for @coverLabelName.
  ///
  /// In bn, this message translates to:
  /// **'নাম'**
  String get coverLabelName;

  /// No description provided for @coverLabelVolume.
  ///
  /// In bn, this message translates to:
  /// **'খণ্ড'**
  String get coverLabelVolume;

  /// No description provided for @coverLabelPage.
  ///
  /// In bn, this message translates to:
  /// **'পাতা'**
  String get coverLabelPage;

  /// No description provided for @coverDefaultName.
  ///
  /// In bn, this message translates to:
  /// **'রাফি'**
  String get coverDefaultName;

  /// No description provided for @coverOldBooks.
  ///
  /// In bn, this message translates to:
  /// **'পুরনো খাতা'**
  String get coverOldBooks;

  /// No description provided for @coverOpenTodayButton.
  ///
  /// In bn, this message translates to:
  /// **'আজকের পাতা খুলুন'**
  String get coverOpenTodayButton;

  /// No description provided for @coverAccountSheetTitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতার সেটিংস'**
  String get coverAccountSheetTitle;

  /// No description provided for @coverLanguageLabel.
  ///
  /// In bn, this message translates to:
  /// **'ভাষা'**
  String get coverLanguageLabel;

  /// No description provided for @coverLangBangla.
  ///
  /// In bn, this message translates to:
  /// **'বাংলা'**
  String get coverLangBangla;

  /// No description provided for @coverLangEnglish.
  ///
  /// In bn, this message translates to:
  /// **'English'**
  String get coverLangEnglish;

  /// No description provided for @coverSignOutButton.
  ///
  /// In bn, this message translates to:
  /// **'বেরিয়ে যান'**
  String get coverSignOutButton;

  /// No description provided for @coverLoadDemoTitle.
  ///
  /// In bn, this message translates to:
  /// **'ডেমো ডেটা লোড করবেন?'**
  String get coverLoadDemoTitle;

  /// No description provided for @coverLoadDemoBody.
  ///
  /// In bn, this message translates to:
  /// **'২১ ডিসেম্বর ২০২৬-এর নমুনা এন্ট্রি, বাকি এবং মাসিক যোগফল আপনার খাতায় লেখা হবে।'**
  String get coverLoadDemoBody;

  /// No description provided for @coverLoadDemoConfirm.
  ///
  /// In bn, this message translates to:
  /// **'ডেমো ডেটা লোড করুন'**
  String get coverLoadDemoConfirm;

  /// No description provided for @coverLoadDemoSuccess.
  ///
  /// In bn, this message translates to:
  /// **'ডেমো ডেটা লোড হয়েছে'**
  String get coverLoadDemoSuccess;

  /// No description provided for @welcomeTitle.
  ///
  /// In bn, this message translates to:
  /// **'স্বাগতম'**
  String get welcomeTitle;

  /// No description provided for @welcomeSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'আপনার নতুন লাল খাতা শুরু করুন'**
  String get welcomeSubtitle;

  /// No description provided for @welcomeNameLabel.
  ///
  /// In bn, this message translates to:
  /// **'আপনার নাম'**
  String get welcomeNameLabel;

  /// No description provided for @welcomeNameHint.
  ///
  /// In bn, this message translates to:
  /// **'যেমন: রাফি'**
  String get welcomeNameHint;

  /// No description provided for @welcomeOpeningSection.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর ব্যালেন্স (ঐচ্ছিক)'**
  String get welcomeOpeningSection;

  /// No description provided for @welcomeOpeningCash.
  ///
  /// In bn, this message translates to:
  /// **'হাতে নগদ'**
  String get welcomeOpeningCash;

  /// No description provided for @welcomeOpeningBkash.
  ///
  /// In bn, this message translates to:
  /// **'বিকাশ'**
  String get welcomeOpeningBkash;

  /// No description provided for @welcomeOpeningCard.
  ///
  /// In bn, this message translates to:
  /// **'কার্ড'**
  String get welcomeOpeningCard;

  /// No description provided for @welcomeStartButton.
  ///
  /// In bn, this message translates to:
  /// **'খাতা শুরু করুন'**
  String get welcomeStartButton;

  /// No description provided for @navToday.
  ///
  /// In bn, this message translates to:
  /// **'আজ'**
  String get navToday;

  /// No description provided for @navBaki.
  ///
  /// In bn, this message translates to:
  /// **'বাকি'**
  String get navBaki;

  /// No description provided for @navMilan.
  ///
  /// In bn, this message translates to:
  /// **'মিলান'**
  String get navMilan;

  /// No description provided for @navKhata.
  ///
  /// In bn, this message translates to:
  /// **'খাতা'**
  String get navKhata;

  /// No description provided for @todaysPageTitle.
  ///
  /// In bn, this message translates to:
  /// **'আজকের পাতা'**
  String get todaysPageTitle;

  /// No description provided for @otherDayPageTitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতার পাতা'**
  String get otherDayPageTitle;

  /// No description provided for @pageBadge.
  ///
  /// In bn, this message translates to:
  /// **'পাতা {day}'**
  String pageBadge(String day);

  /// No description provided for @colNo.
  ///
  /// In bn, this message translates to:
  /// **'নং'**
  String get colNo;

  /// No description provided for @colDescription.
  ///
  /// In bn, this message translates to:
  /// **'বিবরণ'**
  String get colDescription;

  /// No description provided for @colJoma.
  ///
  /// In bn, this message translates to:
  /// **'জমা'**
  String get colJoma;

  /// No description provided for @colKhoroch.
  ///
  /// In bn, this message translates to:
  /// **'খরচ'**
  String get colKhoroch;

  /// No description provided for @carryForwardLabel.
  ///
  /// In bn, this message translates to:
  /// **'পূর্বের জের'**
  String get carryForwardLabel;

  /// No description provided for @todaysTotalLabel.
  ///
  /// In bn, this message translates to:
  /// **'আজকের যোগফল'**
  String get todaysTotalLabel;

  /// No description provided for @daysTotalLabel.
  ///
  /// In bn, this message translates to:
  /// **'দিনের যোগফল'**
  String get daysTotalLabel;

  /// No description provided for @nextPageCarryLabel.
  ///
  /// In bn, this message translates to:
  /// **'পরের পাতায় জের'**
  String get nextPageCarryLabel;

  /// No description provided for @writeFabLabel.
  ///
  /// In bn, this message translates to:
  /// **'লিখুন'**
  String get writeFabLabel;

  /// No description provided for @entryDeleted.
  ///
  /// In bn, this message translates to:
  /// **'লেখা মুছে ফেলা হয়েছে'**
  String get entryDeleted;

  /// No description provided for @undo.
  ///
  /// In bn, this message translates to:
  /// **'ফিরিয়ে আনুন'**
  String get undo;

  /// No description provided for @deleteAction.
  ///
  /// In bn, this message translates to:
  /// **'মুছুন'**
  String get deleteAction;

  /// No description provided for @pageEmptyTitle.
  ///
  /// In bn, this message translates to:
  /// **'এই পাতায় এখনো কোনো লেখা নেই'**
  String get pageEmptyTitle;

  /// No description provided for @pageEmptySubtitle.
  ///
  /// In bn, this message translates to:
  /// **'নিচের \"লিখুন\" বোতামে চাপ দিয়ে প্রথম হিসাব লিখুন'**
  String get pageEmptySubtitle;

  /// No description provided for @pageTomorrowLimit.
  ///
  /// In bn, this message translates to:
  /// **'আগামীকালের পরের পাতা এখনো খোলা হয়নি'**
  String get pageTomorrowLimit;

  /// No description provided for @retryButton.
  ///
  /// In bn, this message translates to:
  /// **'আবার চেষ্টা করুন'**
  String get retryButton;

  /// No description provided for @newEntryTitle.
  ///
  /// In bn, this message translates to:
  /// **'নতুন লেখা'**
  String get newEntryTitle;

  /// No description provided for @editEntryTitle.
  ///
  /// In bn, this message translates to:
  /// **'লেখা সম্পাদনা'**
  String get editEntryTitle;

  /// No description provided for @writeSubtitleToday.
  ///
  /// In bn, this message translates to:
  /// **'পাতা {day} · আজ'**
  String writeSubtitleToday(String day);

  /// No description provided for @writeSubtitleDate.
  ///
  /// In bn, this message translates to:
  /// **'পাতা {day} · {dateLabel}'**
  String writeSubtitleDate(String day, String dateLabel);

  /// No description provided for @typeJoma.
  ///
  /// In bn, this message translates to:
  /// **'জমা'**
  String get typeJoma;

  /// No description provided for @typeKhoroch.
  ///
  /// In bn, this message translates to:
  /// **'খরচ'**
  String get typeKhoroch;

  /// No description provided for @descriptionLabel.
  ///
  /// In bn, this message translates to:
  /// **'বিবরণ'**
  String get descriptionLabel;

  /// No description provided for @descriptionHint.
  ///
  /// In bn, this message translates to:
  /// **'যেমন: দুপুরের খাবার'**
  String get descriptionHint;

  /// No description provided for @amountLabel.
  ///
  /// In bn, this message translates to:
  /// **'টাকার অঙ্ক'**
  String get amountLabel;

  /// No description provided for @catFood.
  ///
  /// In bn, this message translates to:
  /// **'খাবার'**
  String get catFood;

  /// No description provided for @catTransport.
  ///
  /// In bn, this message translates to:
  /// **'যাতায়াত'**
  String get catTransport;

  /// No description provided for @catBill.
  ///
  /// In bn, this message translates to:
  /// **'বিল'**
  String get catBill;

  /// No description provided for @catEducation.
  ///
  /// In bn, this message translates to:
  /// **'পড়াশোনা'**
  String get catEducation;

  /// No description provided for @catBazar.
  ///
  /// In bn, this message translates to:
  /// **'বাজার'**
  String get catBazar;

  /// No description provided for @catMedicine.
  ///
  /// In bn, this message translates to:
  /// **'ঔষধ'**
  String get catMedicine;

  /// No description provided for @catOther.
  ///
  /// In bn, this message translates to:
  /// **'অন্যান্য'**
  String get catOther;

  /// No description provided for @sourceCash.
  ///
  /// In bn, this message translates to:
  /// **'হাতে নগদ'**
  String get sourceCash;

  /// No description provided for @sourceBkash.
  ///
  /// In bn, this message translates to:
  /// **'বিকাশ'**
  String get sourceBkash;

  /// No description provided for @sourceCard.
  ///
  /// In bn, this message translates to:
  /// **'কার্ড'**
  String get sourceCard;

  /// No description provided for @writeFooterNote.
  ///
  /// In bn, this message translates to:
  /// **'পাতা {day}-এ লেখা হবে · {dateText}'**
  String writeFooterNote(String day, String dateText);

  /// No description provided for @writeSubmitButton.
  ///
  /// In bn, this message translates to:
  /// **'খাতায় লিখুন'**
  String get writeSubmitButton;

  /// No description provided for @writeSaveChangesButton.
  ///
  /// In bn, this message translates to:
  /// **'সংরক্ষণ করুন'**
  String get writeSaveChangesButton;

  /// No description provided for @writeDeleteConfirmTitle.
  ///
  /// In bn, this message translates to:
  /// **'লেখাটি মুছে ফেলবেন?'**
  String get writeDeleteConfirmTitle;

  /// No description provided for @writeDeleteConfirmBody.
  ///
  /// In bn, this message translates to:
  /// **'এই লেখাটি খাতা থেকে মুছে যাবে এবং যোগফল নতুন করে হিসাব হবে।'**
  String get writeDeleteConfirmBody;

  /// No description provided for @writeDeleteConfirmAction.
  ///
  /// In bn, this message translates to:
  /// **'মুছে ফেলুন'**
  String get writeDeleteConfirmAction;

  /// No description provided for @writeChangeDateTooltip.
  ///
  /// In bn, this message translates to:
  /// **'তারিখ বদলান'**
  String get writeChangeDateTooltip;

  /// No description provided for @errorEnterDescription.
  ///
  /// In bn, this message translates to:
  /// **'বিবরণ লিখুন'**
  String get errorEnterDescription;

  /// No description provided for @errorEnterAmount.
  ///
  /// In bn, this message translates to:
  /// **'টাকার অঙ্ক লিখুন'**
  String get errorEnterAmount;

  /// No description provided for @bakiTitle.
  ///
  /// In bn, this message translates to:
  /// **'বাকির খাতা'**
  String get bakiTitle;

  /// No description provided for @bakiSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'পাবো আর দেবো, এক জায়গায়'**
  String get bakiSubtitle;

  /// No description provided for @bakiTotalPabo.
  ///
  /// In bn, this message translates to:
  /// **'মোট পাবো'**
  String get bakiTotalPabo;

  /// No description provided for @bakiTotalDebo.
  ///
  /// In bn, this message translates to:
  /// **'মোট দেবো'**
  String get bakiTotalDebo;

  /// No description provided for @bakiNetMoreReceive.
  ///
  /// In bn, this message translates to:
  /// **'নিট: {amount} টাকা বেশি পাবেন'**
  String bakiNetMoreReceive(String amount);

  /// No description provided for @bakiNetMorePay.
  ///
  /// In bn, this message translates to:
  /// **'নিট: {amount} টাকা বেশি দেবেন'**
  String bakiNetMorePay(String amount);

  /// No description provided for @bakiNetBalanced.
  ///
  /// In bn, this message translates to:
  /// **'নিট: সব হিসাব সমান'**
  String get bakiNetBalanced;

  /// No description provided for @bakiFilterAll.
  ///
  /// In bn, this message translates to:
  /// **'সবাই'**
  String get bakiFilterAll;

  /// No description provided for @bakiFilterPabo.
  ///
  /// In bn, this message translates to:
  /// **'পাবো'**
  String get bakiFilterPabo;

  /// No description provided for @bakiFilterDebo.
  ///
  /// In bn, this message translates to:
  /// **'দেবো'**
  String get bakiFilterDebo;

  /// No description provided for @bakiTagPabo.
  ///
  /// In bn, this message translates to:
  /// **'পাবো'**
  String get bakiTagPabo;

  /// No description provided for @bakiTagDebo.
  ///
  /// In bn, this message translates to:
  /// **'দেবো'**
  String get bakiTagDebo;

  /// No description provided for @bakiDaysAgo.
  ///
  /// In bn, this message translates to:
  /// **'{days} দিন ধরে'**
  String bakiDaysAgo(String days);

  /// No description provided for @bakiOngoing.
  ///
  /// In bn, this message translates to:
  /// **'এখনও চলছে'**
  String get bakiOngoing;

  /// No description provided for @bakiSendReminder.
  ///
  /// In bn, this message translates to:
  /// **'তাগাদা পাঠান'**
  String get bakiSendReminder;

  /// No description provided for @bakiNoPhoneTooltip.
  ///
  /// In bn, this message translates to:
  /// **'তাগাদা পাঠাতে ফোন নম্বর যোগ করুন'**
  String get bakiNoPhoneTooltip;

  /// No description provided for @bakiMoneyReceived.
  ///
  /// In bn, this message translates to:
  /// **'টাকা পেলাম'**
  String get bakiMoneyReceived;

  /// No description provided for @bakiMoneyPaid.
  ///
  /// In bn, this message translates to:
  /// **'শোধ করলাম'**
  String get bakiMoneyPaid;

  /// No description provided for @bakiAddMore.
  ///
  /// In bn, this message translates to:
  /// **'আরও বাকি'**
  String get bakiAddMore;

  /// No description provided for @bakiAddMoreTitle.
  ///
  /// In bn, this message translates to:
  /// **'{name} · আরও বাকি'**
  String bakiAddMoreTitle(String name);

  /// No description provided for @bakiReminderSmsBody.
  ///
  /// In bn, this message translates to:
  /// **'আসসালামু আলাইকুম {name}, লাল খাতার হিসাব অনুযায়ী আপনার কাছে ৳ {amount} বাকি আছে। সুবিধামতো পরিশোধ করলে কৃতজ্ঞ থাকব।'**
  String bakiReminderSmsBody(String name, String amount);

  /// No description provided for @bakiSmsError.
  ///
  /// In bn, this message translates to:
  /// **'SMS অ্যাপ খোলা যায়নি'**
  String get bakiSmsError;

  /// No description provided for @bakiEmptyState.
  ///
  /// In bn, this message translates to:
  /// **'এখনো কোনো বাকি লেখা হয়নি'**
  String get bakiEmptyState;

  /// No description provided for @bakiAddTitle.
  ///
  /// In bn, this message translates to:
  /// **'নতুন বাকি যোগ করুন'**
  String get bakiAddTitle;

  /// No description provided for @bakiEditPersonTitle.
  ///
  /// In bn, this message translates to:
  /// **'তথ্য সম্পাদনা'**
  String get bakiEditPersonTitle;

  /// No description provided for @bakiPersonNameLabel.
  ///
  /// In bn, this message translates to:
  /// **'ব্যক্তি বা দোকানের নাম'**
  String get bakiPersonNameLabel;

  /// No description provided for @bakiPersonNameHint.
  ///
  /// In bn, this message translates to:
  /// **'যেমন: তানভীর ভাই'**
  String get bakiPersonNameHint;

  /// No description provided for @bakiPhoneLabel.
  ///
  /// In bn, this message translates to:
  /// **'ফোন নম্বর (ঐচ্ছিক)'**
  String get bakiPhoneLabel;

  /// No description provided for @bakiPhoneHint.
  ///
  /// In bn, this message translates to:
  /// **'01XXXXXXXXX'**
  String get bakiPhoneHint;

  /// No description provided for @bakiNoteLabel.
  ///
  /// In bn, this message translates to:
  /// **'বিবরণ'**
  String get bakiNoteLabel;

  /// No description provided for @bakiNoteHint.
  ///
  /// In bn, this message translates to:
  /// **'যেমন: মেসের বাজার'**
  String get bakiNoteHint;

  /// No description provided for @bakiDirectionLabel.
  ///
  /// In bn, this message translates to:
  /// **'ধরন'**
  String get bakiDirectionLabel;

  /// No description provided for @bakiSaveButton.
  ///
  /// In bn, this message translates to:
  /// **'সংরক্ষণ করুন'**
  String get bakiSaveButton;

  /// No description provided for @bakiCancelButton.
  ///
  /// In bn, this message translates to:
  /// **'বাতিল'**
  String get bakiCancelButton;

  /// No description provided for @bakiSettleTitle.
  ///
  /// In bn, this message translates to:
  /// **'বাকি পরিশোধ'**
  String get bakiSettleTitle;

  /// No description provided for @bakiSettlePromptPabo.
  ///
  /// In bn, this message translates to:
  /// **'{name}-এর কাছ থেকে কত টাকা পেলেন?'**
  String bakiSettlePromptPabo(String name);

  /// No description provided for @bakiSettlePromptDebo.
  ///
  /// In bn, this message translates to:
  /// **'{name}-কে কত টাকা শোধ করলেন?'**
  String bakiSettlePromptDebo(String name);

  /// No description provided for @bakiSettleFullButton.
  ///
  /// In bn, this message translates to:
  /// **'সব টাকা মিটিয়ে দিন'**
  String get bakiSettleFullButton;

  /// No description provided for @bakiOverpayError.
  ///
  /// In bn, this message translates to:
  /// **'বাকির চেয়ে বেশি লেখা যাবে না'**
  String get bakiOverpayError;

  /// No description provided for @bakiSettleConfirm.
  ///
  /// In bn, this message translates to:
  /// **'নিশ্চিত করুন'**
  String get bakiSettleConfirm;

  /// No description provided for @bakiSettleAlsoRecordLedger.
  ///
  /// In bn, this message translates to:
  /// **'আজকের খাতাতেও লিখুন'**
  String get bakiSettleAlsoRecordLedger;

  /// No description provided for @bakiSettleEntryDescPabo.
  ///
  /// In bn, this message translates to:
  /// **'বাকি আদায় · {name}'**
  String bakiSettleEntryDescPabo(String name);

  /// No description provided for @bakiSettleEntryDescDebo.
  ///
  /// In bn, this message translates to:
  /// **'বাকি শোধ · {name}'**
  String bakiSettleEntryDescDebo(String name);

  /// No description provided for @bakiSettleDefaultNotePabo.
  ///
  /// In bn, this message translates to:
  /// **'টাকা পেলাম'**
  String get bakiSettleDefaultNotePabo;

  /// No description provided for @bakiSettleDefaultNoteDebo.
  ///
  /// In bn, this message translates to:
  /// **'শোধ করলাম'**
  String get bakiSettleDefaultNoteDebo;

  /// No description provided for @bakiMenuEdit.
  ///
  /// In bn, this message translates to:
  /// **'সম্পাদনা'**
  String get bakiMenuEdit;

  /// No description provided for @bakiMenuArchive.
  ///
  /// In bn, this message translates to:
  /// **'আর্কাইভ করুন'**
  String get bakiMenuArchive;

  /// No description provided for @bakiMenuDelete.
  ///
  /// In bn, this message translates to:
  /// **'মুছে ফেলুন'**
  String get bakiMenuDelete;

  /// No description provided for @bakiDeleteConfirmTitle.
  ///
  /// In bn, this message translates to:
  /// **'{name}-কে মুছে ফেলবেন?'**
  String bakiDeleteConfirmTitle(String name);

  /// No description provided for @bakiDeleteConfirmBody.
  ///
  /// In bn, this message translates to:
  /// **'এই ব্যক্তির সব বাকির হিসাব স্থায়ীভাবে মুছে যাবে।'**
  String get bakiDeleteConfirmBody;

  /// No description provided for @bakiArchivedMessage.
  ///
  /// In bn, this message translates to:
  /// **'{name}-কে আর্কাইভ করা হয়েছে'**
  String bakiArchivedMessage(String name);

  /// No description provided for @milanTitle.
  ///
  /// In bn, this message translates to:
  /// **'হিসাব মিলান'**
  String get milanTitle;

  /// No description provided for @milanSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'{monthYear} · হাতে নগদ'**
  String milanSubtitle(String monthYear);

  /// No description provided for @milanBookCashLabel.
  ///
  /// In bn, this message translates to:
  /// **'খাতায় আছে'**
  String get milanBookCashLabel;

  /// No description provided for @milanCountedCashLabel.
  ///
  /// In bn, this message translates to:
  /// **'আপনি গুনলেন'**
  String get milanCountedCashLabel;

  /// No description provided for @milanColNote.
  ///
  /// In bn, this message translates to:
  /// **'নোট'**
  String get milanColNote;

  /// No description provided for @milanColCount.
  ///
  /// In bn, this message translates to:
  /// **'সংখ্যা'**
  String get milanColCount;

  /// No description provided for @milanColTotal.
  ///
  /// In bn, this message translates to:
  /// **'মোট'**
  String get milanColTotal;

  /// No description provided for @milanTotalCounted.
  ///
  /// In bn, this message translates to:
  /// **'মোট গুনলাম'**
  String get milanTotalCounted;

  /// No description provided for @milanNotesCount.
  ///
  /// In bn, this message translates to:
  /// **'{count}টি নোট'**
  String milanNotesCount(String count);

  /// No description provided for @milanShortfallTitle.
  ///
  /// In bn, this message translates to:
  /// **'৳ {amount} কম পাওয়া গেছে'**
  String milanShortfallTitle(String amount);

  /// No description provided for @milanShortfallSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'কোনো খরচ লিখতে ভুলে গেছেন?'**
  String get milanShortfallSubtitle;

  /// No description provided for @milanShortfallButton.
  ///
  /// In bn, this message translates to:
  /// **'অজানা খরচ হিসেবে লিখুন'**
  String get milanShortfallButton;

  /// No description provided for @milanUnknownExpenseDesc.
  ///
  /// In bn, this message translates to:
  /// **'অজানা খরচ'**
  String get milanUnknownExpenseDesc;

  /// No description provided for @milanSurplusTitle.
  ///
  /// In bn, this message translates to:
  /// **'৳ {amount} বেশি পাওয়া গেছে'**
  String milanSurplusTitle(String amount);

  /// No description provided for @milanSurplusSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'কোনো জমা লিখতে ভুলে গেছেন?'**
  String get milanSurplusSubtitle;

  /// No description provided for @milanSurplusButton.
  ///
  /// In bn, this message translates to:
  /// **'অজানা জমা হিসেবে লিখুন'**
  String get milanSurplusButton;

  /// No description provided for @milanUnknownIncomeDesc.
  ///
  /// In bn, this message translates to:
  /// **'অজানা জমা'**
  String get milanUnknownIncomeDesc;

  /// No description provided for @milanMatchedTitle.
  ///
  /// In bn, this message translates to:
  /// **'হিসাব মিলেছে'**
  String get milanMatchedTitle;

  /// No description provided for @milanMatchedSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতা আর হাতে নগদ একদম ঠিক আছে'**
  String get milanMatchedSubtitle;

  /// No description provided for @milanSealButton.
  ///
  /// In bn, this message translates to:
  /// **'সিল দিন'**
  String get milanSealButton;

  /// No description provided for @milanSealedButton.
  ///
  /// In bn, this message translates to:
  /// **'সিল দেওয়া হয়েছে'**
  String get milanSealedButton;

  /// No description provided for @milanSealPlaceholder.
  ///
  /// In bn, this message translates to:
  /// **'মিললে\nসিল'**
  String get milanSealPlaceholder;

  /// No description provided for @milanSealMatched.
  ///
  /// In bn, this message translates to:
  /// **'হিসাব\nমিলেছে'**
  String get milanSealMatched;

  /// No description provided for @milanSealDoneMessage.
  ///
  /// In bn, this message translates to:
  /// **'আজকের হিসাবে সিল দেওয়া হয়েছে'**
  String get milanSealDoneMessage;

  /// No description provided for @authSignInTitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতায় প্রবেশ করুন'**
  String get authSignInTitle;

  /// No description provided for @authSignUpTitle.
  ///
  /// In bn, this message translates to:
  /// **'নতুন খাতা খুলুন'**
  String get authSignUpTitle;

  /// No description provided for @authNameLabel.
  ///
  /// In bn, this message translates to:
  /// **'আপনার নাম'**
  String get authNameLabel;

  /// No description provided for @authEmailLabel.
  ///
  /// In bn, this message translates to:
  /// **'ইমেইল'**
  String get authEmailLabel;

  /// No description provided for @authPasswordLabel.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ড'**
  String get authPasswordLabel;

  /// No description provided for @authForgotPassword.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ড ভুলে গেছেন?'**
  String get authForgotPassword;

  /// No description provided for @authResetTitle.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ড রিসেট করুন'**
  String get authResetTitle;

  /// No description provided for @authResetSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'আপনার ইমেইল লিখুন, রিসেট লিংক পাঠানো হবে।'**
  String get authResetSubtitle;

  /// No description provided for @authResetSendButton.
  ///
  /// In bn, this message translates to:
  /// **'লিংক পাঠান'**
  String get authResetSendButton;

  /// No description provided for @authResetSentMessage.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ড রিসেট লিংক আপনার ইমেইলে পাঠানো হয়েছে'**
  String get authResetSentMessage;

  /// No description provided for @authSignInButton.
  ///
  /// In bn, this message translates to:
  /// **'প্রবেশ করুন'**
  String get authSignInButton;

  /// No description provided for @authSignUpButton.
  ///
  /// In bn, this message translates to:
  /// **'নতুন খাতা খুলুন'**
  String get authSignUpButton;

  /// No description provided for @authGoogleButton.
  ///
  /// In bn, this message translates to:
  /// **'গুগল দিয়ে প্রবেশ করুন'**
  String get authGoogleButton;

  /// No description provided for @authSwitchToSignUp.
  ///
  /// In bn, this message translates to:
  /// **'নতুন ব্যবহারকারী? নতুন খাতা খুলুন'**
  String get authSwitchToSignUp;

  /// No description provided for @authSwitchToSignIn.
  ///
  /// In bn, this message translates to:
  /// **'আগে থেকেই অ্যাকাউন্ট আছে? প্রবেশ করুন'**
  String get authSwitchToSignIn;

  /// No description provided for @authDemoButton.
  ///
  /// In bn, this message translates to:
  /// **'ডেমো খাতা খুলুন'**
  String get authDemoButton;

  /// No description provided for @authDemoNotice.
  ///
  /// In bn, this message translates to:
  /// **'Firebase এখনো কনফিগার করা হয়নি — ডিবাগ প্রিভিউতে ডেমো ডেটা দেখুন।'**
  String get authDemoNotice;

  /// No description provided for @authSignOut.
  ///
  /// In bn, this message translates to:
  /// **'বেরিয়ে যান'**
  String get authSignOut;

  /// No description provided for @authErrorInvalidEmail.
  ///
  /// In bn, this message translates to:
  /// **'ইমেইল ঠিকানাটি সঠিক নয়'**
  String get authErrorInvalidEmail;

  /// No description provided for @authErrorShortPassword.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ড কমপক্ষে ৬ অক্ষরের হতে হবে'**
  String get authErrorShortPassword;

  /// No description provided for @authErrorEnterName.
  ///
  /// In bn, this message translates to:
  /// **'আপনার নাম লিখুন'**
  String get authErrorEnterName;

  /// No description provided for @authErrorUserDisabled.
  ///
  /// In bn, this message translates to:
  /// **'এই অ্যাকাউন্টটি নিষ্ক্রিয় করা হয়েছে'**
  String get authErrorUserDisabled;

  /// No description provided for @authErrorUserNotFound.
  ///
  /// In bn, this message translates to:
  /// **'এই ইমেইলে কোনো খাতা পাওয়া যায়নি'**
  String get authErrorUserNotFound;

  /// No description provided for @authErrorWrongPassword.
  ///
  /// In bn, this message translates to:
  /// **'ইমেইল বা পাসওয়ার্ড ভুল হয়েছে'**
  String get authErrorWrongPassword;

  /// No description provided for @authErrorEmailInUse.
  ///
  /// In bn, this message translates to:
  /// **'এই ইমেইল দিয়ে আগেই খাতা খোলা আছে'**
  String get authErrorEmailInUse;

  /// No description provided for @authErrorWeakPassword.
  ///
  /// In bn, this message translates to:
  /// **'পাসওয়ার্ডটি খুবই দুর্বল — কমপক্ষে ৬ অক্ষর দিন'**
  String get authErrorWeakPassword;

  /// No description provided for @authErrorTooManyRequests.
  ///
  /// In bn, this message translates to:
  /// **'অনেকবার চেষ্টা করা হয়েছে, কিছুক্ষণ পরে আবার চেষ্টা করুন'**
  String get authErrorTooManyRequests;

  /// No description provided for @authErrorNetwork.
  ///
  /// In bn, this message translates to:
  /// **'ইন্টারনেট সংযোগ নেই, পরে আবার চেষ্টা করুন'**
  String get authErrorNetwork;

  /// No description provided for @authErrorOperationNotAllowed.
  ///
  /// In bn, this message translates to:
  /// **'এই লগইন পদ্ধতিটি চালু করা নেই'**
  String get authErrorOperationNotAllowed;

  /// No description provided for @authErrorDifferentCredential.
  ///
  /// In bn, this message translates to:
  /// **'এই ইমেইল অন্য লগইন পদ্ধতিতে যুক্ত আছে'**
  String get authErrorDifferentCredential;

  /// No description provided for @authErrorPopupBlocked.
  ///
  /// In bn, this message translates to:
  /// **'ব্রাউজার পপ-আপ ব্লক করেছে। পপ-আপ চালু করুন অথবা ইমেইল দিয়ে প্রবেশ করুন।'**
  String get authErrorPopupBlocked;

  /// No description provided for @authErrorGeneric.
  ///
  /// In bn, this message translates to:
  /// **'প্রবেশ করা যায়নি। আবার চেষ্টা করুন।'**
  String get authErrorGeneric;

  /// No description provided for @loadingLabel.
  ///
  /// In bn, this message translates to:
  /// **'লোড হচ্ছে...'**
  String get loadingLabel;

  /// No description provided for @genericError.
  ///
  /// In bn, this message translates to:
  /// **'কিছু একটা সমস্যা হয়েছে'**
  String get genericError;

  /// No description provided for @backTooltip.
  ///
  /// In bn, this message translates to:
  /// **'ফিরে যান'**
  String get backTooltip;

  /// No description provided for @closeTooltip.
  ///
  /// In bn, this message translates to:
  /// **'বন্ধ করুন'**
  String get closeTooltip;

  /// No description provided for @addBakiTooltip.
  ///
  /// In bn, this message translates to:
  /// **'নতুন বাকি যোগ করুন'**
  String get addBakiTooltip;

  /// No description provided for @decreaseNoteTooltip.
  ///
  /// In bn, this message translates to:
  /// **'নোট কমান'**
  String get decreaseNoteTooltip;

  /// No description provided for @increaseNoteTooltip.
  ///
  /// In bn, this message translates to:
  /// **'নোট বাড়ান'**
  String get increaseNoteTooltip;

  /// No description provided for @backspaceTooltip.
  ///
  /// In bn, this message translates to:
  /// **'মুছুন'**
  String get backspaceTooltip;

  /// No description provided for @semanticsEntryRow.
  ///
  /// In bn, this message translates to:
  /// **'{description}, {type}, {amount} টাকা'**
  String semanticsEntryRow(String description, String type, String amount);

  /// No description provided for @semanticsCoverNameTap.
  ///
  /// In bn, this message translates to:
  /// **'খাতার নাম {name}, ভাষা ও লগ আউট সেটিংস খুলতে ট্যাপ করুন'**
  String semanticsCoverNameTap(String name);

  /// No description provided for @writeSaveError.
  ///
  /// In bn, this message translates to:
  /// **'সংরক্ষণ করা যায়নি। আবার চেষ্টা করুন।'**
  String get writeSaveError;

  /// No description provided for @monthSummaryTitle.
  ///
  /// In bn, this message translates to:
  /// **'খণ্ডের যোগফল'**
  String get monthSummaryTitle;

  /// No description provided for @monthSummaryOpeningCarry.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর জের'**
  String get monthSummaryOpeningCarry;

  /// No description provided for @monthSummaryTotalJoma.
  ///
  /// In bn, this message translates to:
  /// **'মোট জমা'**
  String get monthSummaryTotalJoma;

  /// No description provided for @monthSummaryTotalKhoroch.
  ///
  /// In bn, this message translates to:
  /// **'মোট খরচ'**
  String get monthSummaryTotalKhoroch;

  /// No description provided for @monthSummaryClosingCarry.
  ///
  /// In bn, this message translates to:
  /// **'শেষ জের'**
  String get monthSummaryClosingCarry;

  /// No description provided for @monthSummaryCategoriesHeading.
  ///
  /// In bn, this message translates to:
  /// **'খরচের খাত'**
  String get monthSummaryCategoriesHeading;

  /// No description provided for @monthSummaryColCategory.
  ///
  /// In bn, this message translates to:
  /// **'খাত'**
  String get monthSummaryColCategory;

  /// No description provided for @monthSummaryColCount.
  ///
  /// In bn, this message translates to:
  /// **'সংখ্যা'**
  String get monthSummaryColCount;

  /// No description provided for @monthSummaryColTotal.
  ///
  /// In bn, this message translates to:
  /// **'মোট'**
  String get monthSummaryColTotal;

  /// No description provided for @monthSummaryColShare.
  ///
  /// In bn, this message translates to:
  /// **'ভাগ'**
  String get monthSummaryColShare;

  /// No description provided for @monthSummaryTotalRow.
  ///
  /// In bn, this message translates to:
  /// **'মোট'**
  String get monthSummaryTotalRow;

  /// No description provided for @monthSummarySourcesHeading.
  ///
  /// In bn, this message translates to:
  /// **'কোথায় কত'**
  String get monthSummarySourcesHeading;

  /// No description provided for @monthSummaryColSource.
  ///
  /// In bn, this message translates to:
  /// **'মাধ্যম'**
  String get monthSummaryColSource;

  /// No description provided for @monthSummaryOpenFirstPage.
  ///
  /// In bn, this message translates to:
  /// **'প্রথম পাতা খুলুন'**
  String get monthSummaryOpenFirstPage;

  /// No description provided for @monthSummaryEmpty.
  ///
  /// In bn, this message translates to:
  /// **'এই খণ্ডে এখনও কিছু লেখা হয়নি'**
  String get monthSummaryEmpty;

  /// No description provided for @monthSummaryPrevTooltip.
  ///
  /// In bn, this message translates to:
  /// **'আগের খণ্ড'**
  String get monthSummaryPrevTooltip;

  /// No description provided for @monthSummaryNextTooltip.
  ///
  /// In bn, this message translates to:
  /// **'পরের খণ্ড'**
  String get monthSummaryNextTooltip;

  /// No description provided for @dateJumpTitle.
  ///
  /// In bn, this message translates to:
  /// **'তারিখে যান'**
  String get dateJumpTitle;

  /// No description provided for @dateJumpSearchHint.
  ///
  /// In bn, this message translates to:
  /// **'লেখা খুঁজুন'**
  String get dateJumpSearchHint;

  /// No description provided for @dateJumpToday.
  ///
  /// In bn, this message translates to:
  /// **'আজ'**
  String get dateJumpToday;

  /// No description provided for @dateJumpNoResults.
  ///
  /// In bn, this message translates to:
  /// **'কিছু পাওয়া যায়নি'**
  String get dateJumpNoResults;

  /// No description provided for @dateJumpPrevMonthTooltip.
  ///
  /// In bn, this message translates to:
  /// **'আগের মাস'**
  String get dateJumpPrevMonthTooltip;

  /// No description provided for @dateJumpNextMonthTooltip.
  ///
  /// In bn, this message translates to:
  /// **'পরের মাস'**
  String get dateJumpNextMonthTooltip;

  /// No description provided for @settingsSectionSecurity.
  ///
  /// In bn, this message translates to:
  /// **'নিরাপত্তা'**
  String get settingsSectionSecurity;

  /// No description provided for @settingsSectionOpening.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর টাকা'**
  String get settingsSectionOpening;

  /// No description provided for @settingsSectionAccount.
  ///
  /// In bn, this message translates to:
  /// **'অ্যাকাউন্ট'**
  String get settingsSectionAccount;

  /// No description provided for @appLockTitle.
  ///
  /// In bn, this message translates to:
  /// **'অ্যাপ লক'**
  String get appLockTitle;

  /// No description provided for @appLockHelperEnabled.
  ///
  /// In bn, this message translates to:
  /// **'ফোনের স্ক্রিন লক দিয়ে খাতা খুলতে হবে'**
  String get appLockHelperEnabled;

  /// No description provided for @appLockHelperUnavailable.
  ///
  /// In bn, this message translates to:
  /// **'আগে ফোনে স্ক্রিন লক চালু করুন'**
  String get appLockHelperUnavailable;

  /// No description provided for @appLockLockedText.
  ///
  /// In bn, this message translates to:
  /// **'খাতা বন্ধ আছে'**
  String get appLockLockedText;

  /// No description provided for @appLockUnlockButton.
  ///
  /// In bn, this message translates to:
  /// **'খুলুন'**
  String get appLockUnlockButton;

  /// No description provided for @appLockAuthReason.
  ///
  /// In bn, this message translates to:
  /// **'খাতা খুলতে আপনার পরিচয় দিন'**
  String get appLockAuthReason;

  /// No description provided for @appLockAuthFailed.
  ///
  /// In bn, this message translates to:
  /// **'খোলা যায়নি। আবার চেষ্টা করুন।'**
  String get appLockAuthFailed;

  /// No description provided for @openingEditTitle.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর টাকা'**
  String get openingEditTitle;

  /// No description provided for @openingEditSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'হাতে নগদ, বিকাশ ও কার্ডের শুরুর পরিমাণ বদলান'**
  String get openingEditSubtitle;

  /// No description provided for @openingEditWarning.
  ///
  /// In bn, this message translates to:
  /// **'এতে সব পাতার জের বদলে যাবে।'**
  String get openingEditWarning;

  /// No description provided for @openingEditSaved.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর টাকা সংরক্ষণ করা হয়েছে'**
  String get openingEditSaved;

  /// No description provided for @deleteAccountTitle.
  ///
  /// In bn, this message translates to:
  /// **'অ্যাকাউন্ট মুছে ফেলুন'**
  String get deleteAccountTitle;

  /// No description provided for @deleteAccountConfirmBody.
  ///
  /// In bn, this message translates to:
  /// **'সব লেখা চিরতরে মুছে যাবে। এটা ফেরানো যাবে না।'**
  String get deleteAccountConfirmBody;

  /// No description provided for @deleteAccountRequiresRecentLogin.
  ///
  /// In bn, this message translates to:
  /// **'আবার ঢুকে চেষ্টা করুন'**
  String get deleteAccountRequiresRecentLogin;

  /// No description provided for @reminderTitle.
  ///
  /// In bn, this message translates to:
  /// **'রোজ মনে করিয়ে দিন'**
  String get reminderTitle;

  /// No description provided for @reminderTimeLabel.
  ///
  /// In bn, this message translates to:
  /// **'সময়'**
  String get reminderTimeLabel;

  /// No description provided for @reminderNotificationBody.
  ///
  /// In bn, this message translates to:
  /// **'আজকের খরচ লিখেছেন?'**
  String get reminderNotificationBody;

  /// No description provided for @reminderChannelName.
  ///
  /// In bn, this message translates to:
  /// **'দৈনিক হিসাব মনে করানো'**
  String get reminderChannelName;

  /// No description provided for @reminderChannelDesc.
  ///
  /// In bn, this message translates to:
  /// **'প্রতিদিন লাল খাতায় খরচ লেখার স্মারক'**
  String get reminderChannelDesc;

  /// No description provided for @reminderPermissionDenied.
  ///
  /// In bn, this message translates to:
  /// **'নোটিফিকেশন অনুমতি দেওয়া হয়নি'**
  String get reminderPermissionDenied;

  /// No description provided for @bakiSettledLabel.
  ///
  /// In bn, this message translates to:
  /// **'পরিশোধিত'**
  String get bakiSettledLabel;

  /// No description provided for @monthSummaryMilanHeading.
  ///
  /// In bn, this message translates to:
  /// **'হিসাব মিলান'**
  String get monthSummaryMilanHeading;

  /// No description provided for @monthSummarySealedDays.
  ///
  /// In bn, this message translates to:
  /// **'সিল দেওয়া দিন'**
  String get monthSummarySealedDays;

  /// No description provided for @monthSummaryUnknownExpense.
  ///
  /// In bn, this message translates to:
  /// **'অজানা খরচ'**
  String get monthSummaryUnknownExpense;

  /// No description provided for @monthSummaryUnknownIncome.
  ///
  /// In bn, this message translates to:
  /// **'অজানা জমা'**
  String get monthSummaryUnknownIncome;

  /// No description provided for @milanStreakBanner.
  ///
  /// In bn, this message translates to:
  /// **'টানা {days} দিন সিল দিয়েছেন'**
  String milanStreakBanner(String days);

  /// No description provided for @semanticsDaySealed.
  ///
  /// In bn, this message translates to:
  /// **'{date}, সিল দেওয়া হয়েছে'**
  String semanticsDaySealed(String date);

  /// No description provided for @semanticsDayUnsealed.
  ///
  /// In bn, this message translates to:
  /// **'{date}, সিল দেওয়া হয়নি'**
  String semanticsDayUnsealed(String date);

  /// No description provided for @semanticsDayFuture.
  ///
  /// In bn, this message translates to:
  /// **'{date}, আগামী দিন'**
  String semanticsDayFuture(String date);

  /// No description provided for @bazarListTitle.
  ///
  /// In bn, this message translates to:
  /// **'বাজারের ফর্দ'**
  String get bazarListTitle;

  /// No description provided for @bazarListSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'কী কিনবেন, লিখে রাখুন'**
  String get bazarListSubtitle;

  /// No description provided for @bazarListCheckedSemantics.
  ///
  /// In bn, this message translates to:
  /// **'কেনা হয়েছে'**
  String get bazarListCheckedSemantics;

  /// No description provided for @bazarListItemHint.
  ///
  /// In bn, this message translates to:
  /// **'জিনিসের নাম'**
  String get bazarListItemHint;

  /// No description provided for @bazarListEstimateHint.
  ///
  /// In bn, this message translates to:
  /// **'আনুমানিক দাম (ঐচ্ছিক)'**
  String get bazarListEstimateHint;

  /// No description provided for @bazarListAddButton.
  ///
  /// In bn, this message translates to:
  /// **'যোগ করুন'**
  String get bazarListAddButton;

  /// No description provided for @bazarListEstimatedTotal.
  ///
  /// In bn, this message translates to:
  /// **'আনুমানিক মোট {amount}'**
  String bazarListEstimatedTotal(String amount);

  /// No description provided for @bazarListFinishButton.
  ///
  /// In bn, this message translates to:
  /// **'বাজার শেষ, খাতায় লিখুন'**
  String get bazarListFinishButton;

  /// No description provided for @bazarListEmpty.
  ///
  /// In bn, this message translates to:
  /// **'ফর্দ ফাঁকা। কেনার জিনিস যোগ করুন।'**
  String get bazarListEmpty;

  /// No description provided for @bazarListErrorEnterName.
  ///
  /// In bn, this message translates to:
  /// **'জিনিসের নাম লিখুন'**
  String get bazarListErrorEnterName;

  /// No description provided for @smsPasteTitle.
  ///
  /// In bn, this message translates to:
  /// **'মেসেজ থেকে লিখুন'**
  String get smsPasteTitle;

  /// No description provided for @smsPasteHint.
  ///
  /// In bn, this message translates to:
  /// **'বিকাশের মেসেজ এখানে পেস্ট করুন'**
  String get smsPasteHint;

  /// No description provided for @smsPasteReadButton.
  ///
  /// In bn, this message translates to:
  /// **'পড়ুন'**
  String get smsPasteReadButton;

  /// No description provided for @smsPasteFillButton.
  ///
  /// In bn, this message translates to:
  /// **'ফর্মে নিন'**
  String get smsPasteFillButton;

  /// No description provided for @smsPasteNoAmount.
  ///
  /// In bn, this message translates to:
  /// **'মেসেজ থেকে টাকা পাওয়া যায়নি'**
  String get smsPasteNoAmount;

  /// No description provided for @smsPasteNumberLabel.
  ///
  /// In bn, this message translates to:
  /// **'নম্বর'**
  String get smsPasteNumberLabel;

  /// No description provided for @smsDescReceived.
  ///
  /// In bn, this message translates to:
  /// **'বিকাশ পেলাম'**
  String get smsDescReceived;

  /// No description provided for @smsDescSent.
  ///
  /// In bn, this message translates to:
  /// **'বিকাশ পাঠালাম'**
  String get smsDescSent;

  /// No description provided for @deleteAccountReauthTitle.
  ///
  /// In bn, this message translates to:
  /// **'পরিচয় নিশ্চিত করুন'**
  String get deleteAccountReauthTitle;

  /// No description provided for @deleteAccountReauthPasswordBody.
  ///
  /// In bn, this message translates to:
  /// **'অ্যাকাউন্ট মুছে ফেলার আগে আপনার পাসওয়ার্ড দিন।'**
  String get deleteAccountReauthPasswordBody;

  /// No description provided for @deleteAccountReauthCancelled.
  ///
  /// In bn, this message translates to:
  /// **'পরিচয় যাচাই বাতিল হয়েছে। কোনো লেখা মুছে যায়নি।'**
  String get deleteAccountReauthCancelled;

  /// No description provided for @deleteAccountReauthFailed.
  ///
  /// In bn, this message translates to:
  /// **'পরিচয় যাচাই করা যায়নি। কোনো লেখা মুছে যায়নি।'**
  String get deleteAccountReauthFailed;

  /// No description provided for @deleteAccountDataDeletedAuthFailed.
  ///
  /// In bn, this message translates to:
  /// **'সব লেখা মুছে ফেলা হয়েছে, তবে অ্যাকাউন্টটি মুছতে সমস্যা হয়েছে। আবার ঢুকে চেষ্টা করুন।'**
  String get deleteAccountDataDeletedAuthFailed;

  /// No description provided for @openingDateLabel.
  ///
  /// In bn, this message translates to:
  /// **'শুরুর তারিখ'**
  String get openingDateLabel;

  /// No description provided for @errorDateBeforeOpening.
  ///
  /// In bn, this message translates to:
  /// **'খাতা শুরুর তারিখের আগের তারিখে লেখা যাবে না'**
  String get errorDateBeforeOpening;

  /// No description provided for @errorOpeningDateAfterEntries.
  ///
  /// In bn, this message translates to:
  /// **'আগের তারিখে লেখা আছে, তাই শুরুর তারিখ এর পরে দেওয়া যাবে না'**
  String get errorOpeningDateAfterEntries;

  /// No description provided for @bakiTxnEditTitle.
  ///
  /// In bn, this message translates to:
  /// **'লেনদেন সম্পাদনা'**
  String get bakiTxnEditTitle;

  /// No description provided for @bakiTxnDeleteConfirmTitle.
  ///
  /// In bn, this message translates to:
  /// **'লেনদেনটি মুছে ফেলবেন?'**
  String get bakiTxnDeleteConfirmTitle;

  /// No description provided for @bakiTxnDeleteConfirmBody.
  ///
  /// In bn, this message translates to:
  /// **'এই লেনদেনটি মুছে যাবে এবং বাকির হিসাব নতুন করে মিলবে।'**
  String get bakiTxnDeleteConfirmBody;

  /// No description provided for @bakiTxnDeleteConfirmLinkedBody.
  ///
  /// In bn, this message translates to:
  /// **'এই লেনদেনটি এবং এর সাথে যুক্ত খাতার লেখাটিও মুছে যাবে। বাকি ও খাতার হিসাব নতুন করে মিলবে।'**
  String get bakiTxnDeleteConfirmLinkedBody;

  /// No description provided for @creditCopyrightLine.
  ///
  /// In bn, this message translates to:
  /// **'© {years} {owner}। সর্বস্বত্ব সংরক্ষিত।'**
  String creditCopyrightLine(String years, String owner);

  /// No description provided for @creditEngineeredPrefix.
  ///
  /// In bn, this message translates to:
  /// **'মোবাইল সফটওয়্যার ইঞ্জিনিয়ারিংয়ের জন্য '**
  String get creditEngineeredPrefix;

  /// No description provided for @creditEngineeredSuffix.
  ///
  /// In bn, this message translates to:
  /// **' দিয়ে তৈরি'**
  String get creditEngineeredSuffix;

  /// No description provided for @creditEngineeredSemantics.
  ///
  /// In bn, this message translates to:
  /// **'মোবাইল সফটওয়্যার ইঞ্জিনিয়ারিংয়ের জন্য ভালোবাসা দিয়ে তৈরি'**
  String get creditEngineeredSemantics;

  /// No description provided for @aboutAppTitle.
  ///
  /// In bn, this message translates to:
  /// **'এই অ্যাপ সম্পর্কে'**
  String get aboutAppTitle;

  /// No description provided for @aboutVersionLabel.
  ///
  /// In bn, this message translates to:
  /// **'সংস্করণ {version}'**
  String aboutVersionLabel(String version);

  /// No description provided for @aboutGithubLabel.
  ///
  /// In bn, this message translates to:
  /// **'GitHub'**
  String get aboutGithubLabel;

  /// No description provided for @aboutGithubOpenError.
  ///
  /// In bn, this message translates to:
  /// **'লিংক খোলা যায়নি'**
  String get aboutGithubOpenError;

  /// No description provided for @authSessionExpired.
  ///
  /// In bn, this message translates to:
  /// **'আপনার সেশন শেষ হয়ে গেছে। আবার প্রবেশ করুন।'**
  String get authSessionExpired;

  /// No description provided for @e2eeSetupTitle.
  ///
  /// In bn, this message translates to:
  /// **'গোপন পাসফ্রেজ সেট করুন'**
  String get e2eeSetupTitle;

  /// No description provided for @e2eeSetupSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'শুধু আপনিই আপনার খাতা পড়তে পারবেন'**
  String get e2eeSetupSubtitle;

  /// No description provided for @e2eeSetupWarning.
  ///
  /// In bn, this message translates to:
  /// **'সতর্কতা: পাসফ্রেজ এবং রিকভারি কোড—দুটোই হারিয়ে ফেললে আপনার হিসাব আর কেউ ফিরিয়ে দিতে পারবে না, এমনকি অ্যাপের নির্মাতাও নন।'**
  String get e2eeSetupWarning;

  /// No description provided for @e2eePassphraseLabel.
  ///
  /// In bn, this message translates to:
  /// **'গোপন পাসফ্রেজ (কমপক্ষে ১২ অক্ষর)'**
  String get e2eePassphraseLabel;

  /// No description provided for @e2eePassphraseConfirmLabel.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ আবার লিখুন'**
  String get e2eePassphraseConfirmLabel;

  /// No description provided for @e2eeCurrentPassphraseLabel.
  ///
  /// In bn, this message translates to:
  /// **'বর্তমান পাসফ্রেজ'**
  String get e2eeCurrentPassphraseLabel;

  /// No description provided for @e2eeNewPassphraseLabel.
  ///
  /// In bn, this message translates to:
  /// **'নতুন পাসফ্রেজ (কমপক্ষে ১২ অক্ষর)'**
  String get e2eeNewPassphraseLabel;

  /// No description provided for @e2eeSuggestPassphraseButton.
  ///
  /// In bn, this message translates to:
  /// **'এলোমেলো পাসফ্রেজ তৈরি করুন'**
  String get e2eeSuggestPassphraseButton;

  /// No description provided for @e2eeStrengthWeak.
  ///
  /// In bn, this message translates to:
  /// **'দুর্বল'**
  String get e2eeStrengthWeak;

  /// No description provided for @e2eeStrengthFair.
  ///
  /// In bn, this message translates to:
  /// **'মোটামুটি'**
  String get e2eeStrengthFair;

  /// No description provided for @e2eeStrengthGood.
  ///
  /// In bn, this message translates to:
  /// **'ভালো'**
  String get e2eeStrengthGood;

  /// No description provided for @e2eeStrengthStrong.
  ///
  /// In bn, this message translates to:
  /// **'শক্তিশালী'**
  String get e2eeStrengthStrong;

  /// No description provided for @e2eeErrTooShort.
  ///
  /// In bn, this message translates to:
  /// **'কমপক্ষে ১২ অক্ষরের পাসফ্রেজ দিন'**
  String get e2eeErrTooShort;

  /// No description provided for @e2eeErrAllDigits.
  ///
  /// In bn, this message translates to:
  /// **'শুধু সংখ্যা (পিন) দেওয়া যাবে না — অক্ষর বা শব্দ ব্যবহার করুন'**
  String get e2eeErrAllDigits;

  /// No description provided for @e2eeErrRepetitive.
  ///
  /// In bn, this message translates to:
  /// **'একই অক্ষর বারবার ব্যবহার করা যাবে না'**
  String get e2eeErrRepetitive;

  /// No description provided for @e2eeErrCommon.
  ///
  /// In bn, this message translates to:
  /// **'এটি খুব পরিচিত পাসওয়ার্ড — আরও ভিন্ন শব্দ বেছে নিন'**
  String get e2eeErrCommon;

  /// No description provided for @e2eeErrPersonal.
  ///
  /// In bn, this message translates to:
  /// **'আপনার নাম বা ইমেইল পাসফ্রেজ হিসেবে দেওয়া যাবে না'**
  String get e2eeErrPersonal;

  /// No description provided for @e2eeErrMismatch.
  ///
  /// In bn, this message translates to:
  /// **'দুটি পাসফ্রেজ মিলছে না'**
  String get e2eeErrMismatch;

  /// No description provided for @e2eeErrWrongPassphrase.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ ভুল হয়েছে। আবার চেষ্টা করুন।'**
  String get e2eeErrWrongPassphrase;

  /// No description provided for @e2eeErrWrongRecovery.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড সঠিক নয়। আবার যাচাই করুন।'**
  String get e2eeErrWrongRecovery;

  /// No description provided for @e2eeErrWeakStoredKdf.
  ///
  /// In bn, this message translates to:
  /// **'সার্ভারে রাখা এনক্রিপশন সেটিংস নিরাপদ নয়। অনুগ্রহ করে অ্যাপ আপডেট করুন বা যাচাই করুন।'**
  String get e2eeErrWeakStoredKdf;

  /// No description provided for @e2eeRememberDeviceTitle.
  ///
  /// In bn, this message translates to:
  /// **'এই ডিভাইসে মনে রাখুন'**
  String get e2eeRememberDeviceTitle;

  /// No description provided for @e2eeRememberDeviceHelper.
  ///
  /// In bn, this message translates to:
  /// **'চালু থাকলে প্রতিবার পাসফ্রেজ লিখতে হবে না'**
  String get e2eeRememberDeviceHelper;

  /// No description provided for @e2eeContinueButton.
  ///
  /// In bn, this message translates to:
  /// **'পরবর্তী'**
  String get e2eeContinueButton;

  /// No description provided for @e2eeRecoveryTitle.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড সংরক্ষণ করুন'**
  String get e2eeRecoveryTitle;

  /// No description provided for @e2eeRecoverySubtitle.
  ///
  /// In bn, this message translates to:
  /// **'এটি শুধু একবারই দেখানো হবে'**
  String get e2eeRecoverySubtitle;

  /// No description provided for @e2eeRecoveryWarning.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ ভুলে গেলে শুধু এই কোড দিয়েই খাতা খোলা যাবে। কাগজে লিখে বা নিরাপদ জায়গায় রাখুন। দুটোই হারালে কেউ ডেটা ফেরাতে পারবে না।'**
  String get e2eeRecoveryWarning;

  /// No description provided for @e2eeRecoveryCopyButton.
  ///
  /// In bn, this message translates to:
  /// **'কোড কপি করুন'**
  String get e2eeRecoveryCopyButton;

  /// No description provided for @e2eeRecoveryCopiedMessage.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড কপি হয়েছে'**
  String get e2eeRecoveryCopiedMessage;

  /// No description provided for @e2eeRecoveryConfirmPrompt.
  ///
  /// In bn, this message translates to:
  /// **'নিশ্চিত করতে নিচের দুটি অংশ লিখুন'**
  String get e2eeRecoveryConfirmPrompt;

  /// No description provided for @e2eeRecoveryGroupLabel.
  ///
  /// In bn, this message translates to:
  /// **'অংশ {index}'**
  String e2eeRecoveryGroupLabel(String index);

  /// No description provided for @e2eeRecoveryConfirmErr.
  ///
  /// In bn, this message translates to:
  /// **'লিখে রাখা কোডের সাথে অংশ দুটি মিলছে না'**
  String get e2eeRecoveryConfirmErr;

  /// No description provided for @e2eeRecoverySavedCheckbox.
  ///
  /// In bn, this message translates to:
  /// **'আমি রিকভারি কোড নিরাপদে লিখে রেখেছি'**
  String get e2eeRecoverySavedCheckbox;

  /// No description provided for @e2eeRecoveryFinishButton.
  ///
  /// In bn, this message translates to:
  /// **'খাতা তালাবদ্ধ করুন'**
  String get e2eeRecoveryFinishButton;

  /// No description provided for @e2eeUnlockTitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতা খুলুন'**
  String get e2eeUnlockTitle;

  /// No description provided for @e2eeUnlockSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'আপনার গোপন পাসফ্রেজ দিন'**
  String get e2eeUnlockSubtitle;

  /// No description provided for @e2eeUnlockButton.
  ///
  /// In bn, this message translates to:
  /// **'খাতা খুলুন'**
  String get e2eeUnlockButton;

  /// No description provided for @e2eeUnlockUseRecoveryLink.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ ভুলে গেছেন? রিকভারি কোড দিন'**
  String get e2eeUnlockUseRecoveryLink;

  /// No description provided for @e2eeUnlockResetLink.
  ///
  /// In bn, this message translates to:
  /// **'সব ভুলে গেছি, নতুন খাতা শুরু করুন'**
  String get e2eeUnlockResetLink;

  /// No description provided for @e2eeRecoveryUnlockTitle.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড দিয়ে খুলুন'**
  String get e2eeRecoveryUnlockTitle;

  /// No description provided for @e2eeRecoveryUnlockSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড দিন এবং নতুন পাসফ্রেজ সেট করুন'**
  String get e2eeRecoveryUnlockSubtitle;

  /// No description provided for @e2eeRecoveryCodeLabel.
  ///
  /// In bn, this message translates to:
  /// **'রিকভারি কোড'**
  String get e2eeRecoveryCodeLabel;

  /// No description provided for @e2eeRecoveryUnlockButton.
  ///
  /// In bn, this message translates to:
  /// **'যাচাই করে নতুন পাসফ্রেজ দিন'**
  String get e2eeRecoveryUnlockButton;

  /// No description provided for @e2eeChangePassphraseTitle.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ বদলান'**
  String get e2eeChangePassphraseTitle;

  /// No description provided for @e2eeChangePassphraseSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'শুধু তালার চাবি বদলাবে, সব লেখা ঠিক থাকবে'**
  String get e2eeChangePassphraseSubtitle;

  /// No description provided for @e2eeChangePassphraseSaved.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ বদলানো হয়েছে'**
  String get e2eeChangePassphraseSaved;

  /// No description provided for @e2eeResetTitle1.
  ///
  /// In bn, this message translates to:
  /// **'সব এনক্রিপ্টেড লেখা মুছে ফেলবেন?'**
  String get e2eeResetTitle1;

  /// No description provided for @e2eeResetBody1.
  ///
  /// In bn, this message translates to:
  /// **'পাসফ্রেজ ও রিকভারি কোড ছাড়া পুরনো কোনো হিসাব, বাকি বা বাজারের ফর্দ উদ্ধার করা সম্ভব নয়। নতুন করে শুরু করলে আগের সব লেখা চিরতরে মুছে যাবে।'**
  String get e2eeResetBody1;

  /// No description provided for @e2eeResetContinueButton.
  ///
  /// In bn, this message translates to:
  /// **'বুঝেছি, এগিয়ে যান'**
  String get e2eeResetContinueButton;

  /// No description provided for @e2eeResetTitle2.
  ///
  /// In bn, this message translates to:
  /// **'চূড়ান্ত নিশ্চিতকরণ'**
  String get e2eeResetTitle2;

  /// No description provided for @e2eeResetBody2.
  ///
  /// In bn, this message translates to:
  /// **'এগিয়ে যেতে নিচের ঘরে \"{keyword}\" লিখুন।'**
  String e2eeResetBody2(String keyword);

  /// No description provided for @e2eeResetKeyword.
  ///
  /// In bn, this message translates to:
  /// **'মুছে ফেলুন'**
  String get e2eeResetKeyword;

  /// No description provided for @e2eeResetConfirmButton.
  ///
  /// In bn, this message translates to:
  /// **'চিরতরে মুছে নতুন শুরু করুন'**
  String get e2eeResetConfirmButton;

  /// No description provided for @e2eeResetDoneMessage.
  ///
  /// In bn, this message translates to:
  /// **'আগের এনক্রিপ্টেড ডেটা মুছে নতুন খাতা শুরু হয়েছে'**
  String get e2eeResetDoneMessage;

  /// No description provided for @e2eeMigrationTitle.
  ///
  /// In bn, this message translates to:
  /// **'খাতা এনক্রিপ্ট হচ্ছে'**
  String get e2eeMigrationTitle;

  /// No description provided for @e2eeMigrationSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'পুরনো লেখা নিরাপদভাবে নতুন তালায় সরানো হচ্ছে'**
  String get e2eeMigrationSubtitle;

  /// No description provided for @e2eeMigrationBackupButton.
  ///
  /// In bn, this message translates to:
  /// **'আগে ব্যাকআপ ডাউনলোড করুন (JSON)'**
  String get e2eeMigrationBackupButton;

  /// No description provided for @e2eeMigrationBackupHint.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ ফাইলটি এনক্রিপ্টেড নয় — নিরাপদ স্থানে রাখুন বা কাজ শেষে মুছে দিন।'**
  String get e2eeMigrationBackupHint;

  /// No description provided for @e2eeMigrationBackupSuccess.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ তৈরি হয়েছে'**
  String get e2eeMigrationBackupSuccess;

  /// No description provided for @e2eeMigrationStartButton.
  ///
  /// In bn, this message translates to:
  /// **'এনক্রিপশন শুরু করুন'**
  String get e2eeMigrationStartButton;

  /// No description provided for @e2eeMigrationProgress.
  ///
  /// In bn, this message translates to:
  /// **'{done} / {total} নথি নিরাপদ হয়েছে'**
  String e2eeMigrationProgress(String done, String total);

  /// No description provided for @e2eeMigrationDoneMessage.
  ///
  /// In bn, this message translates to:
  /// **'সব হিসাব নিরাপদভাবে এনক্রিপ্ট হয়েছে'**
  String get e2eeMigrationDoneMessage;

  /// No description provided for @settingsSectionBackup.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ ও পুনরুদ্ধার'**
  String get settingsSectionBackup;

  /// No description provided for @backupDownloadTitle.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ ডাউনলোড করুন (JSON)'**
  String get backupDownloadTitle;

  /// No description provided for @backupDownloadWarning.
  ///
  /// In bn, this message translates to:
  /// **'এই ফাইলে আপনার হিসাব খোলা অবস্থায় থাকবে। নিরাপদ জায়গায় রাখুন।'**
  String get backupDownloadWarning;

  /// No description provided for @backupDownloadConfirmButton.
  ///
  /// In bn, this message translates to:
  /// **'ডাউনলোড করুন'**
  String get backupDownloadConfirmButton;

  /// No description provided for @backupDownloadSuccess.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ তৈরি হয়েছে'**
  String get backupDownloadSuccess;

  /// No description provided for @backupRestoreTitle.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ থেকে ফেরত আনুন'**
  String get backupRestoreTitle;

  /// No description provided for @backupRestoreSubtitle.
  ///
  /// In bn, this message translates to:
  /// **'আগের JSON ফাইল থেকে হারানো লেখা ফেরত আনুন'**
  String get backupRestoreSubtitle;

  /// No description provided for @restorePreviewTitle.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ যাচাই হয়েছে'**
  String get restorePreviewTitle;

  /// No description provided for @restorePreviewRecordsSummary.
  ///
  /// In bn, this message translates to:
  /// **'এন্ট্রি {entries}টি · ব্যক্তি {people}জন · বাকি লেনদেন {txns}টি · মিলান {recs}টি · ফর্দ {items}টি'**
  String restorePreviewRecordsSummary(
    String entries,
    String people,
    String txns,
    String recs,
    String items,
  );

  /// No description provided for @restorePreviewToAdd.
  ///
  /// In bn, this message translates to:
  /// **'নতুন যোগ হবে: {count}টি নথি'**
  String restorePreviewToAdd(String count);

  /// No description provided for @restorePreviewSkipped.
  ///
  /// In bn, this message translates to:
  /// **'আগে থেকেই আছে (বাদ যাবে): {count}টি নথি'**
  String restorePreviewSkipped(String count);

  /// No description provided for @restorePreviewDateRange.
  ///
  /// In bn, this message translates to:
  /// **'তারিখের সীমা: {start} — {end}'**
  String restorePreviewDateRange(String start, String end);

  /// No description provided for @restorePreviewDeletedReturnNotice.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ নেওয়ার পর মুছে ফেলা কোনো লেখা থাকলে সেগুলো আবার ফিরে আসবে। আগে থেকে থাকা কোনো লেখা মুছবে বা বদলাবে না।'**
  String get restorePreviewDeletedReturnNotice;

  /// No description provided for @restorePreviewOpeningImport.
  ///
  /// In bn, this message translates to:
  /// **'খাতা ফাঁকা থাকায় শুরুর টাকা ও তারিখ ব্যাকআপ থেকে নেওয়া হবে।'**
  String get restorePreviewOpeningImport;

  /// No description provided for @restorePreviewOpeningKeep.
  ///
  /// In bn, this message translates to:
  /// **'আপনার বর্তমান শুরুর টাকা ও তারিখ অপরিবর্তিত থাকবে।'**
  String get restorePreviewOpeningKeep;

  /// No description provided for @restoreDifferentAccountWarning.
  ///
  /// In bn, this message translates to:
  /// **'সতর্কতা: এই ব্যাকআপ ফাইলটি অন্য অ্যাকাউন্ট থেকে নেওয়া হয়েছে। নিশ্চিত হলেই কেবল এগিয়ে যান।'**
  String get restoreDifferentAccountWarning;

  /// No description provided for @restoreBlockedOpeningDateError.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপে আপনার খাতার শুরুর তারিখ ({openingDate})-এর আগের লেখা আছে, তাই এটি ফেরত আনা যাবে না।'**
  String restoreBlockedOpeningDateError(String openingDate);

  /// No description provided for @restoreConfirmButton.
  ///
  /// In bn, this message translates to:
  /// **'ফেরত আনুন'**
  String get restoreConfirmButton;

  /// No description provided for @restoreNothingToAdd.
  ///
  /// In bn, this message translates to:
  /// **'এই ব্যাকআপের সব লেখা আগে থেকেই আপনার খাতায় আছে।'**
  String get restoreNothingToAdd;

  /// No description provided for @restoreSuccessMessage.
  ///
  /// In bn, this message translates to:
  /// **'{count}টি নথি নিরাপদভাবে ফেরত আনা হয়েছে'**
  String restoreSuccessMessage(String count);

  /// No description provided for @restoreProgressLabel.
  ///
  /// In bn, this message translates to:
  /// **'{done} / {total} নথি সংরক্ষণ হচ্ছে...'**
  String restoreProgressLabel(String done, String total);

  /// No description provided for @restoreErrInvalidFile.
  ///
  /// In bn, this message translates to:
  /// **'ফাইলটি সঠিক লাল খাতা ব্যাকআপ নয়। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrInvalidFile;

  /// No description provided for @restoreErrTooLarge.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপ ফাইলটি অনেক বড় (সর্বোচ্চ ১০ মেগাবাইট)। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrTooLarge;

  /// No description provided for @restoreErrUnsupportedVersion.
  ///
  /// In bn, this message translates to:
  /// **'এই ব্যাকআপের সংস্করণ সমর্থিত নয়। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrUnsupportedVersion;

  /// No description provided for @restoreErrInvalidAmount.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপে ভুল টাকার অঙ্ক পাওয়া গেছে। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrInvalidAmount;

  /// No description provided for @restoreErrInvalidDate.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপে ভুল তারিখ পাওয়া গেছে। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrInvalidDate;

  /// No description provided for @restoreErrBrokenReference.
  ///
  /// In bn, this message translates to:
  /// **'ব্যাকআপে বাকি ও খাতার লেখার যোগসূত্র ভেঙে গেছে। কোনো লেখা পরিবর্তন করা হয়নি।'**
  String get restoreErrBrokenReference;

  /// No description provided for @bakiPoliteReminderButton.
  ///
  /// In bn, this message translates to:
  /// **'মনে করিয়ে দিন'**
  String get bakiPoliteReminderButton;

  /// No description provided for @bakiPoliteReminderTitle.
  ///
  /// In bn, this message translates to:
  /// **'মনে করিয়ে দিন'**
  String get bakiPoliteReminderTitle;

  /// No description provided for @bakiPoliteReminderTemplate.
  ///
  /// In bn, this message translates to:
  /// **'{name}, কেমন আছেন? আমার হিসাবে আপনার কাছে {amount} বাকি আছে। সুবিধামতো দিয়ে দিলে ভালো হয়। ধন্যবাদ।'**
  String bakiPoliteReminderTemplate(String name, String amount);

  /// No description provided for @bakiPoliteReminderShareButton.
  ///
  /// In bn, this message translates to:
  /// **'শেয়ার করুন'**
  String get bakiPoliteReminderShareButton;

  /// No description provided for @bakiPoliteReminderCopied.
  ///
  /// In bn, this message translates to:
  /// **'মেসেজ কপি করা হয়েছে'**
  String get bakiPoliteReminderCopied;

  /// No description provided for @bakiPoliteReminderEmptyError.
  ///
  /// In bn, this message translates to:
  /// **'শেয়ার করার আগে মেসেজ লিখুন'**
  String get bakiPoliteReminderEmptyError;

  /// No description provided for @bakiPoliteReminderHelper.
  ///
  /// In bn, this message translates to:
  /// **'পাঠানোর আগে চাইলে মেসেজটি বদলে নিতে পারেন। এটি কোথাও সংরক্ষণ করা হবে না।'**
  String get bakiPoliteReminderHelper;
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
      <String>['bn', 'en'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'bn':
      return AppLocalizationsBn();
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
