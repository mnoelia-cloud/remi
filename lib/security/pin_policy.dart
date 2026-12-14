// Reglas del PIN de Remi: solo números, al menos 6, y nada demasiado obvio.
//
// "Obvio" = los patrones que más se usan en PIN de 6 a 8 dígitos: repeticiones,
// escaleras, bloques que se repiten, pares o tríos, líneas del teclado y
// fechas. Ningún PIN se guarda ni se registra al comprobarlo.

/// El PIN no cumple las reglas. [message] está en español para mostrarlo.
class PinRejectedException implements Exception {
  const PinRejectedException(this.message);

  final String message;

  @override
  String toString() => 'PinRejectedException: $message';
}

abstract final class PinPolicy {
  static const minLength = 6;
  static const maxLength = 16;

  /// Recomendación que se muestra al crear el PIN.
  static const recommendedLength = 8;

  static final _digits = RegExp(r'^[0-9]*$');

  /// `null` si el PIN sirve; si no, el motivo para mostrar.
  static String? problem(String pin) {
    if (!_digits.hasMatch(pin)) return 'El PIN solo lleva números.';
    if (pin.length < minLength) {
      return 'El PIN debe tener al menos $minLength dígitos.';
    }
    if (pin.length > maxLength) {
      return 'El PIN puede tener hasta $maxLength dígitos.';
    }
    if (isTooEasy(pin)) return 'Ese PIN es muy fácil de adivinar. Prueba otro.';
    if (looksLikeDate(pin)) return 'Ese PIN parece una fecha. Prueba otro.';
    return null;
  }

  /// Lanza [PinRejectedException] si el PIN no sirve.
  static void check(String pin) {
    final p = problem(pin);
    if (p != null) throw PinRejectedException(p);
  }

  /// Patrones obvios (solo dígitos):
  /// - escalera de paso fijo, dando la vuelta al 9: 000000, 123456, 987654,
  ///   789012, 135791, 246802;
  /// - un bloque que se repite: 121212, 123123, 12341234, 5205205;
  /// - pares o tríos: 112233, 111222, 998877, 11223344;
  /// - bloques de 2 o 3 cifras en progresión: 102030, 010203, 101112,
  ///   100200300;
  /// - líneas del teclado numérico: 147258, 159753, 789456, 123654, 963852.
  static bool isTooEasy(String pin) {
    if (pin.length < 2) return true;
    final d = [for (final c in pin.codeUnits) c - 48];
    return _isDigitStep(d) ||
        _isRepeatedBlock(d) ||
        _isRuns(d) ||
        _isBlockProgression(pin) ||
        _isKeypadLines(pin);
  }

  /// Fechas con año 19xx o 20xx, o con año de 2 cifras en 6 dígitos:
  /// - 6 dígitos: DDMMAA (150890), AAMMDD (900815), AAAAMM (199008) y
  ///   MMAAAA (081990);
  /// - 8 dígitos: DDMMAAAA (15081990), AAAAMMDD (19900815) y
  ///   MMDDAAAA (08151990).
  static bool looksLikeDate(String pin) {
    int n(int from, int to) => int.parse(pin.substring(from, to));
    bool day(int v) => v >= 1 && v <= 31;
    bool month(int v) => v >= 1 && v <= 12;
    bool year(int v) => v >= 1900 && v <= 2099;
    switch (pin.length) {
      case 6:
        return (day(n(0, 2)) && month(n(2, 4))) || // DDMMAA
            (month(n(2, 4)) && day(n(4, 6))) || // AAMMDD
            (year(n(0, 4)) && month(n(4, 6))) || // AAAAMM
            (month(n(0, 2)) && year(n(2, 6))); // MMAAAA
      case 8:
        return (day(n(0, 2)) && month(n(2, 4)) && year(n(4, 8))) ||
            (year(n(0, 4)) && month(n(4, 6)) && day(n(6, 8))) ||
            (month(n(0, 2)) && day(n(2, 4)) && year(n(4, 8)));
      default:
        return false;
    }
  }

  /// Cada cifra es la anterior más un paso fijo (módulo 10).
  static bool _isDigitStep(List<int> d) {
    final step = (d[1] - d[0]) % 10;
    for (var i = 2; i < d.length; i++) {
      if ((d[i] - d[i - 1]) % 10 != step) return false;
    }
    return true;
  }

  /// Periódico con periodo de como mucho la mitad del largo.
  static bool _isRepeatedBlock(List<int> d) {
    for (var k = 1; k <= d.length ~/ 2; k++) {
      var periodic = true;
      for (var i = k; i < d.length && periodic; i++) {
        if (d[i] != d[i - k]) periodic = false;
      }
      if (periodic) return true;
    }
    return false;
  }

  /// Todo son tramos de la misma cifra de 2 o más (112233, 111222, 448800).
  static bool _isRuns(List<int> d) {
    var run = 1;
    for (var i = 1; i < d.length; i++) {
      if (d[i] == d[i - 1]) {
        run++;
      } else {
        if (run < 2) return false;
        run = 1;
      }
    }
    return run >= 2;
  }

  /// Partido en bloques de 2 o 3 cifras (al menos 3 bloques), los números
  /// avanzan de a un paso fijo: 10 20 30, 01 02 03, 100 200 300.
  static bool _isBlockProgression(String pin) {
    for (final k in const [2, 3]) {
      if (pin.length % k != 0 || pin.length ~/ k < 3) continue;
      final v = [
        for (var i = 0; i < pin.length; i += k) int.parse(pin.substring(i, i + k)),
      ];
      final step = v[1] - v[0];
      var same = true;
      for (var i = 2; i < v.length && same; i++) {
        if (v[i] - v[i - 1] != step) same = false;
      }
      if (same) return true;
    }
    return false;
  }

  /// Líneas rectas de 3 en el teclado (filas, columnas y diagonales, en los
  /// dos sentidos).
  static const _lines = {
    '123', '456', '789', '147', '258', '369', '159', '357', //
    '321', '654', '987', '741', '852', '963', '951', '753',
  };

  /// El PIN entero son líneas del teclado pegadas: 147258, 159753, 789456.
  static bool _isKeypadLines(String pin) {
    if (pin.length % 3 != 0) return false;
    for (var i = 0; i < pin.length; i += 3) {
      if (!_lines.contains(pin.substring(i, i + 3))) return false;
    }
    return true;
  }
}
