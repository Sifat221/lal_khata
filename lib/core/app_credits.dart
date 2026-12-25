import 'utils/bangla_formatters.dart';

/// Single source of truth for owner, copyright, version, and repository
/// metadata used by the credit footer and About sheet.
abstract final class AppCredits {
  static const String ownerName = 'Sifat Khan';
  static const int startYear = 2026;
  static const String githubUrl = 'https://github.com/Sifat221';
  static const String appVersion = '1.0.0+1';

  /// Formats the copyright year or `2026-YYYY` span when [currentYear] is
  /// later than [startYear], using Bangla digits when [bangla] is true.
  static String formatYearSpan(int currentYear, {required bool bangla}) {
    final startStr = BanglaFormatters.formatInt(startYear, bangla: bangla);
    if (currentYear <= startYear) {
      return startStr;
    }
    final endStr = BanglaFormatters.formatInt(currentYear, bangla: bangla);
    return '$startStr-$endStr';
  }
}
