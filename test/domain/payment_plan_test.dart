import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/payment_plan.dart';

// Tablas INVENTADAS: ningún dato viene de una foto real.

const meses = [
  'ENERO', 'FEBRERO', 'MARZO', 'ABRIL', 'MAYO', 'JUNIO', 'JULIO', 'AGOSTO',
  'SEPTIEMBRE', 'OCTUBRE', 'NOVIEMBRE', 'DICIEMBRE',
];

final now = DateTime(2026, 11, 25);

String money(int cents) {
  final s = (cents ~/ 100).toString();
  final b = StringBuffer();
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return '$b,${(cents % 100).toString().padLeft(2, '0')}';
}

/// Palabra con su caja: [x] es el centro, [y] el centro de la fila.
OcrWord word(String text, double x, double y) {
  final w = text.length * 9.0;
  return OcrWord(text, x - w / 2, y - 10, x + w / 2, y + 10);
}

const colN = 60.0, colCapital = 200.0, colInterest = 340.0, colCuota = 480.0, colFecha = 640.0;

/// Préstamo inventado: capital fijo y 3 % sobre el saldo.
List<(int, int, int)> amounts(int n, int loan) {
  final capital = (loan / n).round();
  var left = loan;
  return [
    for (var i = 0; i < n; i++)
      () {
        final interest = (left * 0.03).round();
        left -= capital;
        return (capital, interest, capital + interest);
      }(),
  ];
}

List<OcrWord> table(
  int n, {
  int loan = 9000000,
  String date = '20/11/2026',
  int firstMonth = 12,
  bool total = true,
  bool header = true,
}) {
  final rows = amounts(n, loan);
  return [
    word('AÑO', 60, 20), word('2026', 140, 20),
    word('SOCIO:', 60, 50), word('Fulano', 160, 50), word('Inventado', 260, 50),
    word('MONTO', 60, 80), word('DEL', 120, 80), word('PRÉSTAMO', 200, 80), word('\$', 300, 80),
    word(money(loan), 380, 80),
    word('FECHA', 60, 110), word('DEL', 120, 110), word('PRÉSTAMO', 200, 110), word(date, 380, 110),
    word('TASA', 60, 140), word('3,00%', 160, 140),
    if (header) ...[
      word('N°', colN - 20, 180), word('CUOTA', colN + 30, 180), word('CAPITAL', colCapital, 180),
      word('INTERÉS', colInterest, 180), word('CUOTA', colCuota, 180), word('FECHA', colFecha, 180),
      word('FIRMA', 760, 180),
    ],
    for (var i = 0; i < n; i++) ...[
      word('${i + 1}', colN, 220.0 + 34 * i),
      word(money(rows[i].$1), colCapital, 220.0 + 34 * i),
      word(money(rows[i].$2), colInterest, 220.0 + 34 * i),
      word(money(rows[i].$3), colCuota, 220.0 + 34 * i),
      word(meses[(firstMonth - 1 + i) % 12], colFecha, 220.0 + 34 * i),
    ],
    if (total) ...[
      word('TOTAL', colN, 220.0 + 34 * n),
      word(money(rows.fold(0, (s, r) => s + r.$1)), colCapital, 220.0 + 34 * n),
      word(money(rows.fold(0, (s, r) => s + r.$2)), colInterest, 220.0 + 34 * n),
      word(money(rows.fold(0, (s, r) => s + r.$3)), colCuota, 220.0 + 34 * n),
    ],
  ];
}

PaymentPlan parse(List<OcrWord> words) => parsePaymentPlan(words, now: now);

/// Cambia el texto de la palabra [from] (la primera que coincida).
List<OcrWord> replace(List<OcrWord> words, String from, String to) {
  final i = words.indexWhere((w) => w.text == from);
  expect(i, isNonNegative);
  final w = words[i];
  return [...words]..[i] = OcrWord(to, w.left, w.top, w.right, w.bottom);
}

List<OcrWord> rotate(List<OcrWord> words, double angle) => [
      for (final w in words)
        () {
          final x = (w.left + w.right) / 2, y = (w.top + w.bottom) / 2;
          final nx = x * cos(angle) - y * sin(angle);
          final ny = x * sin(angle) + y * cos(angle);
          final hw = (w.right - w.left) / 2, hh = (w.bottom - w.top) / 2;
          return OcrWord(w.text, nx - hw, ny - hh, nx + hw, ny + hh);
        }(),
    ];

void expectTable(PaymentPlan plan, int n, {int loan = 9000000}) {
  final expected = amounts(n, loan);
  expect(plan.rows.length, n);
  for (var i = 0; i < n; i++) {
    final r = plan.rows[i];
    expect(r.number, i + 1);
    expect(r.capitalCents, expected[i].$1);
    expect(r.interestCents, expected[i].$2);
    expect(r.installmentCents, expected[i].$3);
    expect(r.month, (11 + i) % 12 + 1);
    expect(r.year, 2026 + (11 + i) ~/ 12);
    expect(r.problems, isEmpty);
  }
}

