import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:lal_khata/app.dart';
import 'package:lal_khata/core/app_credits.dart';
import 'package:lal_khata/core/theme/app_colors.dart';
import 'package:lal_khata/core/widgets/credit_footer.dart';
import 'package:lal_khata/features/auth/data/auth_repository.dart';
import 'package:lal_khata/features/auth/presentation/auth_providers.dart';
import 'package:lal_khata/features/auth/presentation/auth_screen.dart';
import 'package:lal_khata/features/auth/presentation/welcome_screen.dart';
import 'package:lal_khata/features/baki/data/baki_repository.dart';
import 'package:lal_khata/features/baki/presentation/baki_providers.dart';
import 'package:lal_khata/features/baki/presentation/baki_screen.dart';
import 'package:lal_khata/features/bazar_list/data/bazar_list_repository.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_providers.dart';
import 'package:lal_khata/features/bazar_list/presentation/bazar_list_screen.dart';
import 'package:lal_khata/features/cover/presentation/cover_screen.dart';
import 'package:lal_khata/features/ledger/data/ledger_repository.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_page_screen.dart';
import 'package:lal_khata/features/ledger/presentation/ledger_providers.dart';
import 'package:lal_khata/features/milan/data/milan_repository.dart';
import 'package:lal_khata/features/milan/presentation/milan_providers.dart';
import 'package:lal_khata/features/milan/presentation/milan_screen.dart';
import 'package:lal_khata/features/month/presentation/month_summary_screen.dart';
import 'package:lal_khata/features/write/presentation/write_entry_screen.dart';
import 'package:lal_khata/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

