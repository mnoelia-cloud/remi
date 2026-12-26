import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/alerts.dart';
import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';
import 'package:remi/domain/quick_parse.dart';
import 'package:remi/domain/today.dart';

const daily = RepeatRule(freq: RepeatFreq.diaria);

Reminder med({
  DateTime? due,
  List<int> times = const [480, 960, 1320], // 08:00, 16:00, 22:00
  RepeatRule repeat = daily,
  int units = 1,
  int warn = 5,
}) =>
    Reminder(
      id: 'm',
      type: ReminderType.medicina,
      title: 'Pastillas',
      due: due ?? DateTime(2026, 12, 20, 8),
      repeat: repeat,
      doseTimes: times,
      doseUnits: units,
      stockWarnDays: warn,
      updatedAt: DateTime.utc(2000),
    );

DoseEntry entry(DoseKind kind, int units, int stampHour, {DateTime? at, String id = ''}) => DoseEntry(
      id: id.isEmpty ? '$kind$stampHour' : id,
      reminderId: 'm',
      at: at ?? DateTime(2026, 12, 20, stampHour),
      kind: kind,
      units: units,
      updatedAt: DateTime.utc(2026, 12, 20, stampHour),
    );

void main() {
  test('normalizeDoseTimes: ordena, quita repetidos y valores imposibles', () {
    expect(normalizeDoseTimes([1200, 480, 480, -1, 1440]), [480, 1200]);
  });

  test('doseTimesEvery', () {
    expect(doseTimesEvery(8), [0, 480, 960]);
    expect(doseTimesEvery(8, firstMinute: 360), [360, 840, 1320]);
    expect(doseTimesEvery(12, firstMinute: 21 * 60), [540, 1260]);
    expect(doseTimesEvery(24), [480]);
    expect(doseTimesEvery(48, firstMinute: 600), [600]);
    expect(doseTimesEvery(5, firstMinute: 0), [0, 300, 600, 900, 1200]);
    expect(doseTimesEvery(0), isEmpty);
  });

  group('nextDoseAfter', () {
    test('siguiente horario del día y luego el día siguiente', () {
      final r = med();
      expect(nextDoseAfter(r, DateTime(2026, 12, 20, 8)), DateTime(2026, 12, 20, 16));
      expect(nextDoseAfter(r, DateTime(2026, 12, 20, 22)), DateTime(2026, 12, 21, 8));
    });

    test('respeta intervalo, días de la semana, fin de mes y until', () {
      final every2 = med(repeat: const RepeatRule(freq: RepeatFreq.diaria, interval: 2));
      expect(nextDoseAfter(every2, DateTime(2026, 12, 31, 22)), DateTime(2027, 1, 2, 8));
      // 2026-12-21 es lunes.
      final mondays = med(repeat: const RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 5]));
      expect(nextDoseAfter(mondays, DateTime(2026, 12, 21, 22)), DateTime(2026, 12, 25, 8));
      final until = med(repeat: RepeatRule(freq: RepeatFreq.diaria, until: DateTime(2026, 12, 20)));
      expect(nextDoseAfter(until, DateTime(2026, 12, 20, 16)), DateTime(2026, 12, 20, 22));
      expect(nextDoseAfter(until, DateTime(2026, 12, 20, 22)), isNull);
    });

    test('sin repetición solo vale ese día; sin horarios sigue la repetición', () {
      final once = med(repeat: RepeatRule.none);
      expect(nextDoseAfter(once, DateTime(2026, 12, 20, 8)), DateTime(2026, 12, 20, 16));
      expect(nextDoseAfter(once, DateTime(2026, 12, 20, 22)), isNull);
      final plain = med(times: const []);
      expect(nextDoseAfter(plain, DateTime(2026, 12, 20, 8)), DateTime(2026, 12, 21, 8));
    });
  });

  test('isScheduledDoseSlot: día de la serie y hora, antes o después de due', () {
    // 2026-12-21 es lunes.
    final r = med(
      due: DateTime(2026, 12, 21, 8),
      repeat: const RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 5], interval: 2),
    );
    expect(isScheduledDoseSlot(r, DateTime(2026, 12, 25, 16)), isTrue);
    expect(isScheduledDoseSlot(r, DateTime(2027, 1, 4, 8)), isTrue);
    expect(isScheduledDoseSlot(r, DateTime(2026, 12, 7, 22)), isTrue);
    expect(isScheduledDoseSlot(r, DateTime(2026, 12, 28, 8)), isFalse);
    expect(isScheduledDoseSlot(r, DateTime(2026, 12, 22, 8)), isFalse);
    expect(isScheduledDoseSlot(r, DateTime(2026, 12, 21, 8, 10)), isFalse);
    final monthly = med(
      due: DateTime(2027, 1, 31, 8),
      times: const [],
      repeat: const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 31),
    );
    expect(isScheduledDoseSlot(monthly, DateTime(2027, 2, 28, 8)), isTrue);
    expect(isScheduledDoseSlot(monthly, DateTime(2027, 2, 27, 8)), isFalse);
  });

  test('pendingDoseSlot: la de due; si es de un día anterior, la última hasta ahora', () {
    final r = med();
    expect(pendingDoseSlot(r, DateTime(2026, 12, 20, 23)), DateTime(2026, 12, 20, 8));
    expect(pendingDoseSlot(r, DateTime(2026, 12, 22, 8, 30)), DateTime(2026, 12, 22, 8));
    expect(pendingDoseSlot(r, DateTime(2026, 12, 22, 7)), DateTime(2026, 12, 21, 22));
    final postponed = postponeOccurrence(r, DateTime(2026, 12, 21, 9));
    expect(pendingDoseSlot(postponed, DateTime(2026, 12, 21, 9, 5)), DateTime(2026, 12, 20, 8));
  });

  test('doseId es determinista por recordatorio y minuto', () {
    expect(doseId('abc', DateTime(2026, 1, 5, 8, 7, 30)), 'dose-abc-202601050807');
  });

  test('unloggedDoseSlots lista lo que no se anotó, sin inventar de antes', () {
    final r = med(due: DateTime(2026, 12, 20, 22));
    final at = DateTime(2026, 12, 20, 8);
    final doses = [entry(DoseKind.tomada, 1, 8, at: at, id: doseId('m', at))];
    expect(unloggedDoseSlots(r, doses, DateTime(2026, 12, 21, 9)), [
      DateTime(2026, 12, 20, 16),
      DateTime(2026, 12, 20, 22),
      DateTime(2026, 12, 21, 8),
    ]);
  });

  group('stock', () {
    test('sin carga ni ajuste es null, aunque haya tomas', () {
      expect(stockRemaining('m', [entry(DoseKind.tomada, 1, 8)]), isNull);
    });

    test('cargas y ajustes menos tomadas posteriores; salteadas y borradas no cuentan', () {
      final doses = [
        entry(DoseKind.tomada, 1, 7), // antes de llevar stock
        entry(DoseKind.carga, 10, 8),
        entry(DoseKind.tomada, 2, 9),
        entry(DoseKind.salteada, 0, 10),
        entry(DoseKind.ajuste, -3, 11),
        entry(DoseKind.tomada, 1, 12).copyWith(deleted: true),
      ];
      expect(stockRemaining('m', doses), 5);
      expect(stockRemaining('otra', doses), isNull);
    });

    test('nunca baja de cero', () {
      final doses = [entry(DoseKind.carga, 1, 8), entry(DoseKind.tomada, 5, 9), entry(DoseKind.carga, 4, 10)];
      expect(stockRemaining('m', doses), 4);
    });

    test('días que alcanza y aviso de compra', () {
      final doses = [entry(DoseKind.carga, 18, 8)];
      expect(daysOfStockLeft(med(), doses), 6);
      expect(needsRestock(med(), doses), isFalse);
      expect(needsRestock(med(units: 2), doses), isTrue); // 3 días
      expect(needsRestock(med(warn: 6), doses), isTrue);
      final weekly = med(times: const [], repeat: const RepeatRule(freq: RepeatFreq.semanal));
      expect(daysOfStockLeft(weekly, [entry(DoseKind.carga, 2, 8)]), 14);
      expect(daysOfStockLeft(med(repeat: RepeatRule.none), doses), isNull);
      expect(needsRestock(med(), const []), isFalse);
    });
  });

  group('avisos con varias tomas', () {
    test('uno por toma desde due, dentro del tope', () {
      final alerts = plannedAlertsFor(med(), DateTime(2026, 12, 20, 9), maxCount: 4);
      expect([for (final a in alerts) a.at], [
        DateTime(2026, 12, 20, 16),
        DateTime(2026, 12, 20, 22),
        DateTime(2026, 12, 21, 8),
        DateTime(2026, 12, 21, 16),
      ]);
    });

    test('las tomas ya anotadas (antes de due) no avisan', () {
      final alerts =
          plannedAlertsFor(med(due: DateTime(2026, 12, 20, 22)), DateTime(2026, 12, 20, 9), maxCount: 2);
      expect([for (final a in alerts) a.at], [DateTime(2026, 12, 20, 22), DateTime(2026, 12, 21, 8)]);
    });

    test('posponer una toma no mueve las siguientes', () {
      final p = postponeOccurrence(med(), DateTime(2026, 12, 20, 8, 10));
      final alerts = plannedAlertsFor(p, DateTime(2026, 12, 20, 8, 1), maxCount: 3);
      expect([for (final a in alerts) a.at], [
        DateTime(2026, 12, 20, 8, 10),
        DateTime(2026, 12, 20, 16),
        DateTime(2026, 12, 20, 22),
      ]);
    });

    test('pospuesta a la hora de otra toma: van los dos avisos, cada uno una vez', () {
      final now = DateTime(2026, 12, 20, 13);
      // A la de las 16:00, y como "esta noche" a la última del día (saltando una).
      for (final target in [DateTime(2026, 12, 20, 16), DateTime(2026, 12, 20, 22)]) {
        final p = postponeOccurrence(med(), target);
        final alerts = plannedAlertsFor(p, now, maxCount: 4);
        final there = alerts.where((a) => a.at == target).toList();
        expect(there, hasLength(2));
        expect(there.first, isNot(isA<CoincidentDoseAlert>()));
        expect(there.last, isA<CoincidentDoseAlert>());
        expect(alerts.where((a) => a.at == DateTime(2026, 12, 20, 16)), isNotEmpty);
        expect(alerts, hasLength(4));
        expect(plannedAlertsFor(p, now, maxCount: 1), hasLength(1));
      }
    });

    test('sin repetición: solo las del día; muy atrasada: sigue avisando', () {
      expect(plannedAlertsFor(med(repeat: RepeatRule.none), DateTime(2026, 12, 20, 9)), hasLength(2));
      final old = plannedAlertsFor(med(due: DateTime(2024, 1, 1, 8)), DateTime(2026, 12, 20, 9), maxCount: 1);
      expect(old.single.at, DateTime(2026, 12, 20, 16));
    });
  });

  test('summarize cuenta la medicina una vez, en su próxima toma', () {
    final s = summarize([med()], DateTime(2026, 12, 20, 12));
    expect((s.hoy.length, s.vencidos.length, s.proximos.length), (1, 0, 0));
  });

  group('parseQuick "cada N horas"', () {
    final now = DateTime(2026, 12, 22, 10);
    QuickEntry p(String t) => parseQuick(t, now);

    test('sin hora: diaria con horarios y la primera toma que falta', () {
      final r = p('tomar ibuprofeno cada 8 horas');
      expect(r.type, ReminderType.medicina);
      expect(r.doseTimes, [360, 840, 1320]);
      expect(r.repeat, daily);
      expect(r.due, DateTime(2026, 12, 22, 14));
      expect(r.allDay, isFalse);
      expect(r.title, 'Tomar ibuprofeno');
      expect(r.listName, 'Salud');
    });

    test('con hora y fecha', () {
      final r = p('gotas cada 8 hs mañana a las 9');
      expect(r.doseTimes, [60, 540, 1020]);
      expect(r.due, DateTime(2026, 12, 23, 9));
      expect(r.title, 'Gotas');
    });

    test('una medicina desconocida con "tomar" también', () {
      final r = p('tomar amoxicilina cada ocho horas');
      expect((r.type, r.doseTimes.length, r.title), (ReminderType.medicina, 3, 'Tomar amoxicilina'));
    });

    test('cada 48 horas es cada 2 días', () {
      final r = p('pastilla cada 48 horas a las 20');
      expect(r.repeat, const RepeatRule(freq: RepeatFreq.diaria, interval: 2));
      expect(r.doseTimes, [1200]);
      expect(r.due, DateTime(2026, 12, 22, 20));
    });

    test('lo que no se puede repartir queda en el título', () {
      for (final t in ['remedio cada 5 horas', 'gotas cada 30 min']) {
        final r = p(t);
        expect(r.doseTimes, isEmpty, reason: t);
        expect(r.title.toLowerCase(), t);
      }
      final other = p('regar cada 8 horas');
      expect((other.type, other.doseTimes, other.title), (ReminderType.tarea, const <int>[], 'Regar cada 8 horas'));
    });
  });
}
