import 'package:flutter_test/flutter_test.dart';
import 'package:lal_khata/core/data/demo_seed_data.dart';
import 'package:lal_khata/features/milan/domain/milan_models.dart';

void main() {
  group('MilanCalculator', () {
    test('matches Screenshot 5 numbers: 2,850 book vs 2,800 counted (15 notes, 50 short)', () {
      final calc = MilanCalculator.compute(
        bookCashPaisa: 285000, // ৳ ২,৮৫০
        noteCounts: DemoSeedData.initialMilanNoteCounts,
      );

      expect(calc.lineTotalPaisa(1000), 100000);
      expect(calc.lineTotalPaisa(500), 100000);
      expect(calc.lineTotalPaisa(100), 60000);
      expect(calc.lineTotalPaisa(50), 15000);
      expect(calc.lineTotalPaisa(20), 4000);
      expect(calc.lineTotalPaisa(10), 1000);

      expect(calc.totalNotes, 15);
      expect(calc.countedCashPaisa, 280000); // ৳ ২,৮০০
      expect(calc.differencePaisa, -5000); // -৳ ৫০
      expect(calc.isShortfall, isTrue);
      expect(calc.shortfallPaisa, 5000);
      expect(calc.isSurplus, isFalse);
      expect(calc.isMatched, isFalse);
    });

    test('matches after recording unknown expense of 50 taka', () {
      final adjustedBookCash = 285000 - 5000; // ৳ ২,৮০০
      final calc = MilanCalculator.compute(
        bookCashPaisa: adjustedBookCash,
        noteCounts: DemoSeedData.initialMilanNoteCounts,
      );

      expect(calc.differencePaisa, 0);
      expect(calc.isMatched, isTrue);
      expect(calc.shortfallPaisa, 0);
      expect(calc.surplusPaisa, 0);
    });

    test('detects cash surplus accurately', () {
      final calc = MilanCalculator.compute(
        bookCashPaisa: 270000,
        noteCounts: DemoSeedData.initialMilanNoteCounts, // 2,800
      );

      expect(calc.differencePaisa, 10000);
      expect(calc.isSurplus, isTrue);
      expect(calc.surplusPaisa, 10000);
      expect(calc.isMatched, isFalse);
    });

    test('clamps negative counts to zero and handles empty map', () {
      final calc = MilanCalculator.compute(
        bookCashPaisa: 0,
        noteCounts: const {1000: -3, 500: 0},
      );

      expect(calc.countedCashPaisa, 0);
      expect(calc.totalNotes, 0);
      expect(calc.isMatched, isTrue);
    });
  });
}
