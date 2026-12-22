// Plan de pagos desde una foto (fase 4). Recibe las palabras que leyó el OCR,
// con sus cajas, y arma la tabla de cuotas. Dart puro: no sabe de cámara ni de
// ML Kit. No conserva el nombre del socio ni el texto leído: solo cuotas, monto
// y fecha del préstamo y el total. Dueño: data-engineer.
import 'dart:math' as math;

import 'models.dart';

/// Una palabra leída por el OCR y su caja (en píxeles de la foto).
class OcrWord {
  const OcrWord(this.text, this.left, this.top, this.right, this.bottom);

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  /// Sin el texto: no va a los registros.
  @override
  String toString() => 'OcrWord($left, $top, $right, $bottom)';
}

/// Una cuota de la tabla. Lo que no se pudo leer queda en null.
class PlanRow {
  const PlanRow({
    required this.number,
    this.capitalCents,
    this.interestCents,
    this.installmentCents,
    this.month,
    this.year,
    this.problems = const [],
  });

  final int number;
  final int? capitalCents;
  final int? interestCents;
  final int? installmentCents;

  /// 1 a 12.
  final int? month;

  /// Lo deduce [validatePlan].
  final int? year;

  /// Textos para mostrar; vacío si la fila cuadra.
  final List<String> problems;

  /// Tiene lo mínimo para crear el recordatorio.
  bool get isComplete => (installmentCents ?? 0) > 0 && month != null && year != null;

  /// Copia con cambios. Un campo que se pasa como null queda en null (para que
  /// la pantalla pueda vaciarlo); el que no se pasa se conserva.
  PlanRow copyWith({
    int? number,
    Object? capitalCents = _keep,
    Object? interestCents = _keep,
    Object? installmentCents = _keep,
    Object? month = _keep,
    Object? year = _keep,
    List<String>? problems,
  }) =>
      PlanRow(
        number: number ?? this.number,
        capitalCents: identical(capitalCents, _keep) ? this.capitalCents : capitalCents as int?,
        interestCents: identical(interestCents, _keep) ? this.interestCents : interestCents as int?,
        installmentCents: identical(installmentCents, _keep) ? this.installmentCents : installmentCents as int?,
        month: identical(month, _keep) ? this.month : month as int?,
        year: identical(year, _keep) ? this.year : year as int?,
        problems: problems ?? this.problems,
      );

  /// Sin montos.
  @override
  String toString() => 'PlanRow($number, problems: ${problems.length})';
}

const Object _keep = Object();

/// La tabla leída.
class PaymentPlan {
  const PaymentPlan({
    this.rows = const [],
    this.loanCents,
    this.loanDate,
    this.totalCents,
    this.proposedDay = 1,
    this.problems = const [],
    this.readAt,
  });

  final List<PlanRow> rows;

  /// Cuándo se leyó la foto (lo pone [parsePaymentPlan] y [copyWith] lo
  /// conserva): contra este día [validatePlan] comprueba la fecha del préstamo.
  final DateTime? readAt;

  /// Monto del préstamo.
  final int? loanCents;
  final DateTime? loanDate;

  /// Fila "total": suma de las cuotas.
  final int? totalCents;

  /// Día del mes propuesto para todas las cuotas (1 a 31).
  final int proposedDay;

  /// Problemas de la tabla entera (los de cada fila están en la fila).
  final List<String> problems;

  bool get hasProblems => problems.isNotEmpty || rows.any((r) => r.problems.isNotEmpty);

  /// Como [PlanRow.copyWith].
  PaymentPlan copyWith({
    List<PlanRow>? rows,
    Object? loanCents = _keep,
    Object? loanDate = _keep,
    Object? totalCents = _keep,
    int? proposedDay,
    List<String>? problems,
  }) =>
      PaymentPlan(
        rows: rows ?? this.rows,
        loanCents: identical(loanCents, _keep) ? this.loanCents : loanCents as int?,
        loanDate: identical(loanDate, _keep) ? this.loanDate : loanDate as DateTime?,
        totalCents: identical(totalCents, _keep) ? this.totalCents : totalCents as int?,
        proposedDay: proposedDay ?? this.proposedDay,
        problems: problems ?? this.problems,
        readAt: readAt,
      );