void main() {
  for (final n in [6, 12, 18, 24]) {
    test('tabla de $n cuotas', () {
      final plan = parse(table(n));
      expectTable(plan, n);
      expect(plan.loanCents, 9000000);
      expect(plan.loanDate, DateTime(2026, 11, 20));
      expect(plan.totalCents, amounts(n, 9000000).fold<int>(0, (s, r) => s + r.$3));
      expect(plan.proposedDay, 20);
      expect(plan.problems, isEmpty);
      expect(plan.hasProblems, isFalse);
    });
  }

  test('capital que no divide justo (redondeo de centavos)', () {
    final plan = parse(table(18, loan: 10000000));
    expect(plan.problems, isEmpty);
    expect(plan.rows.every((r) => r.problems.isEmpty), isTrue);
  });

  test('palabras en cualquier orden', () {
    expectTable(parse(table(12)..shuffle(Random(7))), 12);
  });

  for (final angle in [0.035, -0.05, 0.1]) {
    test('tabla inclinada $angle rad', () {
      final plan = parse(rotate(table(18), angle)..shuffle(Random(3)));
      expectTable(plan, 18);
      expect(plan.problems, isEmpty);
    });
  }

  test('celdas partidas y errores típicos del OCR', () {
    final base = table(6, loan: 6000000);
    final rows = amounts(6, 6000000);
    var words = replace(base, money(rows[0].$1), '1O.OOO,OO'); // O por 0
    words = replace(words, money(rows[1].$1), '10,000.00'); // coma por punto
    words = replace(words, money(rows[2].$1), '1O.000.00');
    words = replace(words, 'MARZO', 'MARZ0');
    words = replace(words, '3', '3.');
    // "10.000,00" partido en dos.
    final i = words.lastIndexWhere((w) => w.text == money(rows[3].$1));
    final w = words[i];
    final mid = (w.left + w.right) / 2;
    words = [...words]
      ..removeAt(i)
      ..add(OcrWord('10.', w.left, w.top, mid - 2, w.bottom))
      ..add(OcrWord('000,00', mid + 2, w.top, w.right, w.bottom));
    // Mes partido.
    final m = words.indexWhere((w) => w.text == 'FEBRERO');
    final f = words[m];
    words = [...words]
      ..removeAt(m)
      ..add(OcrWord('FEBR', f.left, f.top, f.left + 36, f.bottom))
      ..add(OcrWord('ERO', f.left + 40, f.top, f.right, f.bottom));
    final plan = parse(words);
    expectTable(plan, 6, loan: 6000000);
    expect(plan.problems, isEmpty);
  });

  test('una cifra mal leída marca la fila y las sumas', () {
    final rows = amounts(12, 9000000);
    final bad = money(rows[4].$3 + 10000);
    final plan = parse(replace(table(12), money(rows[4].$3), bad));
    expect(plan.rows[4].problems, contains('Capital más interés no da la cuota'));
    expect(plan.rows[3].problems, isEmpty);
    expect(plan.problems, contains('La suma de las cuotas no coincide con el total'));

    // Corregida a mano, deja de marcarse.
    final fixed = validatePlan(plan.copyWith(rows: [
      for (final r in plan.rows) r.number == 5 ? r.copyWith(installmentCents: rows[4].$3) : r,
    ]));
    expect(fixed.hasProblems, isFalse);
  });

  test('una celda ilegible queda vacía y no corre las columnas', () {
    final rows = amounts(6, 9000000);
    final plan = parse(replace(table(6), money(rows[2].$2), '~~~'));
    final r = plan.rows[2];
    expect(r.capitalCents, rows[2].$1);
    expect(r.interestCents, isNull);
    expect(r.installmentCents, rows[2].$3);
    expect(r.problems, contains('Falta el interés'));
  });

  test('un mes mal leído no corre los años', () {
    final plan = parse(replace(table(18), 'MARZO', 'MAYO'));
    expect(plan.rows[3].problems, contains('El mes no sigue al de las otras cuotas'));
    expect(plan.rows[4].year, 2027);
    expect(plan.rows.last.year, 2028);
  });

  test('número de cuota mal leído no abre huecos', () {
    final plan = parse(replace(table(12), '3', '8'));
    expect([for (final r in plan.rows) r.number], List.generate(12, (i) => i + 1));
  });

  test('sin total, sin fecha y sin encabezado', () {
    final plan = parse(table(6, total: false, header: false, date: 'xx'));
    expect(plan.rows.length, 6);
    expect(plan.totalCents, isNull);
    expect(plan.loanDate, isNull);
    expect(plan.proposedDay, now.day);
    expect(plan.rows.first.year, 2026);
    expect(plan.rows[1].year, 2027);
    expect(plan.problems, contains('No se leyó la fila del total'));
    expect(plan.problems, contains('No se leyó la fecha del préstamo: revisa el año y el día'));
  });

  test('fecha escrita con letras', () {
    final words = table(6)..removeWhere((w) => w.text == '20/11/2026');
    words.addAll([
      word('20', 330, 110), word('de', 360, 110), word('noviembre', 440, 110),
      word('de', 510, 110), word('2026', 560, 110),
    ]);
    expect(parse(words).loanDate, DateTime(2026, 11, 20));
  });

  test('primera cuota en enero tras un préstamo de diciembre', () {
    final plan = parse(table(6, date: '30/12/2026', firstMonth: 1));
    expect(plan.rows.first.year, 2027);
    expect(plan.proposedDay, 30);
  });

  test('sin palabras', () {
    final plan = parse(const []);
    expect(plan.rows, isEmpty);
    expect(plan.problems, contains('No se encontraron cuotas en la foto'));
  });

  test('ni el nombre ni los montos salen en toString o en los problemas', () {
    final plan = parse(replace(table(6), 'TOTAL', 'x'));
    final text = '$plan ${plan.rows} ${plan.problems} ${plan.rows.expand((r) => r.problems)}';
    expect(text, isNot(contains('Fulano')));
    expect(text, isNot(contains('000')));
    expect(const OcrWord('Fulano', 0, 0, 1, 1).toString(), isNot(contains('Fulano')));
  });

  group('fecha del préstamo sospechosa', () {
    const far = 'La primera cuota queda a más de 3 meses del préstamo: revisa la fecha';
    const future = 'La fecha del préstamo es futura: revisa el año';
    const old = 'El préstamo tiene más de 6 meses: comprueba que el año esté bien';

    test('año anterior leído', () {
      expect(parse(table(6, date: '20/11/2025')).problems, [old]);
    });

    test('año posterior leído', () {
      expect(parse(table(6, date: '20/11/2028')).problems, [future]);
    });

    test('primera cuota lejos del préstamo', () {
      expect(parse(table(6, date: '20/07/2026')).problems, [far]);
      expect(parse(table(6, date: '20/09/2026')).problems, isEmpty);
    });

    test('sigue avisando tras corregir a mano, y deja de avisar al arreglar la fecha', () {
      final plan = validatePlan(parse(table(6, date: '20/11/2025')).copyWith(totalCents: null));
      expect(plan.problems, contains(old));
      final fixed = validatePlan(plan.copyWith(loanDate: DateTime(2026, 11, 20)));
      expect(fixed.problems, isNot(contains(old)));
      expect(fixed.rows.first.year, 2026);
    });

    test('tabla que empieza en la cuota 13: los años salen de la cuota 1', () {
      final plan = validatePlan(PaymentPlan(
        loanDate: DateTime(2026, 11, 20),
        rows: const [PlanRow(number: 13, month: 12), PlanRow(number: 14, month: 1)],
      ));
      expect([for (final r in plan.rows) r.year], [2027, 2028]);
      expect(plan.problems, isNot(contains(far)));
    });
  });

  group('planReminders', () {
    var n = 0;
    String newId() => 'id-${n++}';

    test('una deuda por cuota, con día recortado en meses cortos', () {
      n = 0;
      final plan = parse(table(6, date: '31/01/2027', firstMonth: 2));
      final list = planReminders(plan,
          type: ReminderType.debo, currency: 'ARS', personId: 'p1', title: 'Préstamo', day: 31, newId: newId, now: now);
      expect(list.length, 6);
      expect(list.map((r) => r.due), [
        DateTime(2027, 2, 28), DateTime(2027, 3, 31), DateTime(2027, 4, 30),
        DateTime(2027, 5, 31), DateTime(2027, 6, 30), DateTime(2027, 7, 31),
      ]);
      expect(list.first.title, 'Préstamo (cuota 1/6)');
      expect(list.first.amountCents, amounts(6, 9000000).first.$3);
      expect(list.first.personId, 'p1');
      expect(list.first.listName, 'Dinero');
      expect(list.every((r) => r.allDay && !r.repeat.repeats && r.type == ReminderType.debo), isTrue);
      expect(list.map((r) => r.id).toSet().length, 6);
    });

    test('salta las filas incompletas', () {
      final plan = parse(table(6));
      final edited = validatePlan(plan.copyWith(rows: [
        plan.rows.first.copyWith(installmentCents: null),
        ...plan.rows.skip(1),
      ]));
      final list = planReminders(edited,
          type: ReminderType.factura, currency: 'ARS', title: '', day: 10, newId: newId, now: now);
      expect(list.length, 5);
      expect(list.first.title, 'Cuota (cuota 2/6)');
    });

    test('solo tipos con monto', () {
      expect(
        () => planReminders(const PaymentPlan(),
            type: ReminderType.tarea, currency: 'ARS', title: 't', day: 1, newId: newId, now: now),
        throwsArgumentError,
      );
    });
  });
}
