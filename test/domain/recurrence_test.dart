import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/recurrence.dart';

/// Aplica [nextOccurrence] [times] veces seguidas.
List<DateTime?> chain(RepeatRule rule, DateTime from, int times) {
  final out = <DateTime?>[];
  DateTime? cur = from;
  for (var i = 0; i < times && cur != null; i++) {
    cur = nextOccurrence(rule, cur);
    out.add(cur);
  }
  return out;
}

void main() {
  group('sin repetición', () {
    test('ninguna devuelve null', () {
      expect(nextOccurrence(RepeatRule.none, DateTime(2026, 12, 12)), isNull);
    });
  });

  group('diaria', () {
    test('cada día, conservando la hora', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.diaria), DateTime(2026, 12, 12, 8)),
        DateTime(2026, 12, 13, 8),
      );
    });

    test('cada 3 días, cruzando el fin de año', () {
      const rule = RepeatRule(freq: RepeatFreq.diaria, interval: 3);
      expect(nextOccurrence(rule, DateTime(2026, 12, 30, 20, 15)), DateTime(2027, 1, 2, 20, 15));
    });

    test('intervalo 0 o negativo cuenta como 1', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.diaria, interval: 0), DateTime(2026, 12, 12)),
        DateTime(2026, 12, 13),
      );
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.diaria, interval: -4), DateTime(2026, 12, 12)),
        DateTime(2026, 12, 13),
      );
    });

    test('conserva segundos y minutos', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.diaria), DateTime(2026, 12, 12, 23, 59, 30)),
        DateTime(2026, 12, 13, 23, 59, 30),
      );
    });
  });

  group('semanal', () {
    // 2026-12-12 es sábado; 2026-12-14 es lunes.
    test('sin días: el mismo día de la semana siguiente', () {
      expect(DateTime(2026, 12, 12).weekday, DateTime.saturday);
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.semanal), DateTime(2026, 12, 12, 9)),
        DateTime(2026, 12, 19, 9),
      );
    });

    test('sin días, cada 2 semanas', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.semanal, interval: 2), DateTime(2026, 12, 12)),
        DateTime(2026, 12, 26),
      );
    });

    test('lunes, miércoles y viernes', () {
      const rule = RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 3, 5]);
      expect(nextOccurrence(rule, DateTime(2026, 12, 14, 7)), DateTime(2026, 12, 16, 7));
      expect(nextOccurrence(rule, DateTime(2026, 12, 16, 7)), DateTime(2026, 12, 18, 7));
      expect(nextOccurrence(rule, DateTime(2026, 12, 18, 7)), DateTime(2026, 12, 21, 7));
    });

    test('desde un día que no está en la lista, el siguiente que sí', () {
      const rule = RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 3, 5]);
      expect(nextOccurrence(rule, DateTime(2026, 12, 15)), DateTime(2026, 12, 16)); // martes → miércoles
      expect(nextOccurrence(rule, DateTime(2026, 12, 19)), DateTime(2026, 12, 21)); // sábado → lunes
    });

    test('días sin ordenar, repetidos o inválidos', () {
      const rule = RepeatRule(freq: RepeatFreq.semanal, weekdays: [5, 0, 3, 3, 9]);
      expect(nextOccurrence(rule, DateTime(2026, 12, 14)), DateTime(2026, 12, 16));
      expect(nextOccurrence(rule, DateTime(2026, 12, 18)), DateTime(2026, 12, 23));
    });

    test('domingo a domingo', () {
      const rule = RepeatRule(freq: RepeatFreq.semanal, weekdays: [7]);
      expect(nextOccurrence(rule, DateTime(2026, 12, 13)), DateTime(2026, 12, 20));
    });

    test('cada 2 semanas con días: salta a la semana que toca', () {
      const rule = RepeatRule(freq: RepeatFreq.semanal, interval: 2, weekdays: [1, 5]);
      expect(nextOccurrence(rule, DateTime(2026, 12, 14)), DateTime(2026, 12, 18)); // misma semana
      expect(nextOccurrence(rule, DateTime(2026, 12, 18)), DateTime(2026, 12, 28)); // 2 semanas después
    });
  });

  group('mensual', () {
    test('mismo día del mes siguiente, cruzando el año', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.mensual), DateTime(2026, 12, 11, 9)),
        DateTime(2027, 1, 11, 9),
      );
    });

    test('el 31 cae el último día de los meses cortos', () {
      const rule = RepeatRule(freq: RepeatFreq.mensual);
      expect(nextOccurrence(rule, DateTime(2027, 1, 31)), DateTime(2027, 2, 28));
      expect(nextOccurrence(rule, DateTime(2028, 1, 31)), DateTime(2028, 2, 29)); // bisiesto
      expect(nextOccurrence(rule, DateTime(2027, 3, 31)), DateTime(2027, 4, 30));
    });

    test('con dayOfMonth 31 vuelve al 31 después de febrero', () {
      const rule = RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 31);
      expect(chain(rule, DateTime(2027, 1, 31, 8), 5), [
        DateTime(2027, 2, 28, 8),
        DateTime(2027, 3, 31, 8),
        DateTime(2027, 4, 30, 8),
        DateTime(2027, 5, 31, 8),
        DateTime(2027, 6, 30, 8),
      ]);
    });

    test('con dayOfMonth 30 y 29, en años normales y bisiestos', () {
      expect(chain(const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 30), DateTime(2027, 1, 30), 2),
          [DateTime(2027, 2, 28), DateTime(2027, 3, 30)]);
      expect(chain(const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 29), DateTime(2027, 1, 29), 2),
          [DateTime(2027, 2, 28), DateTime(2027, 3, 29)]);
      expect(chain(const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 29), DateTime(2028, 1, 29), 2),
          [DateTime(2028, 2, 29), DateTime(2028, 3, 29)]);
    });

    test('cada 3 meses', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.mensual, interval: 3), DateTime(2026, 11, 30)),
        DateTime(2027, 2, 28),
      );
    });

    test('si el día fijo aún no llegó este mes, es este mes', () {
      const rule = RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 20);
      expect(nextOccurrence(rule, DateTime(2026, 12, 5)), DateTime(2026, 12, 20));
      expect(nextOccurrence(rule, DateTime(2026, 12, 20)), DateTime(2027, 1, 20));
      expect(nextOccurrence(rule, DateTime(2026, 12, 25)), DateTime(2027, 1, 20));
    });
  });

  group('anual', () {
    test('mismo día del año siguiente', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.anual), DateTime(2026, 12, 12, 8)),
        DateTime(2027, 12, 12, 8),
      );
    });

    test('cada 2 años', () {
      expect(
        nextOccurrence(const RepeatRule(freq: RepeatFreq.anual, interval: 2), DateTime(2026, 3, 1)),
        DateTime(2028, 3, 1),
      );
    });

    test('29 de febrero: el 28 en años normales', () {
      expect(nextOccurrence(const RepeatRule(freq: RepeatFreq.anual), DateTime(2028, 2, 29)),
          DateTime(2029, 2, 28));
    });

    test('29 de febrero con el día fijo vuelve al 29 en el bisiesto', () {
      final rule = pinDayOfMonth(const RepeatRule(freq: RepeatFreq.anual), DateTime(2028, 2, 29));
      expect(chain(rule, DateTime(2028, 2, 29), 4), [
        DateTime(2029, 2, 28),
        DateTime(2030, 2, 28),
        DateTime(2031, 2, 28),
        DateTime(2032, 2, 29),
      ]);
    });
  });

  group('until', () {
    test('el día de until cuenta entero', () {
      final rule = RepeatRule(freq: RepeatFreq.diaria, until: DateTime(2026, 12, 14));
      expect(nextOccurrence(rule, DateTime(2026, 12, 13, 20)), DateTime(2026, 12, 14, 20));
      expect(nextOccurrence(rule, DateTime(2026, 12, 14, 20)), isNull);
    });

    test('mensual hasta fin de marzo', () {
      final rule = RepeatRule(
          freq: RepeatFreq.mensual, dayOfMonth: 31, until: DateTime(2027, 3, 31));
      expect(chain(rule, DateTime(2027, 1, 31), 3), [DateTime(2027, 2, 28), DateTime(2027, 3, 31), null]);
    });

    test('until anterior a la fecha devuelve null', () {
      final rule = RepeatRule(freq: RepeatFreq.semanal, until: DateTime(2026, 1, 1));
      expect(nextOccurrence(rule, DateTime(2026, 12, 12)), isNull);
    });
  });

  group('pinDayOfMonth', () {
    test('fija el día en mensual y anual si falta', () {
      expect(pinDayOfMonth(const RepeatRule(freq: RepeatFreq.mensual), DateTime(2027, 1, 31)).dayOfMonth, 31);
      expect(pinDayOfMonth(const RepeatRule(freq: RepeatFreq.anual), DateTime(2028, 2, 29)).dayOfMonth, 29);
    });

    test('no toca reglas que ya lo tienen ni otras frecuencias', () {
      const monthly = RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 5);
      expect(pinDayOfMonth(monthly, DateTime(2027, 1, 31)), monthly);
      const daily = RepeatRule(freq: RepeatFreq.diaria, interval: 2);
      expect(pinDayOfMonth(daily, DateTime(2027, 1, 31)), daily);
    });

    test('conserva el resto de la regla', () {
      final until = DateTime(2027, 12, 31);
      final pinned = pinDayOfMonth(
          RepeatRule(freq: RepeatFreq.mensual, interval: 2, until: until), DateTime(2027, 1, 30));
      expect(pinned, RepeatRule(freq: RepeatFreq.mensual, interval: 2, dayOfMonth: 30, until: until));
    });
  });
}