  @override
  String toString() => 'PaymentPlan(rows: ${rows.length}, problems: ${problems.length})';
}

/// Margen por fila (capital + interés = cuota), en centavos.
const int _rowTolerance = 1;

/// Margen de las sumas: el redondeo de cada cuota deja unos centavos.
const int _sumTolerance = 100;

/// Límites para desconfiar de la fecha del préstamo (ver [validatePlan]).
const int _maxFirstGap = 3;
const int _maxLoanMonths = 6;
const Duration _maxLoanAhead = Duration(days: 31);

/// Arma la tabla. Las filas salen de la posición vertical de cada palabra (con
/// la inclinación corregida), no del orden en que llegan. Devuelve el plan ya
/// comprobado con [validatePlan].
PaymentPlan parsePaymentPlan(List<OcrWord> words, {required DateTime now}) {
  final boxes = [
    for (final w in words)
      if (w.text.trim().isNotEmpty) _Box(w),
  ];
  if (boxes.isEmpty) return validatePlan(PaymentPlan(proposedDay: now.day, readAt: now));

  final lines = _lines(boxes);
  final header = _findHeader(lines);

  // Filas de cuotas y fila del total.
  final data = <_Line>[];
  _Line? total;
  var firstData = lines.length;
  for (var i = header == null ? 0 : header + 1; i < lines.length; i++) {
    final line = lines[i];
    if (line.folded.contains('total')) {
      if (line.money.isNotEmpty) total ??= line;
      continue;
    }
    if (RegExp(r'monto|prestamo|tasa|fecha|socio').hasMatch(line.folded)) continue;
    final enough = line.money.length >= 2 || (line.money.isNotEmpty && line.month != null);
    if (!enough) continue;
    if (total != null) continue;
    if (data.isEmpty) firstData = i;
    data.add(line);
  }
  // Total sin la palabra: última fila sin mes ni número y con la mayor cifra.
  if (total == null && data.length > 2) {
    final last = data.last;
    final others = data.sublist(0, data.length - 1);
    final biggest = others.expand((l) => l.money).map((m) => m.cents).fold(0, math.max);
    if (last.month == null && last.money.length >= 2 && last.money.any((m) => m.cents > biggest * 2)) {
      total = last;
      data.removeLast();
    }
  }

  final columns = _columns(data, header == null ? null : lines[header]);

  final rows = <PlanRow>[];
  final read = [for (final l in data) _rowNumber(l, columns)];
  var previous = 0;
  for (var i = 0; i < data.length; i++) {
    var number = read[i] ?? previous + 1;
    // Un número mal leído no abre un hueco si el siguiente lo desmiente.
    final next = i + 1 < data.length ? read[i + 1] : null;
    if (number <= previous || number > previous + 24 || (next == previous + 2 && number != previous + 1)) {
      number = previous + 1;
    }
    previous = number;
    final cells = _assign(data[i].money, columns);
    rows.add(PlanRow(
      number: number,
      capitalCents: cells[0],
      interestCents: cells[1],
      installmentCents: cells[2],
      month: data[i].month,
    ));
  }

  int? totalCents;
  if (total != null) {
    final cells = _assign(total.money, columns);
    totalCents = cells[2] ?? (total.money.length == 1 ? total.money.first.cents : null);
  }

  final head = lines.sublist(0, header ?? (firstData < lines.length ? firstData : lines.length));
  final loanCents = _findLoan(head);
  final loanDate = _findDate(head);

  // Sin fecha del préstamo, el año de la primera cuota sale de hoy.
  if (loanDate == null) {
    final i = rows.indexWhere((r) => r.month != null);
    if (i >= 0) {
      final m = rows[i].month!;
      rows[i] = rows[i].copyWith(year: m >= now.month - 1 ? now.year : now.year + 1);
    }
  }

  return validatePlan(PaymentPlan(
    rows: rows,
    loanCents: loanCents,
    loanDate: loanDate,
    totalCents: totalCents,
    proposedDay: loanDate?.day ?? now.day,
    readAt: now,
  ));
}

