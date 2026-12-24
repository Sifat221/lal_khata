import '../../features/baki/domain/baki_models.dart';
import '../../features/ledger/domain/ledger_calculator.dart';
import '../../features/ledger/domain/ledger_models.dart';

/// Deterministic seed dataset matching the 21 Dec 2026 verification numbers:
/// - Cover: name রাফি, volume ডিসেম্বর ২০২৬, page ২১ / ৩১, shelf অক্টো/নভে/ডিসে
/// - Dec 2026 monthly summary: opening ১০,০০০, জমা ১০,০০০, খরচ ১,৫৫০, closing ১৮,৪৫০
/// - Today (2026-12-21): carry ১৩,৮৫০, জমা ৫,০০০, খরচ ৪০০, closing ১৮,৪৫০
/// - Book cash: ২,৮৫০
/// - Baki: মোট পাবো ২,৩০০, মোট দেবো ৮০০, নিট ১,৫০০
/// - Hisab Milan draft notes: 1x1000, 2x500, 6x100, 3x50, 2x20, 1x10 = ২,৮০০ (১৫টি নোট, ৫০ কম)
abstract final class DemoSeedData {
  static const String referenceDate = '2026-12-21';

  static const UserLedgerProfile profile = UserLedgerProfile(
    displayName: 'রাফি',
    openingCashPaisa: 150000, // ৳ 1,500
    openingBkashPaisa: 150000, // ৳ 1,500
    openingCardPaisa: 0,
    openingDate: '2026-10-01',
  );

  static const Map<int, int> initialMilanNoteCounts = {
    1000: 1,
    500: 2,
    100: 6,
    50: 3,
    20: 2,
    10: 1,
  };

  /// Rebuilt deterministically from [initialEntries] so stored summaries and
  /// `rebuildMonthSummaries()` always match bit-for-bit.
  static List<MonthSummary> initialMonthSummaries() =>
      LedgerCalculator.rebuildMonthSummaries(initialEntries());

