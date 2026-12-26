import 'dart:math';
import 'dart:typed_data';

/// Generates, formats, and normalizes 128-bit random recovery codes using
/// Crockford Base32 (`0123456789ABCDEFGHJKMNPQRSTVWXYZ`, omitting ambiguous
/// `I`, `L`, `O`, `U`), displayed in 6 groups (`4-4-4-4-5-5` = 26 chars = 130
/// bits, carrying full 128-bit entropy).
abstract final class RecoveryCode {
  static const String alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';
  static const int entropyBytes = 16; // 128 bits
  static const int normalizedLength = 26;
  static const List<int> groupSizes = [4, 4, 4, 4, 5, 5];

  /// Generates a fresh 128-bit random recovery code formatted with hyphens.
  static String generate([Random? random]) {
    final rng = random ?? Random.secure();
    final bytes = Uint8List(entropyBytes);
    for (var i = 0; i < entropyBytes; i++) {
      bytes[i] = rng.nextInt(256);
    }
    return formatFromBytes(bytes);
  }

  /// Encodes 16 bytes (128 bits) to 26 Crockford Base32 characters grouped as
  /// `XXXX-XXXX-XXXX-XXXX-XXXXX-XXXXX`.
  static String formatFromBytes(Uint8List bytes) {
    if (bytes.length != entropyBytes) {
      throw ArgumentError.value(
        bytes.length,
        'bytes',
        'Recovery code requires exactly $entropyBytes bytes (128 bits)',
      );
    }
    final buffer = StringBuffer();
    var bitBuffer = 0;
    var bitsInBuffer = 0;
    for (final byte in bytes) {
      bitBuffer = (bitBuffer << 8) | byte;
      bitsInBuffer += 8;
      while (bitsInBuffer >= 5) {
        bitsInBuffer -= 5;
        final idx = (bitBuffer >> bitsInBuffer) & 0x1F;
        buffer.write(alphabet[idx]);
      }
    }
    if (bitsInBuffer > 0) {
      final idx = (bitBuffer << (5 - bitsInBuffer)) & 0x1F;
      buffer.write(alphabet[idx]);
    }
    return formatGroups(buffer.toString());
  }

  /// Splits a 26-character normalized recovery code into 6 hyphenated groups.
  static String formatGroups(String raw) {
    final clean = normalize(raw);
    if (clean.length != normalizedLength) return clean;
    final parts = <String>[];
    var offset = 0;
    for (final size in groupSizes) {
      parts.add(clean.substring(offset, offset + size));
      offset += size;
    }
    return parts.join('-');
  }

  /// Splits a formatted or raw recovery code into its 6 groups (or empty list
  /// if invalid length).
  static List<String> splitGroups(String input) {
    final clean = normalize(input);
    if (clean.length != normalizedLength) return const [];
    final parts = <String>[];
    var offset = 0;
    for (final size in groupSizes) {
      parts.add(clean.substring(offset, offset + size));
      offset += size;
    }
    return parts;
  }

  /// Strips whitespace/hyphens, uppercases, and applies Crockford Base32
  /// typo normalization (`I`/`L` -> `1`, `O` -> `0`).
  static String normalize(String input) {
    final upper = input.toUpperCase();
    final out = StringBuffer();
    for (var i = 0; i < upper.length; i++) {
      final ch = upper[i];
      if (ch == '-' || ch == ' ' || ch == '\n' || ch == '\r' || ch == '\t') {
        continue;
      }
      if (ch == 'I' || ch == 'L') {
        out.write('1');
      } else if (ch == 'O') {
        out.write('0');
      } else {
        out.write(ch);
      }
    }
    return out.toString();
  }

  /// Returns true if [input] normalizes to 26 valid Crockford Base32 chars.
  static bool isValidFormat(String input) {
    final clean = normalize(input);
    if (clean.length != normalizedLength) return false;
    for (var i = 0; i < clean.length; i++) {
      if (!alphabet.contains(clean[i])) return false;
    }
    return true;
  }

  /// Picks two distinct 0-based group indices for the setup confirmation check.
  static (int, int) pickConfirmationIndices([Random? random]) {
    final rng = random ?? Random.secure();
    final first = rng.nextInt(groupSizes.length);
    var second = rng.nextInt(groupSizes.length - 1);
    if (second >= first) second++;
    return first < second ? (first, second) : (second, first);
  }
}