/// Vuelve a comprobar el plan (después de corregirlo a mano): recalcula los
/// problemas y el año de cada cuota.
///
/// Los años salen de la fecha del préstamo (una primera cuota de un mes anterior
/// al del préstamo es del año siguiente) y suben al pasar de diciembre a enero.
/// Sin fecha del préstamo se parte del año de la primera fila que lo tenga. Un
/// mes mal leído en una fila no arrastra a las demás.
///
/// La fecha del préstamo se comprueba porque de ella salen los años: si la
/// cuota 1 cae a más de [_maxFirstGap] meses del préstamo, o si (con
/// [PaymentPlan.readAt]) el préstamo es de más de [_maxLoanAhead] en el futuro
/// o de más de [_maxLoanMonths] meses atrás, se avisa en la tabla. Lo último
/// no se distingue de un préstamo ya empezado, así que es solo un aviso para
/// revisar el año; los años leídos no se cambian.
PaymentPlan validatePlan(PaymentPlan plan) {
  final rows = plan.rows;
  // Mes de la primera cuota según la mayoría de las filas.
  final base = rows.isEmpty ? 0 : rows.first.number;
  final votes = <int, int>{};
  for (final r in rows) {
    if (r.month == null) continue;
    final start = (r.month! - 1 - (r.number - base)) % 12 + 1;
    votes[start] = (votes[start] ?? 0) + 1;
  }
  int? startMonth;
  var best = 0;
  votes.forEach((month, count) {
    if (count > best) {
      best = count;
      startMonth = month;
    }
  });

  int? startYear;
  int? firstGap; // meses entre el préstamo y la cuota 1
  final loan = plan.loanDate;
  if (startMonth != null) {
    if (loan != null) {
      // La tabla puede no empezar en la cuota 1 (foto cortada): el año se
      // cuenta desde la cuota 1.
      final first = (startMonth! - 1 - (base - 1)) % 12 + 1;
      firstGap = (first - loan.month) % 12;
      final firstYear = first < loan.month ? loan.year + 1 : loan.year;
      startYear = firstYear + (first - 1 + base - 1) ~/ 12;
    } else {
      for (final r in rows) {
        if (r.year == null) continue;
        startYear = r.year! - (startMonth! - 1 + r.number - base) ~/ 12;
        break;
      }
    }
  }

  final checked = <PlanRow>[];
  for (final r in rows) {
    final problems = <String>[];
    if (r.capitalCents == null) problems.add('Falta el capital');
    if (r.interestCents == null) problems.add('Falta el interés');
    if ((r.installmentCents ?? 0) <= 0) problems.add('Falta la cuota');
    if (r.capitalCents != null &&
        r.interestCents != null &&
        r.installmentCents != null &&
        (r.capitalCents! + r.interestCents! - r.installmentCents!).abs() > _rowTolerance) {
      problems.add('Capital más interés no da la cuota');
    }
    int? year = r.year;
    if (r.month == null) {
      problems.add('Falta el mes');
    } else if (startMonth != null) {
      // Mes y año que le tocan por su número de cuota.
      final index = startMonth! - 1 + r.number - base;
      final expected = index % 12 + 1;
      if (r.month != expected) problems.add('El mes no sigue al de las otras cuotas');
      if (startYear != null) {
        var diff = r.month! - expected;
        if (diff > 6) diff -= 12;
        if (diff < -6) diff += 12;
        year = startYear + (index + diff) ~/ 12;
      }
    }
    checked.add(r.copyWith(year: year, problems: List.unmodifiable(problems)));
  }

  final problems = <String>[];
  if (rows.isEmpty) problems.add('No se encontraron cuotas en la foto');
  for (var i = 1; i < rows.length; i++) {
    if (rows[i].number != rows[i - 1].number + 1) {
      problems.add('Parece que faltan cuotas en la tabla');
      break;
    }
  }
  if (rows.isNotEmpty && rows.first.number != 1) problems.add('La tabla no empieza en la cuota 1');
  if (loan == null) problems.add('No se leyó la fecha del préstamo: revisa el año y el día');
  if (firstGap != null && firstGap > _maxFirstGap) {
    problems.add('La primera cuota queda a más de 3 meses del préstamo: revisa la fecha');
  }
  final at = plan.readAt;
  if (loan != null && at != null) {
    final today = DateTime(at.year, at.month, at.day);
    if (loan.isAfter(today.add(_maxLoanAhead))) {
      problems.add('La fecha del préstamo es futura: revisa el año');
    } else if (loan.isBefore(DateTime(at.year, at.month - _maxLoanMonths, at.day))) {
      problems.add('El préstamo tiene más de 6 meses: comprueba que el año esté bien');
    }
  }

  int? sum(int? Function(PlanRow) of) {
    var total = 0;
    for (final r in rows) {
      final v = of(r);
      if (v == null) return null;
      total += v;
    }
    return total;
  }

  final installments = sum((r) => r.installmentCents);
  final capital = sum((r) => r.capitalCents);
  if (plan.totalCents == null) {
    problems.add('No se leyó la fila del total');
  } else if (installments != null && (installments - plan.totalCents!).abs() > _sumTolerance) {
    problems.add('La suma de las cuotas no coincide con el total');
  }
  if (plan.loanCents == null) {
    problems.add('No se leyó el monto del préstamo');
  } else if (capital != null && (capital - plan.loanCents!).abs() > _sumTolerance) {
    problems.add('La suma del capital no coincide con el monto del préstamo');
  }

  return plan.copyWith(
    rows: List.unmodifiable(checked),
    proposedDay: plan.proposedDay.clamp(1, 31),
    problems: List.unmodifiable(problems),
  );
}

