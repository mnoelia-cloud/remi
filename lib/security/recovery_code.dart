// Código de recuperación: 24 caracteres al azar (120 bits) en base32 de
// Crockford, sin I, L, O ni U para que se lea y se escriba bien a mano.
import 'dart:math';

import 'key_crypto.dart' show sameSecret;

abstract final class RecoveryCode {
  /// Alfabeto base32 de Crockford.
  static const alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// Caracteres del código (5 bits cada uno: 120 bits).
  static const length = 24;

  /// Se muestra en grupos de 4: `7KQ2-M9XD-…`.
  static const groupSize = 4;

  /// Código nuevo, normalizado (sin guiones).
  static String generate([Random? random]) {
    final r = random ?? Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < length; i++) {
      buf.write(alphabet[r.nextInt(alphabet.length)]);
    }
    return buf.toString();
  }

  /// `ABCD-EFGH-…` para mostrarlo.
  static String format(String normalized) {
    final groups = <String>[];
    for (var i = 0; i < normalized.length; i += groupSize) {
      groups.add(normalized.substring(i, min(i + groupSize, normalized.length)));
    }
    return groups.join('-');
  }

  /// Acepta minúsculas, espacios y guiones, y confunde a propósito O→0 e
  /// I/L→1. Devuelve `null` si no es un código bien formado.
  static String? normalize(String input) {
    final buf = StringBuffer();
    for (final rune in input.toUpperCase().runes) {
      var c = String.fromCharCode(rune);
      if (c == ' ' || c == '-' || c == '\t' || c == '\n' || c == '\r') continue;
      if (c == 'O') c = '0';
      if (c == 'I' || c == 'L') c = '1';
      if (!alphabet.contains(c)) return null;
      buf.write(c);
    }
    final out = buf.toString();
    return out.length == length ? out : null;
  }

  /// Compara lo escrito con el código esperado (normalizado), en tiempo
  /// constante.
  static bool matches(String typed, String expectedNormalized) {
    final n = normalize(typed);
    if (n == null) return false;
    return sameSecret(n, expectedNormalized);
  }
}
