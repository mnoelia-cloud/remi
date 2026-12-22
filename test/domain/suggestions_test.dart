import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/suggestions.dart';

final now = DateTime(2026, 12, 22, 10);

Reminder r(
  String id,
  DateTime due, {
  String title = 'Gimnasio',
  ReminderType type = ReminderType.factura,
  ReminderStatus status = ReminderStatus.hecho,
  RepeatRule repeat = RepeatRule.none,
  bool deleted = false,
}) =>
    Reminder(
        id: id, type: type, title: title, due: due, status: status, repeat: repeat, deleted: deleted, updatedAt: now);

List<Reminder> three({ReminderStatus last = ReminderStatus.activo}) => [
      r('a', DateTime(2026, 10, 10)),
      r('b', DateTime(2026, 11, 12), title: ' gimnasio '),
      r('c', DateTime(2026, 12, 23), status: last),
    ];

List<Suggestion> monthly(List<Reminder> all, {Set<String> dismissed = const {}}) => [
      for (final s in suggestionsFor(all, now, dismissed: dismissed))
        if (s.kind == SuggestionKind.mensual) s,
    ];

void main() {
  group('mensual', () {
    final near = [
      r('a', DateTime(2026, 10, 10)),
      r('b', DateTime(2026, 11, 12), title: 'GIMNASIO'),
      r('c', DateTime(2026, 12, 9), status: ReminderStatus.activo),
    ];

    test('3 meses seguidos a ±3; actúa sobre el activo', () {
      final s = monthly(near);
      expect(s.single.reminderIds, ['c', 'b', 'a']);
      expect(s.single.key, startsWith('mensual:'));
      expect(s.single.key.toLowerCase(), isNot(contains('gimnasio')));
      expect(monthly(near.reversed.toList()).single.key, s.single.key);
    });

    test('día lejano, mes salteado, borrado, otro tipo o repetido: nada', () {
      expect(monthly(three()), isEmpty); // 23 frente a 10 y 12
      expect(monthly([near[0], r('b', DateTime(2026, 9, 12)), near[2]]), isEmpty);
      expect(monthly([near[0], r('b', DateTime(2026, 11, 12), deleted: true), near[2]]), isEmpty);
      expect(monthly([near[0], r('b', DateTime(2026, 11, 12), type: ReminderType.tarea), near[2]]), isEmpty);
      expect(
        monthly([...near, r('d', DateTime(2027, 1, 9), repeat: const RepeatRule(freq: RepeatFreq.mensual))]),
        isEmpty,
      );
    });

    test('31, 30 y fin de mes corto cuentan', () {
      final list = [
        r('a', DateTime(2026, 10, 31)),
        r('b', DateTime(2026, 11, 30)),
        r('c', DateTime(2026, 12, 31), status: ReminderStatus.activo),
      ];
      expect(monthly(list), hasLength(1));
    });

    test('racha vieja no se sugiere', () {
      expect(monthly([r('a', DateTime(2026, 7, 1)), r('b', DateTime(2026, 8, 1)), r('c', DateTime(2026, 9, 1))]), isEmpty);
    });

    test('descartada no vuelve', () {
      final key = monthly(near).single.key;
      expect(monthly(near, dismissed: {key}), isEmpty);
      expect(decodeDismissed(encodeDismissed({key, 'x'})), {key, 'x'});
      expect(decodeDismissed(null), isEmpty);
    });

    test('applyMonthly', () {
      final active = applyMonthly(near.last, now, newId: () => 'n');
      expect(active.id, 'c');
      expect(active.repeat, const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 9));
      final done = applyMonthly(near.first, now, newId: () => 'n');
      expect(done.id, 'n');
      expect(done.isActive, isTrue);
      expect(done.due, DateTime(2027, 1, 10));
    });
  });

  group('vencidos viejos', () {
    test('más de 14 días, activos, del más viejo', () {
      final list = [
        r('justo', DateTime(2026, 12, 8), title: 'a', status: ReminderStatus.activo),
        r('viejo', DateTime(2026, 12, 7), title: 'b', status: ReminderStatus.activo),
        r('mas', DateTime(2026, 1, 1), title: 'c', status: ReminderStatus.activo),
        r('hecho', DateTime(2026, 1, 1), title: 'd'),
      ];
      final s = suggestionsFor(list, now);
      expect([for (final x in s) x.reminderIds.first], ['mas', 'viejo']);
      expect(suggestionsFor(list, now, dismissed: {s.first.key}), hasLength(1));
      expect(s.first.toString(), isNot(contains('c)')));
    });

    test('pospuesto y vuelto a vencer tiene otra clave', () {
      final a = suggestionsFor([r('x', DateTime(2026, 11, 1), status: ReminderStatus.activo)], now).single.key;
      final b = suggestionsFor([r('x', DateTime(2026, 12, 1), status: ReminderStatus.activo)], now).single.key;
      expect(a, isNot(b));
    });
  });
}
