import 'dart:math';

import 'package:characters/characters.dart';
import 'package:flutter/foundation.dart' show immutable;

import '../utils/bangla_formatters.dart';
import 'common_passwords.dart';

const int kMinPassphraseLength = 12;

enum PassphraseStrength { weak, fair, good, strong }

enum PassphraseRejectionReason {
  tooShort,
  allDigits,
  tooRepetitive,
  commonPassword,
  containsPersonalInfo,
}

@immutable
class PassphraseAssessment {
  const PassphraseAssessment({
    required this.strength,
    required this.score,
    this.rejection,
  });

  final PassphraseStrength strength;

  /// Normalized strength meter progress in `[0.0, 1.0]`.
  final double score;

  /// Non-null when the passphrase fails policy and must be rejected.
  final PassphraseRejectionReason? rejection;

  bool get isAcceptable => rejection == null;
}

/// Validates passphrase strength (>= 12 characters, Bangla or English allowed,
/// never all digits, never in the ~1,000-entry common blocklist) and generates
/// optional clean diceware-style random passphrases.
abstract final class PassphraseValidator {
  static final RegExp _digitOnly = RegExp(r'^[\d০-৯\s\-_.]+$');

  static PassphraseAssessment evaluate(
    String raw, {
    String? userEmail,
    String? displayName,
  }) {
    final trimmed = raw.trim();
    final chars = trimmed.characters;
    final len = chars.length;

    if (len < kMinPassphraseLength) {
      return PassphraseAssessment(
        strength: PassphraseStrength.weak,
        score: (len / kMinPassphraseLength).clamp(0.0, 0.35),
        rejection: PassphraseRejectionReason.tooShort,
      );
    }

    // Reject all-digit PINs (ASCII or Bangla digits, even with separators).
    if (_digitOnly.hasMatch(trimmed)) {
      return const PassphraseAssessment(
        strength: PassphraseStrength.weak,
        score: 0.15,
        rejection: PassphraseRejectionReason.allDigits,
      );
    }

    // Reject trivial repetition (fewer than 4 distinct characters).
    final distinct = chars.toSet().length;
    if (distinct < 4) {
      return const PassphraseAssessment(
        strength: PassphraseStrength.weak,
        score: 0.15,
        rejection: PassphraseRejectionReason.tooRepetitive,
      );
    }

    // Check against the bundled ~1,000-entry common password blocklist.
    final normalizedAscii = BanglaFormatters.toAsciiDigits(trimmed)
        .toLowerCase()
        .replaceAll(RegExp(r'\s+'), '');
    if (kCommonPasswordBlocklist.contains(normalizedAscii) ||
        kCommonPasswordBlocklist.contains(trimmed.toLowerCase())) {
      return const PassphraseAssessment(
        strength: PassphraseStrength.weak,
        score: 0.2,
        rejection: PassphraseRejectionReason.commonPassword,
      );
    }

    // Reject if the passphrase is just the user's email local-part or name.
    if (userEmail != null && userEmail.trim().isNotEmpty) {
      final emailLower = userEmail.trim().toLowerCase();
      final localPart = emailLower.split('@').first;
      if (normalizedAscii == emailLower ||
          (localPart.length >= 6 && normalizedAscii == localPart)) {
        return const PassphraseAssessment(
          strength: PassphraseStrength.weak,
          score: 0.2,
          rejection: PassphraseRejectionReason.containsPersonalInfo,
        );
      }
    }
    if (displayName != null && displayName.trim().characters.length >= 4) {
      if (trimmed.toLowerCase() == displayName.trim().toLowerCase()) {
        return const PassphraseAssessment(
          strength: PassphraseStrength.weak,
          score: 0.2,
          rejection: PassphraseRejectionReason.containsPersonalInfo,
        );
      }
    }

    // Score remaining valid passphrases on length, distinct chars, and classes.
    final hasLower = RegExp(r'[a-z]').hasMatch(trimmed);
    final hasUpper = RegExp(r'[A-Z]').hasMatch(trimmed);
    final hasDigit = RegExp(r'[0-9০-৯]').hasMatch(trimmed);
    final hasBangla = RegExp(r'[\u0980-\u09FF]').hasMatch(trimmed);
    final hasSymbolOrSpace = RegExp(r'[^a-zA-Z0-9\u0980-\u09FF]').hasMatch(
      trimmed,
    );

    var classes = 0;
    if (hasLower) classes++;
    if (hasUpper) classes++;
    if (hasDigit) classes++;
    if (hasBangla) classes += 2; // Larger Unicode alphabet (~90 chars)
    if (hasSymbolOrSpace) classes++;

    var points = 0.0;
    points += ((len - 10) / 14).clamp(0.0, 0.45);
    points += (distinct / 14).clamp(0.0, 0.30);
    points += (classes / 4).clamp(0.0, 0.25);
    final score = points.clamp(0.35, 1.0);

    final PassphraseStrength strength;
    if (score >= 0.80 && len >= 16) {
      strength = PassphraseStrength.strong;
    } else if (score >= 0.62) {
      strength = PassphraseStrength.good;
    } else {
      strength = PassphraseStrength.fair;
    }

    return PassphraseAssessment(strength: strength, score: score);
  }

  /// Generates a clean 5-word hyphenated passphrase from a bundled 256-word
  /// list (40 bits of pure diceware entropy, >= 22 characters).
  static String generateRandomPassphrase([Random? random]) {
    final rng = random ?? Random.secure();
    final words = List<String>.generate(
      5,
      (_) => kPassphraseWordList[rng.nextInt(kPassphraseWordList.length)],
    );
    return words.join('-');
  }
}