double _relativeLuminance(Color color) {
  double linear(double channel) => channel <= 0.03928
      ? channel / 12.92
      : math.pow((channel + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * linear(color.r) +
      0.7152 * linear(color.g) +
      0.0722 * linear(color.b);
}

double _contrastRatio(Color fg, Color bg) {
  final l1 = _relativeLuminance(fg);
  final l2 = _relativeLuminance(bg);
  final lighter = math.max(l1, l2);
  final darker = math.min(l1, l2);
  return (lighter + 0.05) / (darker + 0.05);
}

void main() {
  setUpAll(() {
    GoogleFonts.config.allowRuntimeFetching = false;
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('AppCredits constants, pubspec version, and WCAG contrast', () {
    test('AppCredits.appVersion matches pubspec.yaml version exactly', () {
      final pubspecText = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([^\s#]+)',
        multiLine: true,
      ).firstMatch(pubspecText);
      expect(match, isNotNull, reason: 'version line missing in pubspec.yaml');
      expect(AppCredits.appVersion, match!.group(1));
      expect(AppCredits.ownerName, 'Sifat Khan');
      expect(AppCredits.startYear, 2026);
      expect(AppCredits.githubUrl, 'https://github.com/Sifat221');
    });

    test('formatYearSpan handles start year and future ranges in bn and en', () {
      expect(AppCredits.formatYearSpan(2026, bangla: false), '2026');
      expect(AppCredits.formatYearSpan(2026, bangla: true), '২০২৬');
      expect(AppCredits.formatYearSpan(2027, bangla: false), '2026-2027');
      expect(AppCredits.formatYearSpan(2027, bangla: true), '২০২৬-২০২৭');
      expect(AppCredits.formatYearSpan(2030, bangla: true), '২০২৬-২০৩০');
    });

    test('All footer text (>=4.5:1) and heart icon (>=3:1) pairs meet WCAG contrast', () {
      // Maroon surface (Cover & web loading screen)
      expect(_contrastRatio(AppColors.goldLight, AppColors.maroon), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(AppColors.gold, AppColors.maroon), greaterThanOrEqualTo(3.0));

      // Paper surface (Welcome & About sheet)
      expect(_contrastRatio(AppColors.ink, AppColors.paper), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(AppColors.muted, AppColors.paper), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(AppColors.marginRed, AppColors.paper), greaterThanOrEqualTo(3.0));

      // PaperWhite surface (Sign-in card & About card)
      expect(_contrastRatio(AppColors.ink, AppColors.paperWhite), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(AppColors.muted, AppColors.paperWhite), greaterThanOrEqualTo(4.5));
      expect(_contrastRatio(AppColors.marginRed, AppColors.paperWhite), greaterThanOrEqualTo(3.0));
    });

    test('web/index.html includes author/copyright meta tags and maroon loader credit', () {
      final html = File('web/index.html').readAsStringSync();
      expect(html, contains('<meta name="author" content="Sifat Khan">'));
      expect(
        html,
        contains(
          '<meta name="copyright" content="© 2026 Sifat Khan. All rights reserved.">',
        ),
      );
      expect(html, contains('class="khata-credit"'));
      expect(html, contains('© ২০২৬ Sifat Khan। সর্বস্বত্ব সংরক্ষিত।'));
    });
  });

  group('CreditFooter rendering, clock year range, semantics, and keyboard hiding', () {
    Widget buildWrapped(
      Widget child, {
      required DateTime now,
      Locale locale = const Locale('bn'),
      List<Override> extraOverrides = const [],
    }) {
      final authRepo = DemoAuthRepository(
        initialUser: DemoAuthRepository.defaultDemoUser,
      );
      final ledgerRepo = InMemoryLedgerRepository();
      final bakiRepo = InMemoryBakiRepository(ledgerRepository: ledgerRepo);
      final milanRepo = InMemoryMilanRepository();
      final listRepo = InMemoryBazarListRepository();

      return ProviderScope(
        overrides: [
          firebaseReadyProvider.overrideWithValue(false),
          clockProvider.overrideWithValue(() => now),
          authRepositoryProvider.overrideWithValue(authRepo),
          ledgerRepositoryProvider.overrideWithValue(ledgerRepo),
          bakiRepositoryProvider.overrideWithValue(bakiRepo),
          milanRepositoryProvider.overrideWithValue(milanRepo),
          bazarListRepositoryProvider.overrideWithValue(listRepo),
          ...extraOverrides,
        ],
        child: MaterialApp(
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          home: child,
        ),
      );
    }

    testWidgets(
      'Cover shows bn & en credit copy, dynamic 2026-2027 clock range, icon heart (no ♥ text), semantics, and IgnorePointer',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final semanticsHandle = tester.ensureSemantics();
        try {
          // 1) Bangla in 2026
          await tester.pumpWidget(
            buildWrapped(const CoverScreen(), now: DateTime(2026, 12, 21, 10)),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('© ২০২৬ Sifat Khan। সর্বস্বত্ব সংরক্ষিত।'),
            findsOneWidget,
          );
          expect(
            find.byKey(const ValueKey('credit_footer_hairline')),
            findsOneWidget,
          );
          expect(find.byIcon(Icons.favorite), findsOneWidget);
          expect(find.textContaining('♥'), findsNothing);

          // Heart icon is explicitly excluded from semantics.
          expect(
            find.ancestor(
              of: find.byIcon(Icons.favorite),
              matching: find.byType(ExcludeSemantics),
            ),
            findsAtLeastNWidgets(1),
          );

          // Cover footer does not intercept taps.
          final ignorePointer = tester.widget<IgnorePointer>(
            find.descendant(
              of: find.byKey(const ValueKey('cover_credit_footer')),
              matching: find.byType(IgnorePointer),
            ),
          );
          expect(ignorePointer.ignoring, isTrue);

          // One semantics label per line.
          expect(
            tester
                .getSemantics(find.byKey(const ValueKey('credit_footer_line1')))
                .label,
            '© ২০২৬ Sifat Khan। সর্বস্বত্ব সংরক্ষিত।',
          );
          expect(
            tester
                .getSemantics(find.byKey(const ValueKey('credit_footer_line2')))
                .label,
            'মোবাইল সফটওয়্যার ইঞ্জিনিয়ারিংয়ের জন্য ভালোবাসা দিয়ে তৈরি',
          );

          // 2) English in 2027 (clockProvider range 2026-2027)
          await tester.pumpWidget(
            buildWrapped(
              const CoverScreen(),
              now: DateTime(2027, 4, 15, 10),
              locale: const Locale('en'),
            ),
          );
          await tester.pumpAndSettle();

          expect(
            find.text('© 2026-2027 Sifat Khan. All rights reserved.'),
            findsOneWidget,
          );
          expect(find.textContaining('♥'), findsNothing);
          expect(find.byIcon(Icons.favorite), findsOneWidget);
          expect(
            tester
                .getSemantics(find.byKey(const ValueKey('credit_footer_line2')))
                .label,
            'Engineered with love for Mobile Software Engineering',
          );
        } finally {
          semanticsHandle.dispose();
        }
      },
    );

    testWidgets(
      'Keyboard opening (viewInsets.bottom > 0) hides CreditFooter on Sign-in and Welcome',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        // Sign-in: keyboard closed -> footer visible
        await tester.pumpWidget(
          buildWrapped(const AuthScreen(), now: DateTime(2026, 12, 21, 10)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('credit_footer_line1')), findsOneWidget);

        // Sign-in: keyboard open (300px) -> footer hidden
        tester.view.viewInsets = const FakeViewPadding(bottom: 300);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('credit_footer_line1')), findsNothing);
        expect(find.byIcon(Icons.favorite), findsNothing);

        // Welcome: keyboard closed -> visible, keyboard open -> hidden
        tester.view.viewInsets = FakeViewPadding.zero;
        await tester.pumpWidget(
          buildWrapped(const WelcomeScreen(), now: DateTime(2026, 12, 21, 10)),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('credit_footer_line1')), findsOneWidget);

        tester.view.viewInsets = const FakeViewPadding(bottom: 280);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('credit_footer_line1')), findsNothing);
      },
    );

    testWidgets(
      'CreditFooter is ABSENT on LedgerPage, Write, Baki, Milan, MonthSummary, and BazarList',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final excludedScreens = <String, Widget>{
          'LedgerPage': const LedgerPageScreen(dateKey: '2026-12-21'),
          'WriteEntry': const WriteEntryScreen(dateKey: '2026-12-21'),
          'Baki': const BakiScreen(),
          'Milan': const MilanScreen(),
          'MonthSummary': const MonthSummaryScreen(monthKey: '2026-12'),
          'BazarList': const BazarListScreen(),
        };

        for (final entry in excludedScreens.entries) {
          await tester.pumpWidget(
            buildWrapped(entry.value, now: DateTime(2026, 12, 21, 10)),
          );
          await tester.pumpAndSettle();
          expect(
            find.byType(CreditFooter),
            findsNothing,
            reason: 'CreditFooter must NOT appear on ${entry.key}',
          );
          expect(
            find.textContaining('Sifat Khan'),
            findsNothing,
            reason: 'Credit text must NOT appear on ${entry.key}',
          );
        }
      },
    );

    testWidgets(
      'Cover settings row "এই অ্যাপ সম্পর্কে" opens About sheet with version, credits, and external GitHub link',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final launchedUris = <Uri>[];
        final authRepo = DemoAuthRepository(
          initialUser: DemoAuthRepository.defaultDemoUser,
        );
        addTearDown(authRepo.dispose);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              firebaseReadyProvider.overrideWithValue(false),
              clockProvider.overrideWithValue(() => DateTime(2026, 12, 21, 10)),
              authRepositoryProvider.overrideWithValue(authRepo),
              externalUrlLauncherProvider.overrideWithValue((uri) async {
                launchedUris.add(uri);
                return true;
              }),
            ],
            child: const LalKhataApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Tap Cover name row -> scroll to "এই অ্যাপ সম্পর্কে" -> open About sheet.
        await tester.tap(find.byKey(const ValueKey('cover_name_row')));
        await tester.pumpAndSettle();

        final aboutRow = find.byKey(const ValueKey('settings_about_row'));
        expect(find.text('এই অ্যাপ সম্পর্কে'), findsOneWidget);
        await tester.ensureVisible(aboutRow);
        await tester.tap(aboutRow);
        await tester.pumpAndSettle();

        expect(find.text('লাল খাতা'), findsAtLeastNWidgets(1));
        expect(
          find.text('সংস্করণ ${AppCredits.appVersion}'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('about_credit_footer')),
          findsOneWidget,
        );
        expect(find.text('GitHub'), findsOneWidget);

        await tester.tap(find.byKey(const ValueKey('about_github_btn')));
        await tester.pumpAndSettle();
        expect(launchedUris, [Uri.parse('https://github.com/Sifat221')]);
      },
    );
  });
}
