import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/alerts.dart';
import 'package:remi/domain/models.dart';

Reminder rem(
  ReminderType type,
  DateTime due, {
  bool allDay = true,
  RepeatRule repeat = RepeatRule.none,
  List<int>? offsets,
  ReminderStatus status = ReminderStatus.activo,
  bool deleted = false,
}) =>
    Reminder(
      id: 'r1',
      type: type,
      title: 'x',
      due: due,
      allDay: allDay,
      repeat: repeat,
      alertOffsetsMinutes: offsets,
      status: status,
      deleted: deleted,
      updatedAt: DateTime.utc(2026),
    );

/// (hora, tipo) de cada aviso, para comparar fácil.
List<(DateTime, AlertKind)> plan(Reminder r, DateTime now, {int maxCount = 8}) =>
    [for (final a in plannedAlertsFor(r, now, maxCount: maxCount)) (a.at, a.kind)];

const antes = AlertKind.antes;
const dia = AlertKind.vencimiento;
const insistir = AlertKind.insistir;

void main() {
  final now = DateTime(2026, 12, 1, 12);

  test('hay avisos por defecto para los 8 tipos', () {
    for (final t in ReminderType.values) {
      expect(defaultOffsetsMinutes[t], isNotNull, reason: t.name);
      expect(defaultOffsetsMinutes[t], isNotEmpty, reason: t.name);
    }
  });

  group('fecha: 3 días antes a las 9:00 y el mismo día a las 8:00', () {
    test('todo el día', () {
      expect(plan(rem(ReminderType.fecha, DateTime(2026, 12, 12)), now), [
        (DateTime(2026, 12, 9, 9), antes),
        (DateTime(2026, 12, 12, 8), dia),
      ]);
    });

    test('con hora: también 9:00 y 8:00', () {
      expect(plan(rem(ReminderType.fecha, DateTime(2026, 12, 12, 21), allDay: false), now), [
        (DateTime(2026, 12, 9, 9), antes),
        (DateTime(2026, 12, 12, 8), dia),
      ]);
    });

    test('si las 8:00 ya pasaron pero su hora no, avisa a su hora', () {
      final today = DateTime(2026, 12, 12, 12);
      expect(plan(rem(ReminderType.fecha, DateTime(2026, 12, 12, 21), allDay: false), today),
          [(DateTime(2026, 12, 12, 21), dia)]);
      // Todo el día: el de las 8:00 ya pasó y no se reemplaza.
      expect(plan(rem(ReminderType.fecha, DateTime(2026, 12, 12)), today), isEmpty);
    });

    test('si la hora es antes de las 8:00, avisa a su hora', () {
      expect(plan(rem(ReminderType.fecha, DateTime(2026, 12, 12, 7), allDay: false), now), [
        (DateTime(2026, 12, 9, 9), antes),
        (DateTime(2026, 12, 12, 7), dia),
      ]);
    });
  });

  group('me deben: el día a las 9:00 y luego cada 3 días', () {
    test('a futuro', () {
      expect(plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12)), now), [
        (DateTime(2026, 12, 12, 9), dia),
        (DateTime(2026, 12, 15, 9), insistir),
        (DateTime(2026, 12, 18, 9), insistir),
        (DateTime(2026, 12, 21, 9), insistir),
        (DateTime(2026, 12, 24, 9), insistir),
        (DateTime(2026, 12, 27, 9), insistir),
        (DateTime(2026, 12, 30, 9), insistir),
        (DateTime(2027, 1, 2, 9), insistir),
      ]);
    });

    test('con hora, si las 9:00 ya pasaron: a su hora y luego insiste', () {
      final p = plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12, 18), allDay: false),
          DateTime(2026, 12, 12, 10), maxCount: 2);
      expect(p, [(DateTime(2026, 12, 12, 18), dia), (DateTime(2026, 12, 15, 9), insistir)]);
    });

    test('con hora: igual a las 9:00', () {
      final p = plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12, 18), allDay: false), now,
          maxCount: 2);
      expect(p, [(DateTime(2026, 12, 12, 9), dia), (DateTime(2026, 12, 15, 9), insistir)]);
    });

    test('vencido hace días: sigue insistiendo desde ahora', () {
      // Venció el 20/11; insistencias 23, 26, 29/11 ya pasaron.
      final p = plan(rem(ReminderType.meDeben, DateTime(2026, 11, 20)), now, maxCount: 3);
      expect(p, [
        (DateTime(2026, 12, 2, 9), insistir),
        (DateTime(2026, 12, 5, 9), insistir),
        (DateTime(2026, 12, 8, 9), insistir),
      ]);
    });

    test('vencido hace mucho tampoco se cuelga', () {
      final p = plan(rem(ReminderType.meDeben, DateTime(2020, 1, 1)), now, maxCount: 2);
      expect(p, hasLength(2));
      expect(p.every((a) => a.$1.isAfter(now) && a.$2 == insistir), isTrue);
      expect(p.first.$1.difference(now).inDays, lessThanOrEqualTo(3));
    });
  });

  group('debo: 2 días antes y el día', () {
    test('todo el día usa las 9:00', () {
      expect(plan(rem(ReminderType.debo, DateTime(2026, 12, 12)), now), [
        (DateTime(2026, 12, 10, 9), antes),
        (DateTime(2026, 12, 12, 9), dia),
      ]);
    });

    test('con hora usa su hora', () {
      expect(plan(rem(ReminderType.debo, DateTime(2026, 12, 12, 15, 30), allDay: false), now), [
        (DateTime(2026, 12, 10, 15, 30), antes),
        (DateTime(2026, 12, 12, 15, 30), dia),
      ]);
    });
  });

  test('factura: 3 días antes y el día', () {
    expect(plan(rem(ReminderType.factura, DateTime(2026, 12, 19)), now), [
      (DateTime(2026, 12, 16, 9), antes),
      (DateTime(2026, 12, 19, 9), dia),
    ]);
  });

  group('tarea y medicina: a la hora', () {
    test('tarea con hora', () {
      expect(plan(rem(ReminderType.tarea, DateTime(2026, 12, 12, 10, 30), allDay: false), now),
          [(DateTime(2026, 12, 12, 10, 30), dia)]);
    });

    test('tarea de todo el día a las 9:00', () {
      expect(plan(rem(ReminderType.tarea, DateTime(2026, 12, 12)), now), [(DateTime(2026, 12, 12, 9), dia)]);
    });

    test('medicina con hora', () {
      expect(plan(rem(ReminderType.medicina, DateTime(2026, 12, 2, 20), allDay: false), now),
          [(DateTime(2026, 12, 2, 20), dia)]);
    });
  });

  test('documento: 30 y 7 días antes', () {
    expect(plan(rem(ReminderType.documento, DateTime(2027, 1, 11)), now), [
      (DateTime(2026, 12, 12, 9), antes),
      (DateTime(2027, 1, 4, 9), antes),
    ]);
  });

  test('prestado: el día y luego cada semana', () {
    expect(plan(rem(ReminderType.prestado, DateTime(2026, 12, 14)), now, maxCount: 4), [
      (DateTime(2026, 12, 14, 9), dia),
      (DateTime(2026, 12, 21, 9), insistir),
      (DateTime(2026, 12, 28, 9), insistir),
      (DateTime(2027, 1, 4, 9), insistir),
    ]);
  });

  group('filtros y topes', () {
    test('solo avisos posteriores a now', () {
      // 3 días antes (29/11) ya pasó.
      expect(plan(rem(ReminderType.factura, DateTime(2026, 12, 2)), now), [(DateTime(2026, 12, 2, 9), dia)]);
      // Exactamente ahora tampoco.
      expect(plan(rem(ReminderType.tarea, now, allDay: false), now), isEmpty);
    });

    test('maxCount', () {
      expect(plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12)), now, maxCount: 3), hasLength(3));
      expect(plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12)), now, maxCount: 0), isEmpty);
    });

    test('hechos, archivados y borrados no avisan', () {
      final due = DateTime(2026, 12, 12);
      expect(plan(rem(ReminderType.factura, due, status: ReminderStatus.hecho), now), isEmpty);
      expect(plan(rem(ReminderType.factura, due, status: ReminderStatus.archivado), now), isEmpty);
      expect(plan(rem(ReminderType.factura, due, deleted: true), now), isEmpty);
    });

    test('ordenados y sin horas repetidas', () {
      final p = plannedAlertsFor(
          rem(ReminderType.tarea, DateTime(2026, 12, 12, 10), allDay: false, offsets: [0, 60, 0, 60]), now);
      expect([for (final a in p) a.at], [DateTime(2026, 12, 12, 9), DateTime(2026, 12, 12, 10)]);
      expect(p.every((a) => a.reminderId == 'r1'), isTrue);
    });
  });

  group('avisos propios', () {
    test('minutos antes de la hora', () {
      expect(plan(rem(ReminderType.tarea, DateTime(2026, 12, 12, 10, 30), allDay: false, offsets: [60]), now),
          [(DateTime(2026, 12, 12, 9, 30), antes)]);
    });

    test('todo el día: relativos a las 9:00', () {
      expect(plan(rem(ReminderType.factura, DateTime(2026, 12, 12), offsets: [24 * 60, 0]), now), [
        (DateTime(2026, 12, 11, 9), antes),
        (DateTime(2026, 12, 12, 9), dia),
      ]);
    });

    test('negativo es después', () {
      expect(plan(rem(ReminderType.tarea, DateTime(2026, 12, 12, 10), allDay: false, offsets: [-30]), now),
          [(DateTime(2026, 12, 12, 10, 30), insistir)]);
    });

    test('lista vacía: sin avisos, ni insistir', () {
      expect(plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12), offsets: const []), now), isEmpty);
    });

    test('me deben con avisos propios sigue insistiendo', () {
      final p = plan(rem(ReminderType.meDeben, DateTime(2026, 12, 12), offsets: [24 * 60]), now, maxCount: 3);
      expect(p, [
        (DateTime(2026, 12, 11, 9), antes),
        (DateTime(2026, 12, 15, 9), insistir),
        (DateTime(2026, 12, 18, 9), insistir),
      ]);
    });
  });

  group('repeticiones', () {
    test('medicina diaria sin marcar sigue avisando los días siguientes', () {
      final r = rem(ReminderType.medicina, DateTime(2026, 12, 1, 8),
          allDay: false, repeat: const RepeatRule(freq: RepeatFreq.diaria));
      final p = plan(r, now, maxCount: 3);
      expect(p, [
        (DateTime(2026, 12, 2, 8), dia),
        (DateTime(2026, 12, 3, 8), dia),
        (DateTime(2026, 12, 4, 8), dia),
      ]);
    });

    test('factura mensual: avisos de este mes y del siguiente', () {
      final r = rem(ReminderType.factura, DateTime(2026, 12, 19),
          repeat: const RepeatRule(freq: RepeatFreq.mensual));
      expect(plan(r, now, maxCount: 4), [
        (DateTime(2026, 12, 16, 9), antes),
        (DateTime(2026, 12, 19, 9), dia),
        (DateTime(2027, 1, 16, 9), antes),
        (DateTime(2027, 1, 19, 9), dia),
      ]);
    });

    test('mensual del 31 respeta el 31 al proyectar', () {
      final r = rem(ReminderType.tarea, DateTime(2027, 1, 31),
          repeat: const RepeatRule(freq: RepeatFreq.mensual));
      expect([for (final a in plan(r, now, maxCount: 3)) a.$1], [
        DateTime(2027, 1, 31, 9),
        DateTime(2027, 2, 28, 9),
        DateTime(2027, 3, 31, 9),
      ]);
    });

    test('respeta until', () {
      final r = rem(ReminderType.medicina, DateTime(2026, 12, 1, 8),
          allDay: false, repeat: RepeatRule(freq: RepeatFreq.diaria, until: DateTime(2026, 12, 3)));
      expect(plan(r, now), [(DateTime(2026, 12, 2, 8), dia), (DateTime(2026, 12, 3, 8), dia)]);
    });

    test('insistir se corta cuando empieza el siguiente vencimiento', () {
      final r = rem(ReminderType.meDeben, DateTime(2026, 12, 12),
          repeat: const RepeatRule(freq: RepeatFreq.mensual));
      final p = plan(r, now, maxCount: 20);
      final insist = [for (final a in p) if (a.$2 == insistir) a.$1];
      // 15, 18, 21, 24, 27 y 30 de diciembre; 2, 5, 8 y 11 de enero.
      expect(insist, hasLength(10));
      expect(insist.first, DateTime(2026, 12, 15, 9));
      expect(insist.last, DateTime(2027, 1, 11, 9));
      expect(p, contains((DateTime(2027, 1, 12, 9), dia)));
      expect(p, contains((DateTime(2027, 2, 12, 9), dia)));
    });

    test('ordenados por hora', () {
      final r = rem(ReminderType.documento, DateTime(2027, 1, 11),
          repeat: const RepeatRule(freq: RepeatFreq.semanal));
      final p = plannedAlertsFor(r, now, maxCount: 8);
      for (var i = 1; i < p.length; i++) {
        expect(p[i].at.isAfter(p[i - 1].at), isTrue);
      }
      expect(p, hasLength(8));
    });
  });
}
