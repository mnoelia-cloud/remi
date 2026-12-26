import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/calendar.dart';
import 'package:remi/domain/models.dart';

Reminder r(
  String id,
  DateTime due, {
  ReminderType type = ReminderType.tarea,
  RepeatRule repeat = RepeatRule.none,
  ReminderStatus status = ReminderStatus.activo,
  bool deleted = false,
  List<int> times = const [],
  bool allDay = true,
}) =>
    Reminder(
      id: id,
      type: type,
      title: id,
      due: due,
      allDay: allDay,
      repeat: repeat,
      status: status,
      deleted: deleted,
      doseTimes: times,
      updatedAt: DateTime.utc(2000),
    );

List<int> daysOf(Map<DateTime, List<Reminder>> m, String id) =>
    [for (final e in m.entries) if (e.value.any((x) => x.id == id)) e.key.day];

void main() {
  final from = DateTime(2027, 1, 1);
  final to = DateTime(2027, 1, 31);

  test('solo activos, dentro del rango (los dos extremos), en orden', () {
    final m = occurrencesInRange([
      r('fin', DateTime(2027, 1, 31, 23), allDay: false),
      r('ini', DateTime(2027, 1, 1)),
      r('antes', DateTime(2026, 12, 31)),
      r('despues', DateTime(2027, 2, 1)),
      r('hecho', DateTime(2027, 1, 5), status: ReminderStatus.hecho),
      r('borrado', DateTime(2027, 1, 5), deleted: true),
    ], from, to);
    expect(m.keys, [DateTime(2027, 1, 1), DateTime(2027, 1, 31)]);
  });

  test('repeticiones: semanal con días, mensual el 31 y until', () {
    final m = occurrencesInRange([
      r('sem', DateTime(2027, 1, 4), repeat: const RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 4])),
      r('hasta', DateTime(2026, 12, 30), repeat: RepeatRule(freq: RepeatFreq.diaria, until: DateTime(2027, 1, 3))),
    ], from, to);
    expect(daysOf(m, 'sem'), [4, 7, 11, 14, 18, 21, 25, 28]);
    expect(daysOf(m, 'hasta'), [1, 2, 3]);

    final feb = occurrencesInRange(
      [r('mes', DateTime(2027, 1, 31), repeat: const RepeatRule(freq: RepeatFreq.mensual))],
      DateTime(2027, 2, 1),
      DateTime(2027, 3, 31),
    );
    expect(feb.keys, [DateTime(2027, 2, 28), DateTime(2027, 3, 31)]);
  });

  test('medicina de varias tomas: una vez por día; la primera a su due', () {
    final m = occurrencesInRange([
      r('med', DateTime(2027, 1, 29, 20),
          type: ReminderType.medicina,
          allDay: false,
          times: const [480, 1200],
          repeat: const RepeatRule(freq: RepeatFreq.diaria)),
    ], from, to);
    expect(daysOf(m, 'med'), [29, 30, 31]);
    expect(m[DateTime(2027, 1, 29)]!.single.due, DateTime(2027, 1, 29, 20));
    expect(m[DateTime(2027, 1, 30)]!.single.due, DateTime(2027, 1, 30, 8));
  });

  test('con now no se proyectan días pasados (salvo dinero)', () {
    const daily = RepeatRule(freq: RepeatFreq.diaria);
    final items = [
      r('tarea', DateTime(2027, 1, 2), repeat: daily),
      r('factura', DateTime(2027, 1, 2), type: ReminderType.factura, repeat: daily),
    ];
    final m = occurrencesInRange(items, from, DateTime(2027, 1, 7), now: DateTime(2027, 1, 5, 12));
    expect(daysOf(m, 'tarea'), [2, 5, 6, 7]);
    expect(daysOf(m, 'factura'), [2, 3, 4, 5, 6, 7]);
  });

  test('rango invertido: vacío', () {
    expect(occurrencesInRange([r('a', from)], to, from), isEmpty);
  });
}
