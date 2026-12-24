import 'package:material_ui/material_ui.dart';

/// Exact Lal Khata color palette matching the cloth-bound red ledger design.
abstract final class AppColors {
  static const Color maroon = Color(0xFF7B1E1E);
  static const Color maroonDark = Color(0xFF5E1414);
  static const Color gold = Color(0xFFE8C873);
  static const Color goldLight = Color(0xFFF3DFA2);
  static const Color paper = Color(0xFFFBF4E2);
  static const Color paperDark = Color(0xFFEFE2C2);
  static const Color paperCard = Color(0xFFF3E7C6);
  static const Color paperWhite = Color(0xFFFFFBEF);
  static const Color ruleTan = Color(0xFFE1D2A8);
  static const Color border = Color(0xFFD9C9A0);
  static const Color marginRed = Color(0xFFC2413B);
  static const Color ink = Color(0xFF1B3A7A);
  static const Color muted = Color(0xFF6B5B3E);
  static const Color joma = Color(0xFF1F6B3A);
  static const Color khoroch = Color(0xFFA1241C);

  /// Subtle paper, spine, and elevation shadow tints derived from the palette.
  static const Color pageTurnShadow = Color(0xFF2B1408);
  static const Color titleShadow = Color(0x553B0A0A);
  static const Color cardShadow = Color(0x402B0707);
  static const Color spineCrease = Color(0x33000000);
  static const Color ribbonShadow = Color(0x66000000);
  static const Color fabShadow = Color(0x4D1B3A7A);

  /// Soft avatar tints used on Baki person cards.
  static const List<({Color bg, Color fg})> avatarPalettes = [
    (bg: Color(0xFFDCE5F7), fg: ink),
    (bg: Color(0xFFF3DBDB), fg: khoroch),
    (bg: Color(0xFFEAE1C5), fg: muted),
    (bg: Color(0xFFDCEBE1), fg: joma),
  ];

  static ({Color bg, Color fg}) avatarPaletteFor(String seed) {
    var hash = 0;
    for (final unit in seed.codeUnits) {
      hash = (hash * 31 + unit) & 0x7FFFFFFF;
    }
    return avatarPalettes[hash % avatarPalettes.length];
  }
}
