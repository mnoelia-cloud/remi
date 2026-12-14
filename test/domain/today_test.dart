import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/today.dart';

Reminder rem(
  String id,
  DateTime due, {
  bool allDay = false,
  String? title,
  ReminderStatus status = ReminderStatus.activo,
  bool deleted = false,
}) =>
    Reminder(
      id: id,
      type: ReminderType.tarea,
      title: title ?? id,
      due: due,
      allDay: allDay,
      status: status,
      deleted: deleted,
      updatedAt: DateTime.utc(2026),
    );

List<String> ids(List<Reminder> l) => [for (final r in l) r.id];

void main() {
  final now = DateTime(2026, 12, 12, 10, 0);

  test('agrupa en vencidos, hoy y próximos', () {
    final s = summarize([
      rem('ayer', DateTime(2026, 12, 11), allDay: true),
      rem('hace3', DateTime(2026, 12, 9, 18)),
      rem('hoy8', DateTime(2026, 12, 12, 8)), // ya pasó la hora: sigue en "hoy"
      rem('hoy23', DateTime(2026, 12, 12, 23, 59)),
      rem('manana0', DateTime(2026, 12, 13)),
      rem('dia30', DateTime(2027, 1, 11, 23)),
      rem('dia31', DateTime(2027, 1, 12)),
    ], now);
    expect(s.day, DateTime(2026, 12, 12));
    expect(ids(s.vencidos), ['hace3', 'ayer']);
    expect(ids(s.hoy), ['hoy8', 'hoy23']);
    expect(ids(s.proximos), ['manana0', 'dia30']);
    expect(s.total, 6);
    expect(s.isEmpty, isFalse);
  });

  test('ignora hechos, archivados y borrados', () {
    final s = summarize([
      rem('hecho', DateTime(2026, 12, 11), status: ReminderStatus.hecho),
      rem('archivado', DateTime(2026, 12, 12, 9), status: ReminderStatus.archivado),
      rem('borrado', DateTime(2026, 12, 13), deleted: true),
    ], now);
    expect(s.isEmpty, isTrue);
    expect(s.discreetLine, '0 para hoy');
  });

  test('proximosDias limita la ventana; negativo cuenta como 0', () {
    final items = [rem('manana', DateTime(2026, 12, 13, 9)), rem('en7', DateTime(2026, 12, 19))];
    expect(ids(summarize(items, now, proximosDias: 1).proximos), ['manana']);
    expect(ids(summarize(items, now, proximosDias: 7).proximos), ['manana', 'en7']);
    expect(summarize(items, now, proximosDias: 0).proximos, isEmpty);
    expect(summarize(items, now, proximosDias: -5).proximos, isEmpty);
  });

  test('orden estable: a igual hora, todo el día primero y luego por título', () {
    final s = summarize([
      rem('b', DateTime(2026, 12, 12), title: 'Banco'),
      rem('a', DateTime(2026, 12, 12), title: 'Agua'),
      rem('t', DateTime(2026, 12, 12), allDay: true, title: 'Zapatos'),
    ], now);
    expect(ids(s.hoy), ['t', 'a', 'b']);
  });

  test('el resultado no depende del orden de entrada', () {
    final items = [
      rem('x', DateTime(2026, 12, 14)),
      rem('y', DateTime(2026, 12, 10)),
      rem('z', DateTime(2026, 12, 12, 9)),
    ];
    final a = summarize(items, now);
    final b = summarize(items.reversed.toList(), now);
    expect(ids(a.vencidos), ids(b.vencidos));
    expect(ids(a.hoy), ids(b.hoy));
    expect(ids(a.proximos), ids(b.proximos));
  });

  group('discreetLine (sin nombres ni montos)', () {
    test('plural', () {
      final s = summarize([
        rem('h1', DateTime(2026, 12, 12, 8)),
        rem('h2', DateTime(2026, 12, 12, 9)),
        rem('h3', DateTime(2026, 12, 12, 20)),
        rem('v1', DateTime(2026, 12, 10)),
        rem('v2', DateTime(2026, 12, 11)),
      ], now);
      expect(s.discreetLine, '3 para hoy · 2 vencidos');
    });

    test('singular', () {
      final s = summarize([rem('h', DateTime(2026, 12, 12, 8)), rem('v', DateTime(2026, 12, 1))], now);
      expect(s.discreetLine, '1 para hoy · 1 vencido');
    });

    test('no incluye títulos', () {
      final s = summarize([rem('h', DateTime(2026, 12, 12, 8), title: 'Deuda con Juan')], now);
      expect(s.discreetLine, isNot(contains('Juan')));
    });
  });
}