/// Un recordatorio por cuota: deuda ("Debo" o "Me deben") o factura sin
/// repetición, de todo el día, el día [day] (el último del mes si no existe).
/// Las filas sin cuota, mes o año ([PlanRow.isComplete]) se saltan. El título es
/// "[title] (cuota 3/12)".
List<Reminder> planReminders(
  PaymentPlan plan, {
  required ReminderType type,
  required String currency,
  String? personId,
  required String title,
  required int day,
  required String Function() newId,
  required DateTime now,
}) {
  if (!type.hasAmount) throw ArgumentError.value(type, 'type', 'debe ser deuda o factura');
  final count = plan.rows.fold(plan.rows.length, (n, r) => math.max(n, r.number));
  final name = title.trim().isEmpty ? 'Cuota' : title.trim();
  final d = day.clamp(1, 31);
  return [
    for (final r in plan.rows)
      if (r.isComplete)
        Reminder(
          id: newId(),
          type: type,
          title: '$name (cuota ${r.number}/$count)',
          due: DateTime(r.year!, r.month!, math.min(d, DateTime(r.year!, r.month! + 1, 0).day)),
          allDay: true,
          amountCents: r.installmentCents,
          currency: currency,
          personId: personId,
          listName: type == ReminderType.factura ? 'Casa' : 'Dinero',
          updatedAt: now,
        ),
  ];
}

// --- Lectura de la tabla ---------------------------------------------------

class _Box {
  _Box(OcrWord w)
      : text = w.text.trim(),
        left = w.left,
        right = w.right,
        x = (w.left + w.right) / 2,
        y = (w.top + w.bottom) / 2,
        height = math.max(1, w.bottom - w.top).toDouble();

  String text;
  double left;
  double right;
  double x;
  final double y;
  final double height;

  /// Posición vertical y horizontal con la inclinación corregida.
  double row = 0;
  double col = 0;
}

class _Money {
  _Money(this.cents, this.x);
  final int cents;
  final double x;
}

class _Line {
  _Line(this.boxes) {
    folded = _fold(boxes.map((b) => b.text).join(' '));
    for (final b in boxes) {
      final month = _monthOf(b.text);
      if (month != null) this.month = month;
      final cents = _moneyOf(b.text);
      if (cents != null) money.add(_Money(cents, b.col));
    }
  }

