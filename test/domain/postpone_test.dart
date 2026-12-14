import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/alerts.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';
import 'package:remi/domain/recurrence.dart';

Reminder rem(
  DateTime due, {
  ReminderType type = ReminderType.medicina,
  RepeatRule repeat = const RepeatRule(freq: RepeatFreq.diaria),
  bool allDay = false,
}) =>
    Reminder(
      id: 'r1',
      type: type,
      title: 'x',
      due: due,
      allDay: allDay,
      repeat: repeat,
      updatedAt: DateTime.utc(2026),
    );

void main() {
  group('postponeOccurrence', () {
    test('en algo que se repite guarda el ancla y mueve solo esta repetición', () {
      final r = rem(DateTime(2026, 12, 13, 8));
      final p = postponeOccurrence(r, DateTime(2026, 12, 13, 9));
      expect(p.due, DateTime(2026, 12, 13, 9));
      expect(p.allDay, isFalse);
      expect(p.anchorDue, DateTime(2026, 12, 13, 8));
      expect(p.anchorAllDay, isFalse);
      expect(p.isPostponed, isTrue);
      expect(p.seriesDue, DateTime(2026, 12, 13, 8));
      expect(p.repeat, r.repeat);
      expect(p.id, r.id);
    });

    test('varios pospuestos seguidos conservan la primera ancla', () {
      var r = rem(DateTime(2026, 12, 13, 8));
      r = postponeOccurrence(r, DateTime(2026, 12, 13, 9));
      r = postponeOccurrence(r, DateTime(2026, 12, 13, 20));
      r = postponeOccurrence(r, DateTime(2026, 12, 14, 9));
      expect(r.due, DateTime(2026, 12, 14, 9));
      expect(r.anchorDue, DateTime(2026, 12, 13, 8));
    });

    test('"todo el día" pospuesto a una hora recuerda que era de todo el día', () {
      final r = rem(DateTime(2026, 12, 19), type: ReminderType.factura,
          repeat: const RepeatRule(freq: RepeatFreq.mensual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 19, 20));
      expect(p.allDay, isFalse);
      expect(p.anchorAllDay, isTrue);
      expect(p.seriesAllDay, isTrue);
    });

    test('con allDay toma solo el día', () {
      final p = postponeOccurrence(rem(DateTime(2026, 12, 13, 8)), DateTime(2026, 12, 14, 17, 30), allDay: true);
      expect(p.due, DateTime(2026, 12, 14));
      expect(p.allDay, isTrue);
      expect(p.anchorDue, DateTime(2026, 12, 13, 8));
    });

    test('volver justo al ancla la borra', () {
      final r = rem(DateTime(2026, 12, 13, 8));
      final back = postponeOccurrence(postponeOccurrence(r, DateTime(2026, 12, 13, 9)), DateTime(2026, 12, 13, 8));
      expect(back.due, DateTime(2026, 12, 13, 8));
      expect(back.isPostponed, isFalse);
    });

    test('en algo que no se repite solo mueve due', () {
      final r = rem(DateTime(2026, 12, 13, 10), type: ReminderType.tarea, repeat: RepeatRule.none);
      final p = postponeOccurrence(r, DateTime(2026, 12, 13, 11));
      expect(p.due, DateTime(2026, 12, 13, 11));
      expect(p.anchorDue, isNull);
      expect(p.seriesDue, p.due);
    });
  });

  group('nextSeriesDue', () {
    test('diaria de las 08:00 pospuesta 1 h: mañana a las 08:00', () {
      final p = postponeOccurrence(rem(DateTime(2026, 12, 13, 8)), DateTime(2026, 12, 13, 9));
      expect(nextSeriesDue(p), DateTime(2026, 12, 14, 8));
    });

    test('anual del 13/12 pospuesta a mañana: el 13/12 del año próximo', () {
      final r = rem(DateTime(2026, 12, 13), type: ReminderType.fecha,
          repeat: const RepeatRule(freq: RepeatFreq.anual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 14, 9));
      expect(nextSeriesDue(p), DateTime(2027, 12, 13));
      expect(p.seriesAllDay, isTrue);
    });

    test('semanal pospuesta al día siguiente sigue en su día', () {
      // 2026-12-14 es lunes.
      final r = rem(DateTime(2026, 12, 14, 19), type: ReminderType.tarea,
          repeat: const RepeatRule(freq: RepeatFreq.semanal));
      final p = postponeOccurrence(r, DateTime(2026, 12, 15, 19));
      expect(nextSeriesDue(p), DateTime(2026, 12, 21, 19));
    });

    test('mensual del 31 pospuesta conserva el 31', () {
      final r = rem(DateTime(2027, 1, 31), type: ReminderType.factura,
          repeat: const RepeatRule(freq: RepeatFreq.mensual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2027, 2, 2), allDay: true);
      expect(nextSeriesDue(p), DateTime(2027, 2, 28));
    });

    test('sin repetición: null', () {
      expect(nextSeriesDue(rem(DateTime(2026, 12, 13), repeat: RepeatRule.none)), isNull);
    });
  });

  group('carryPostponeAnchor (editor)', () {
    final before = postponeOccurrence(rem(DateTime(2026, 12, 13, 8)), DateTime(2026, 12, 13, 9));

    Reminder edited({DateTime? due, bool? allDay, RepeatRule? repeat, String title = 'Pastillas'}) => Reminder(
          id: before.id,
          type: before.type,
          title: title,
          due: due ?? before.due,
          allDay: allDay ?? before.allDay,
          repeat: repeat ?? before.repeat,
          updatedAt: before.updatedAt,
        );

    test('sin tocar la fecha conserva el ancla', () {
      final e = carryPostponeAnchor(edited(title: 'Pastillas (azules)'), before);
      expect(e.anchorDue, DateTime(2026, 12, 13, 8));
      expect(e.title, 'Pastillas (azules)');
    });

    test('cambiar la fecha, la hora o "todo el día" a mano borra el ancla', () {
      expect(carryPostponeAnchor(edited(due: DateTime(2026, 12, 13, 10)), before).anchorDue, isNull);
      expect(carryPostponeAnchor(edited(allDay: true), before).anchorDue, isNull);
    });

    test('dejar de repetir borra el ancla', () {
      expect(carryPostponeAnchor(edited(repeat: RepeatRule.none), before).anchorDue, isNull);
    });

    test('nuevo o sin ancla: queda sin ancla', () {
      expect(carryPostponeAnchor(edited(), null).anchorDue, isNull);
      final plain = rem(DateTime(2026, 12, 13, 8));
      expect(carryPostponeAnchor(plain, plain).anchorDue, isNull);
    });
  });

  group('copyWith', () {
    test('conserva el ancla salvo con clearAnchor', () {
      final p = postponeOccurrence(rem(DateTime(2026, 12, 19), allDay: true), DateTime(2026, 12, 19, 20));
      expect(p.copyWith(title: 'otro').anchorDue, DateTime(2026, 12, 19));
      expect(p.copyWith(title: 'otro').anchorAllDay, isTrue);
      final cleared = p.copyWith(due: DateTime(2026, 12, 20), clearAnchor: true);
      expect(cleared.anchorDue, isNull);
      expect(cleared.anchorAllDay, isFalse);
    });
  });

  group('avisos de algo pospuesto', () {
    test('diaria pospuesta: hoy a la hora nueva, luego a las 08:00', () {
      final p = postponeOccurrence(rem(DateTime(2026, 12, 13, 8)), DateTime(2026, 12, 13, 9));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 13, 8, 30), maxCount: 3);
      expect([for (final a in alerts) a.at],
          [DateTime(2026, 12, 13, 9), DateTime(2026, 12, 14, 8), DateTime(2026, 12, 15, 8)]);
    });

    test('factura de todo el día pospuesta a las 20:00: el mes siguiente vuelve a las 9:00', () {
      final r = rem(DateTime(2026, 12, 19), type: ReminderType.factura,
          repeat: const RepeatRule(freq: RepeatFreq.mensual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 19, 20));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 19, 10), maxCount: 3);
      expect([for (final a in alerts) (a.at, a.kind)], [
        (DateTime(2026, 12, 19, 20), AlertKind.vencimiento),
        (DateTime(2027, 1, 16, 9), AlertKind.antes),
        (DateTime(2027, 1, 19, 9), AlertKind.vencimiento),
      ]);
    });

    test('cumpleaños pospuesto a mañana: el año próximo vuelve al 13/12', () {
      final r = rem(DateTime(2026, 12, 13), type: ReminderType.fecha,
          repeat: const RepeatRule(freq: RepeatFreq.anual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 14, 9));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 13, 12), maxCount: 3);
      // Hoy, a la hora pospuesta (no a las 8:00); el año próximo, las reglas de "fecha".
      expect([for (final a in alerts) a.at],
          [DateTime(2026, 12, 14, 9), DateTime(2027, 12, 10, 9), DateTime(2027, 12, 13, 8)]);
    });

    test('pospuesta una semana: un solo aviso, sin el de "3 días antes"', () {
      final r = rem(DateTime(2026, 12, 19), type: ReminderType.factura,
          repeat: const RepeatRule(freq: RepeatFreq.mensual), allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 26), allDay: true);
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 19, 10), maxCount: 2);
      expect([for (final a in alerts) (a.at, a.kind)], [
        (DateTime(2026, 12, 26, 9), AlertKind.vencimiento),
        (DateTime(2027, 1, 16, 9), AlertKind.antes),
      ]);
    });

    test('me deben pospuesto sigue insistiendo desde la hora nueva', () {
      final r = rem(DateTime(2026, 12, 13), type: ReminderType.meDeben, repeat: RepeatRule.none, allDay: true);
      final p = postponeOccurrence(r, DateTime(2026, 12, 13, 18));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 13, 12), maxCount: 2);
      expect([for (final a in alerts) (a.at, a.kind)], [
        (DateTime(2026, 12, 13, 18), AlertKind.vencimiento),
        (DateTime(2026, 12, 16, 9), AlertKind.insistir),
      ]);
    });

    test('algo que no se repite pospuesto por la tarde no se queda sin aviso', () {
      final r = rem(DateTime(2026, 12, 13, 15), type: ReminderType.fecha, repeat: RepeatRule.none);
      final p = postponeOccurrence(r, DateTime(2026, 12, 13, 16));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 13, 15, 1));
      expect([for (final a in alerts) a.at], [DateTime(2026, 12, 13, 16)]);
    });
  });
}
