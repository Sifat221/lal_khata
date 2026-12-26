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