  final List<_Box> boxes;
  late final String folded;
  int? month;
  final List<_Money> money = [];
}

/// Inclinación (pendiente) que mejor alinea las palabras en filas.
double _slope(List<_Box> boxes, double height) {
  var best = 0.0;
  var bestScore = -1.0;
  final sigma = height * 0.3;
  for (var i = 0; i <= 100; i++) {
    // 0, +0.004, -0.004, ... hasta ±0.2: a igual puntaje gana la menor.
    final s = ((i + 1) ~/ 2) * (i.isOdd ? 0.004 : -0.004);
    var score = 0.0;
    for (var a = 0; a < boxes.length; a++) {
      for (var b = a + 1; b < boxes.length; b++) {
        final dx = boxes[b].x - boxes[a].x;
        if (dx.abs() < 2 * height) continue;
        final dy = (boxes[b].y - boxes[a].y - s * dx) / sigma;
        if (dy.abs() < 3) score += math.exp(-dy * dy);
      }
    }
    if (score > bestScore + 1e-9) {
      bestScore = score;
      best = s;
    }
  }
  return best;
}

List<_Line> _lines(List<_Box> boxes) {
  final heights = [for (final b in boxes) b.height]..sort();
  final height = heights[heights.length ~/ 2];
  final s = _slope(boxes, height);
  for (final b in boxes) {
    b.row = b.y - s * b.x;
    b.col = b.x + s * b.y;
  }
  boxes.sort((a, b) => a.row.compareTo(b.row));
  final groups = <List<_Box>>[];
  var mean = 0.0;
  for (final b in boxes) {
    if (groups.isEmpty || b.row - mean > height * 0.6) {
      groups.add([b]);
      mean = b.row;
    } else {
      groups.last.add(b);
      mean += (b.row - mean) / groups.last.length;
    }
  }
  return [
    for (final g in groups) _Line(_joinSplit(g..sort((a, b) => a.col.compareTo(b.col)), height)),
  ];
}

/// Une celdas partidas ("45." "678,90", "DICIEM" "BRE").
List<_Box> _joinSplit(List<_Box> line, double height) {
  final out = <_Box>[];
  for (final b in line) {
    if (out.isNotEmpty) {
      final a = out.last;
      if (b.left - a.right < height * 0.9 && _joins(a.text, b.text)) {
        a
          ..text = a.text + b.text
          ..right = b.right
          ..x = (a.left + b.right) / 2
          ..col = (a.col + b.col) / 2;
        continue;
      }
    }
    out.add(b);
  }
  return out;
}

bool _joins(String a, String b) {
  final digits = RegExp(r'\d');
  if (digits.hasMatch(a) && digits.hasMatch(b)) {
    if (a.contains('/') || b.contains('/')) return false;
    if (RegExp(r'[.,]$').hasMatch(a) || RegExp(r'^[.,]').hasMatch(b)) return true;
    // Sin decimales todavía y sigue un grupo de miles o los decimales.
    return !RegExp(r'[.,][\dOo]{2}$').hasMatch(a) && RegExp(r'^\d{3}([.,]\d+)+$').hasMatch(b);
  }
  final letters = RegExp(r'^[A-Za-z0-9]+$');
  if (!letters.hasMatch(a) || !letters.hasMatch(b) || _monthOf(a) != null || _monthOf(b) != null) return false;
  return _monthOf(a + b) != null;
}

const List<String> _monthNames = [
  'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio', 'julio', 'agosto',
  'septiembre', 'octubre', 'noviembre', 'diciembre',
];