  static List<LedgerEntry> initialEntries() => [
    // Oct 2026: cash net +1,300, bkash net +1,900 => total net +3,200
    LedgerEntry(
      id: 'oct-05-1',
      type: EntryType.joma,
      amountPaisa: 290000, // ৳ 2,900
      description: 'অক্টোবর বেতন',
      category: null,
      source: PaymentSource.bkash,
      date: '2026-10-05',
      monthKey: '2026-10',
      createdAt: DateTime(2026, 10, 5, 10, 0),
    ),
    LedgerEntry(
      id: 'oct-10-1',
      type: EntryType.joma,
      amountPaisa: 180000, // ৳ 1,800
      description: 'হাতে নগদ জমা',
      category: null,
      source: PaymentSource.cash,
      date: '2026-10-10',
      monthKey: '2026-10',
      createdAt: DateTime(2026, 10, 10, 12, 0),
    ),
    LedgerEntry(
      id: 'oct-18-1',
      type: EntryType.khoroch,
      amountPaisa: 100000, // ৳ 1,000
      description: 'বাসা ভাড়া ও বিল',
      category: EntryCategory.bill,
      source: PaymentSource.bkash,
      date: '2026-10-18',
      monthKey: '2026-10',
      createdAt: DateTime(2026, 10, 18, 16, 0),
    ),
    LedgerEntry(
      id: 'oct-25-1',
      type: EntryType.khoroch,
      amountPaisa: 50000, // ৳ 500
      description: 'অক্টোবর বাজার',
      category: EntryCategory.bazar,
      source: PaymentSource.cash,
      date: '2026-10-25',
      monthKey: '2026-10',
      createdAt: DateTime(2026, 10, 25, 18, 0),
    ),

    // Nov 2026: cash net +1,200, bkash net +2,600 => total net +3,800
    // Cumulative before Dec 1: total = 3,000 + 3,200 + 3,800 = ৳ 10,000; cash = 1,500 + 1,300 + 1,200 = ৳ 4,000.
    LedgerEntry(
      id: 'nov-04-1',
      type: EntryType.joma,
      amountPaisa: 410000, // ৳ 4,100
      description: 'নভেম্বর বেতন',
      category: null,
      source: PaymentSource.bkash,
      date: '2026-11-04',
      monthKey: '2026-11',
      createdAt: DateTime(2026, 11, 4, 10, 0),
    ),
    LedgerEntry(
      id: 'nov-12-1',
      type: EntryType.joma,
      amountPaisa: 240000, // ৳ 2,400
      description: 'টিউশনি নগদ',
      category: null,
      source: PaymentSource.cash,
      date: '2026-11-12',
      monthKey: '2026-11',
      createdAt: DateTime(2026, 11, 12, 15, 0),
    ),
    LedgerEntry(
      id: 'nov-20-1',
      type: EntryType.khoroch,
      amountPaisa: 150000, // ৳ 1,500
      description: 'ইন্টারনেট ও বিল',
      category: EntryCategory.bill,
      source: PaymentSource.bkash,
      date: '2026-11-20',
      monthKey: '2026-11',
      createdAt: DateTime(2026, 11, 20, 17, 0),
    ),
    LedgerEntry(
      id: 'nov-26-1',
      type: EntryType.khoroch,
      amountPaisa: 120000, // ৳ 1,200
      description: 'নভেম্বর বাজার',
      category: EntryCategory.bazar,
      source: PaymentSource.cash,
      date: '2026-11-26',
      monthKey: '2026-11',
      createdAt: DateTime(2026, 11, 26, 19, 0),
    ),

    // Dec 1..14 entries: জমা ৳ 5,000 (bKash), খরচ ৳ 950 (650 cash + 300 bKash)
    // => Carry on Dec 15 = 10,000 + 5,000 - 950 = ৳ 14,050.
    LedgerEntry(
      id: 'dec-05-1',
      type: EntryType.joma,
      amountPaisa: 500000, // ৳ 5,000
      description: 'টিউশনি সম্মানী',
      category: null,
      source: PaymentSource.bkash,
      date: '2026-12-05',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 5, 11, 0),
    ),
    LedgerEntry(
      id: 'dec-08-1',
      type: EntryType.khoroch,
      amountPaisa: 45000, // ৳ 450 (porashona)
      description: 'বই ও খাতা',
      category: EntryCategory.education,
      source: PaymentSource.cash,
      date: '2026-12-08',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 8, 15, 0),
    ),
    LedgerEntry(
      id: 'dec-10-1',
      type: EntryType.khoroch,
      amountPaisa: 30000, // ৳ 300 (bill)
      description: 'বিদ্যুৎ ও নেট বিল',
      category: EntryCategory.bill,
      source: PaymentSource.bkash,
      date: '2026-12-10',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 10, 16, 0),
    ),
    LedgerEntry(
      id: 'dec-12-1',
      type: EntryType.khoroch,
      amountPaisa: 20000, // ৳ 200 (jatayat)
      description: 'বাস ও সিএনজি ভাড়া',
      category: EntryCategory.transport,
      source: PaymentSource.cash,
      date: '2026-12-12',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 12, 18, 0),
    ),

    // Dec 15 entry: খরচ ৳ 200 (bazar, cash)
    // => Carry on Dec 15 = ৳ 14,050; closing on Dec 15 = ৳ 13,850; carry on Dec 21 = ৳ 13,850.
    LedgerEntry(
      id: 'dec-15-1',
      type: EntryType.khoroch,
      amountPaisa: 20000, // ৳ 200 (bazar)
      description: 'সাপ্তাহিক বাজার',
      category: EntryCategory.bazar,
      source: PaymentSource.cash,
      date: '2026-12-15',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 15, 17, 0),
    ),

    // 21 December 2026 entries (Screenshot 2 exact rows): জমা ৳ 5,000, খরচ ৳ 400
    // => Dec 2026 totals: জমা ৳ 10,000, খরচ ৳ 1,550, closing ৳ 18,450; book cash ৳ 2,850.
    LedgerEntry(
      id: 'dec-21-1',
      type: EntryType.khoroch,
      amountPaisa: 3000, // ৳ 30
      description: 'সকালের নাস্তা',
      category: EntryCategory.food,
      source: PaymentSource.cash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 8, 30),
    ),
    LedgerEntry(
      id: 'dec-21-2',
      type: EntryType.khoroch,
      amountPaisa: 6000, // ৳ 60
      description: 'রিকশা ভাড়া',
      category: EntryCategory.transport,
      source: PaymentSource.cash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 9, 45),
    ),
    LedgerEntry(
      id: 'dec-21-3',
      type: EntryType.khoroch,
      amountPaisa: 18000, // ৳ 180
      description: 'দুপুরের খাবার',
      category: EntryCategory.food,
      source: PaymentSource.cash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 13, 20),
    ),
    LedgerEntry(
      id: 'dec-21-4',
      type: EntryType.joma,
      amountPaisa: 500000, // ৳ 5,000
      description: 'ফ্রিল্যান্স পেমেন্ট',
      category: null,
      source: PaymentSource.bkash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 15, 10),
    ),
    LedgerEntry(
      id: 'dec-21-5',
      type: EntryType.khoroch,
      amountPaisa: 10000, // ৳ 100
      description: 'মোবাইল রিচার্জ',
      category: EntryCategory.bill,
      source: PaymentSource.bkash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 16, 40),
    ),
    LedgerEntry(
      id: 'dec-21-6',
      type: EntryType.khoroch,
      amountPaisa: 3000, // ৳ 30
      description: 'চা-সিঙ্গারা',
      category: EntryCategory.food,
      source: PaymentSource.cash,
      date: '2026-12-21',
      monthKey: '2026-12',
      createdAt: DateTime(2026, 12, 21, 18, 5),
    ),
  ];

  static List<BakiPerson> initialBakiPeople() => const [
    BakiPerson(
      id: 'person-tanvir',
      name: 'তানভীর ভাই',
      phone: '01711000001',
      note: 'মেসের বাজার',
      netBalancePaisa: 120000, // ৳ 1,200 পাবো
      firstTxnDate: '2026-12-15',
      lastTxnDate: '2026-12-18',
    ),
    BakiPerson(
      id: 'person-rakib',
      name: 'রাকিব',
      phone: '01711000002',
      note: 'বই ধার',
      netBalancePaisa: 60000, // ৳ 600 পাবো
      firstTxnDate: '2026-12-08',
      lastTxnDate: '2026-12-08',
    ),
    BakiPerson(
      id: 'person-sadia',
      name: 'সাদিয়া',
      phone: '',
      note: 'খাবার ভাগ',
      netBalancePaisa: 50000, // ৳ 500 পাবো
      firstTxnDate: '2026-12-15',
      lastTxnDate: '2026-12-15',
    ),
    BakiPerson(
      id: 'person-mudir',
      name: 'মুদির দোকান',
      phone: '01711000004',
      note: 'মাসের বাকি',
      netBalancePaisa: -80000, // ৳ 800 দেবো
      firstTxnDate: '2026-12-01',
      lastTxnDate: '2026-12-01',
      isOngoing: true,
    ),
  ];

  static Map<String, List<BakiTxn>> initialBakiTxns() => {
    'person-tanvir': [
      BakiTxn(
        id: 'txn-t1',
        amountPaisa: 80000,
        deltaPaisa: 80000,
        kind: BakiTxnKind.pabo,
        description: 'মেসের বাজার',
        date: '2026-12-15',
        createdAt: DateTime(2026, 12, 15, 19, 0),
      ),
      BakiTxn(
        id: 'txn-t2',
        amountPaisa: 40000,
        deltaPaisa: 40000,
        kind: BakiTxnKind.pabo,
        description: 'চা-নাস্তা',
        date: '2026-12-18',
        createdAt: DateTime(2026, 12, 18, 17, 0),
      ),
    ],
    'person-rakib': [
      BakiTxn(
        id: 'txn-r1',
        amountPaisa: 60000,
        deltaPaisa: 60000,
        kind: BakiTxnKind.pabo,
        description: 'বই ধার',
        date: '2026-12-08',
        createdAt: DateTime(2026, 12, 8, 14, 0),
      ),
    ],
    'person-sadia': [
      BakiTxn(
        id: 'txn-s1',
        amountPaisa: 50000,
        deltaPaisa: 50000,
        kind: BakiTxnKind.pabo,
        description: 'খাবার ভাগ',
        date: '2026-12-15',
        createdAt: DateTime(2026, 12, 15, 13, 30),
      ),
    ],
    'person-mudir': [
      BakiTxn(
        id: 'txn-m1',
        amountPaisa: 80000,
        deltaPaisa: -80000,
        kind: BakiTxnKind.debo,
        description: 'মাসের বাকি',
        date: '2026-12-01',
        createdAt: DateTime(2026, 12, 1, 20, 0),
      ),
    ],
  };
}
