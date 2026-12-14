// Lector mínimo del atributo `d` de un <path> SVG, para dibujar con código los
// iconos y la calavera de la maqueta (docs/plan-remi.html) sin archivos de imagen.
import 'dart:ui';

/// Convierte el atributo `d` de un `<path>` SVG en un [Path].
///
/// Admite M, L, H, V, C, S, Q, T, A y Z, absolutos y relativos, con números
/// pegados ("-5.3", ".5.5") y banderas de arco compactas ("011").
/// Lanza [FormatException] si la ruta no es válida.
Path parseSvgPath(String d) {
  final path = Path();
  final t = _Tokens(d);
  var cur = Offset.zero;
  var start = Offset.zero;
  Offset? lastCubic; // segundo punto de control del último C/S
  Offset? lastQuad; // punto de control del último Q/T
  String? cmd;

  while (true) {
    t.skipSeparators();
    if (t.done) break;
    if (t.atCommand) {
      cmd = t.readCommand();
    } else if (cmd == null) {
      throw FormatException('La ruta SVG no empieza con un comando', d, t.i);
    }
    final c = cmd;
    final rel = c == c.toLowerCase();
    final base = rel ? cur : Offset.zero;
    Offset point() => base + Offset(t.number(), t.number());
    var keepCubic = false;
    var keepQuad = false;

    switch (c.toUpperCase()) {
      case 'M':
        cur = start = point();
        path.moveTo(cur.dx, cur.dy);
        // Los pares que siguen a un M son líneas.
        cmd = rel ? 'l' : 'L';
      case 'L':
        cur = point();
        path.lineTo(cur.dx, cur.dy);
      case 'H':
        final x = t.number();
        cur = Offset(rel ? cur.dx + x : x, cur.dy);
        path.lineTo(cur.dx, cur.dy);
      case 'V':
        final y = t.number();
        cur = Offset(cur.dx, rel ? cur.dy + y : y);
        path.lineTo(cur.dx, cur.dy);
      case 'C':
        final c1 = point();
        final c2 = point();
        cur = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, cur.dx, cur.dy);
        lastCubic = c2;
        keepCubic = true;
      case 'S':
        final c1 = lastCubic == null ? cur : cur * 2 - lastCubic;
        final c2 = point();
        cur = point();
        path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, cur.dx, cur.dy);
        lastCubic = c2;
        keepCubic = true;
      case 'Q':
        final q = point();
        cur = point();
        path.quadraticBezierTo(q.dx, q.dy, cur.dx, cur.dy);
        lastQuad = q;
        keepQuad = true;
      case 'T':
        final q = lastQuad == null ? cur : cur * 2 - lastQuad;
        cur = point();
        path.quadraticBezierTo(q.dx, q.dy, cur.dx, cur.dy);
        lastQuad = q;
        keepQuad = true;
      case 'A':
        final rx = t.number().abs();
        final ry = t.number().abs();
        final rotation = t.number();
        final largeArc = t.flag();
        final sweep = t.flag();
        final end = point();
        if (rx == 0 || ry == 0) {
          path.lineTo(end.dx, end.dy);
        } else {
          // En SVG, sweep = 1 gira en el sentido de los ángulos positivos, que con
          // el eje Y hacia abajo es el sentido de las agujas del reloj.
          path.arcToPoint(
            end,
            radius: Radius.elliptical(rx, ry),
            rotation: rotation,
            largeArc: largeArc,
            clockwise: sweep,
          );
        }
        cur = end;
      case 'Z':
        path.close();
        cur = start;
        cmd = null; // Z no lleva números.
      default:
        throw FormatException('Comando SVG no admitido: $c', d, t.i);
    }
    if (!keepCubic) lastCubic = null;
    if (!keepQuad) lastQuad = null;
  }
  return path;
}

class _Tokens {
  _Tokens(this.s);

  final String s;
  int i = 0;

  static const _commands = 'MmLlHhVvCcSsQqTtAaZz';

  bool get done => i >= s.length;

  bool get atCommand => !done && _commands.contains(s[i]);

  void skipSeparators() {
    while (!done) {
      final ch = s.codeUnitAt(i);
      // espacio, coma, tabulador, saltos de línea
      if (ch == 0x20 || ch == 0x2C || ch == 0x09 || ch == 0x0A || ch == 0x0D) {
        i++;
      } else {
        break;
      }
    }
  }

  String readCommand() => s[i++];

  double number() {
    skipSeparators();
    final from = i;
    if (!done && (s[i] == '-' || s[i] == '+')) i++;
    var digits = false;
    while (!done && _isDigit(s.codeUnitAt(i))) {
      i++;
      digits = true;
    }
    if (!done && s[i] == '.') {
      i++;
      while (!done && _isDigit(s.codeUnitAt(i))) {
        i++;
        digits = true;
      }
    }
    if (digits && !done && (s[i] == 'e' || s[i] == 'E')) {
      final mark = i;
      i++;
      if (!done && (s[i] == '-' || s[i] == '+')) i++;
      var expDigits = false;
      while (!done && _isDigit(s.codeUnitAt(i))) {
        i++;
        expDigits = true;
      }
      if (!expDigits) i = mark;
    }
    if (!digits) throw FormatException('Se esperaba un número', s, from);
    return double.parse(s.substring(from, i));
  }

  bool flag() {
    skipSeparators();
    if (done || (s[i] != '0' && s[i] != '1')) {
      throw FormatException('Se esperaba 0 o 1', s, i);
    }
    return s[i++] == '1';
  }

  static bool _isDigit(int c) => c >= 0x30 && c <= 0x39;
}