/// Mes de una palabra, tolerando errores del OCR; null si no es un mes.
int? _monthOf(String word) {
  var s = _fold(word).replaceAll(RegExp(r'^[^a-z0-9]+|[^a-z0-9]+$'), '');
  if (RegExp('[a-z]').allMatches(s).length < 2) return null;
  s = s.replaceAll('0', 'o').replaceAll('1', 'i').replaceAll('5', 's').replaceAll('8', 'b');
  if (s == 'setiembre') return 9;
  final exact = _monthNames.indexOf(s);
  if (exact >= 0) return exact + 1;
  if (s.length == 3 || s == 'sept') {
    final i = _monthNames.indexWhere((m) => m.startsWith(s.substring(0, 3)));
    return i < 0 ? null : i + 1;
  }
  if (s.length < 4) return null;
  final near = [
    for (var i = 0; i < 12; i++)
      if (_distance(s, _monthNames[i]) <= (_monthNames[i].length >= 7 ? 2 : 1)) i + 1,
  ];
  return near.length == 1 ? near.first : null;
}

int _distance(String a, String b) {
  var row = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final next = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final change = row[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1);
      next[j] = math.min(change, math.min(row[j], next[j - 1]) + 1);
    }
    row = next;
  }
  return row[b.length];
}

/// Cambia las letras que el OCR confunde con dígitos, si la palabra es un número.
String? _digitsOf(String word) {
  var s = word.replaceAll(RegExp(r'\s'), '').replaceAll('\$', '');
  s = s.replaceFirst(RegExp(r'[.,]?-+$'), '').replaceFirst(RegExp(r'^[|:;]+|[|:;]+$'), '');
  // Sin ningún dígito de verdad no es un número.
  if (!RegExp(r'\d').hasMatch(s)) return null;
  s = s
      .replaceAll(RegExp('[OoDQ]'), '0')
      .replaceAll(RegExp(r'[lIi|!]'), '1')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
  if (!RegExp(r"^[\d.,']+$").hasMatch(s)) return null;
  return s;
}

/// Centavos de una cifra en formato argentino ("1.234.567,00"), aunque el OCR
/// haya cambiado puntos por comas. Null si no parece un monto (p. ej. "12").
int? _moneyOf(String word) {
  var s = _digitsOf(word);
  if (s == null) return null;
  s = s.replaceAll("'", '.').replaceFirst(RegExp(r'^[.,]+'), '').replaceFirst(RegExp(r'[.,]+$'), '');
  if (s.isEmpty) return null;
  final last = s.lastIndexOf(RegExp('[.,]'));
  var decimals = '00';
  var whole = s;
  if (last >= 0) {
    final tail = s.substring(last + 1);
    if (tail.length <= 2) {
      decimals = tail.padRight(2, '0');
      whole = s.substring(0, last);
    }
  } else if (s.length < 3) {
    return null;
  }
  whole = whole.replaceAll(RegExp('[.,]'), '');
  if (whole.isEmpty || whole.length > 12) return null;
  return int.parse(whole) * 100 + int.parse(decimals);
}

/// Fila con los nombres de las columnas.
int? _findHeader(List<_Line> lines) {
  for (var i = 0; i < lines.length; i++) {
    final t = lines[i].folded;
    final names = [t.contains('capital'), t.contains('inter'), t.contains('cuota')].where((x) => x).length;
    if (names >= 2 && lines[i].money.isEmpty) return i;
  }
  return null;
}

/// Centros de las columnas capital, interés y cuota. Null si no se conocen.
List<double?> _columns(List<_Line> data, _Line? header) {
  final full = [for (final l in data) if (l.money.length == 3) l];
  if (full.isNotEmpty) {
    return [
      for (var i = 0; i < 3; i++) full.fold(0.0, (sum, l) => sum + l.money[i].x) / full.length,
    ];
  }
  final out = <double?>[null, null, null];
  if (header != null) {
    for (final b in header.boxes) {
      final t = _fold(b.text);
      if (t.contains('capital')) out[0] = b.col;
      if (t.contains('inter')) out[1] = b.col;
    }
    for (final b in header.boxes) {
      // La "cuota" de "N.º de cuota" queda a la izquierda del capital.
      if (_fold(b.text).contains('cuota') && (out[0] == null || b.col > out[0]!)) out[2] = b.col;
    }
  }
  return out;
}

