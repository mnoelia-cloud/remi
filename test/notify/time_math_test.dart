import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/time_math.dart';

void main() {
  group('próxima medianoche', () {
    test('a cualquier hora del día es la de mañana', () {
      expect(nextMidnight(DateTime(2026, 12, 13, 15, 42)), DateTime(2026, 12, 14));
      expect(nextMidnight(DateTime(2026, 12, 13, 23, 59, 59)), DateTime(2026, 12, 14));
    });

    test('justo a las 00:00 es la del día siguiente', () {
      expect(nextMidnight(DateTime(2026, 12, 13)), DateTime(2026, 12, 14));
    });

    test('fin de mes, fin de año y bisiesto', () {
      expect(nextMidnight(DateTime(2026, 11, 30, 12)), DateTime(2026, 12, 1));
      expect(nextMidnight(DateTime(2026, 12, 31, 23)), DateTime(2027, 1, 1));
      expect(nextMidnight(DateTime(2028, 2, 28, 8)), DateTime(2028, 2, 29));
      expect(nextMidnight(DateTime(2027, 2, 28, 8)), DateTime(2027, 3, 1));
    });

    test('siempre cae a las 00:00 y después de ahora', () {
      var t = DateTime(2026, 1, 1, 7, 13);
      for (var i = 0; i < 400; i++) {
        final m = nextMidnight(t);
        expect(m.isAfter(t), isTrue);
        expect([m.hour, m.minute, m.second], [0, 0, 0]);
        t = DateTime(t.year, t.month, t.day + 1, 7, 13);
      }
    });
  });

  group('próximas 8:00', () {
    test('hoy si todavía no llegó', () {
      expect(nextAt(DateTime(2026, 12, 13, 0, 0), 8), DateTime(2026, 12, 13, 8));
      expect(nextAt(DateTime(2026, 12, 13, 7, 59), 8), DateTime(2026, 12, 13, 8));
    });

    test('mañana si ya pasó o es justo ahora', () {
      expect(nextAt(DateTime(2026, 12, 13, 8), 8), DateTime(2026, 12, 14, 8));
      expect(nextAt(DateTime(2026, 12, 31, 9), 8), DateTime(2027, 1, 1, 8));
    });
  });

  test('días de calendario', () {
    expect(calendarDays(DateTime(2026, 12, 13, 23, 59), DateTime(2026, 12, 14, 0, 1)), 1);
    expect(calendarDays(DateTime(2026, 12, 13, 9), DateTime(2026, 12, 13, 22)), 0);
    expect(calendarDays(DateTime(2026, 12, 13), DateTime(2026, 12, 10)), -3);
    expect(calendarDays(DateTime(2026, 12, 31), DateTime(2027, 1, 1)), 1);
  });

  test('hora y clave de pared', () {
    expect(hhmm(DateTime(2026, 1, 2, 8, 5)), '08:05');
    expect(wallKey(DateTime(2026, 1, 2, 3, 4, 5)), '2026-01-02T03:04:05');
    expect(localDay(DateTime(2026, 1, 2, 3, 4, 5)), DateTime(2026, 1, 2));
  });

  test('hora de pared exacta para el payload: ida y vuelta, sin ":"', () {
    for (final t in [
      DateTime(2026, 12, 14, 20, 30),
      DateTime(2026, 3, 1, 0, 0, 59, 123, 456),
      DateTime.utc(2026, 12, 14, 9),
      DateTime(1969, 12, 31, 23),
    ]) {
      final text = encodeWall(t);
      expect(text, isNot(contains(':')));
      final back = decodeWall(text)!;
      expect(back, t);
      expect(back.isUtc, t.isUtc);
    }
    for (final bad in ['', 'z', 'abc', '12:30', '1e5', '99999999999999999999']) {
      expect(decodeWall(bad), isNull, reason: bad);
    }
  });
}