/// Reparte las cifras de una fila en capital, interés y cuota.
List<int?> _assign(List<_Money> money, List<double?> columns) {
  final out = <int?>[null, null, null];
  if (columns.every((c) => c == null)) {
    for (var i = 0; i < money.length && i < 3; i++) {
      out[i] = money[i].cents;
    }
    return out;
  }
  final distance = List<double>.filled(3, double.infinity);
  for (final m in money) {
    var column = -1;
    var best = double.infinity;
    for (var i = 0; i < 3; i++) {
      if (columns[i] == null) continue;
      final d = (m.x - columns[i]!).abs();
      if (d < best) {
        best = d;
        column = i;
      }
    }
    if (column >= 0 && best < distance[column]) {
      distance[column] = best;
      out[column] = m.cents;
    }
  }
  return out;
}

/// Número de cuota: un entero chico a la izquierda de las cifras.
int? _rowNumber(_Line line, List<double?> columns) {
  final limit = line.money.isEmpty ? double.infinity : line.money.first.x;
  final capital = columns[0] ?? limit;
  for (final b in line.boxes) {
    if (b.col >= math.min(limit, capital)) break;
    final s = _digitsOf(b.text.replaceFirst(RegExp(r'[.°º)]+$'), ''));
    if (s != null && s.length <= 3 && int.tryParse(s) != null) return int.parse(s);
  }
  return null;
}

/// Monto del préstamo: la mayor cifra de la fila que lo nombra (o de la de abajo).
int? _findLoan(List<_Line> head) {
  for (var i = 0; i < head.length; i++) {
    if (!RegExp(r'monto|prestamo|importe').hasMatch(head[i].folded)) continue;
    for (var j = i; j <= i + 1 && j < head.length; j++) {
      final values = [
        for (final b in head[j].boxes)
          if (!b.text.contains('%') && !RegExp(r'\d[/-]\d').hasMatch(b.text))
            if (_moneyOf(b.text) case final cents? when cents >= 100000) cents,
      ];
      if (values.isNotEmpty) return values.reduce(math.max);
    }
  }
  return null;
}

/// Fecha del préstamo: "20/11/2026", "20-11-26" o "20 de noviembre de 2026".
DateTime? _findDate(List<_Line> head) {
  final ordered = [
    ...head.where((l) => l.folded.contains('fecha')),
    ...head.where((l) => !l.folded.contains('fecha')),
  ];
  for (final line in ordered) {
    final text = line.folded.replaceAllMapped(RegExp(r'\s*([/\-.])\s*'), (m) => m[1]!);
    final numeric = RegExp(r'(?<![\d.,])([0-3o]?[\do])[/\-.]([01o]?[\do])[/\-.](2[o0]\d\d|\d\d)(?![\d.,])')
        .firstMatch(text.replaceAllMapped(RegExp(r'(?<=[\d/\-.])o|o(?=[\d/\-.])'), (_) => '0'));
    if (numeric != null) {
      final date = _date(numeric[1]!, int.tryParse(numeric[2]!.replaceAll('o', '0')), numeric[3]!);
      if (date != null) return date;
    }
    final written = RegExp(r'(\d{1,2})\s+(?:de\s+)?([a-z]+)\.?\s+(?:de\s+|del\s+)?(\d{4})').firstMatch(line.folded);
    if (written != null) {
      final date = _date(written[1]!, _monthOf(written[2]!), written[3]!);
      if (date != null) return date;
    }
  }
  return null;
}

DateTime? _date(String day, int? month, String year) {
  final d = int.tryParse(day.replaceAll('o', '0'));
  var y = int.tryParse(year.replaceAll('o', '0'));
  if (d == null || y == null || month == null) return null;
  if (y < 100) y += 2000;
  if (month < 1 || month > 12 || d < 1 || d > DateTime(y, month + 1, 0).day) return null;
  return DateTime(y, month, d);
}

String _fold(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûñ';
  const to = 'aaaaeeeeiiiioooouuuun';
  final out = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    var c = s[i].toLowerCase();
    if (c.length != 1) c = s[i];
    final at = from.indexOf(c);
    out.write(at < 0 ? c : to[at]);
  }
  return out.toString();
}
