import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/streak.dart';

void main() {
  final day1 = DateTime(2026, 12, 30, 23);
  final day4 = DateTime(2027, 1, 2, 0, 5);

  test('empieza hoy, sigue y guarda la mejor', () {
    var s = updateStreak(const StreakState(), hasOverdue: false, now: day1);
    expect(streakDays(s, day1), 1);
    expect(s.best, 1);
    s = updateStreak(s, hasOverdue: false, now: day4);
    expect(streakDays(s, day4), 4);
    expect(s.best, 4);
    s = updateStreak(s, hasOverdue: true, now: day4);
    expect(streakDays(s, day4), 0);
    expect(s.since, isNull);
    expect(s.best, 4);
    s = updateStreak(s, hasOverdue: false, now: day4);
    expect(streakDays(s, day4), 1);
    expect(s.best, 4);
  });

  test('reloj atrasado: empieza hoy', () {
    final s = updateStreak(StreakState(since: DateTime(2027, 5, 1), best: 2), hasOverdue: false, now: day1);
    expect(s.since, DateTime(2026, 12, 30));
    expect(s.best, 2);
  });

  test('ida y vuelta, y basura', () {
    for (final s in [const StreakState(), StreakState(since: DateTime(2026, 1, 5), best: 30), const StreakState(best: 7)]) {
      expect(StreakState.decode(s.encode()), s);
    }
    for (final t in [null, '', 'x', 'a|b', '2026-13-40|-3', '|||', '2026-02-30|x']) {
      expect(StreakState.decode(t), const StreakState(), reason: '$t');
    }
  });

  test('hasOverdue: solo activos de antes de hoy', () {
    Reminder r(DateTime due, [ReminderStatus st = ReminderStatus.activo]) =>
        Reminder(id: 'x', type: ReminderType.tarea, title: 't', due: due, status: st, updatedAt: day1);
    expect(hasOverdue([r(DateTime(2026, 12, 30, 1))], day1), isFalse);
    expect(hasOverdue([r(DateTime(2026, 12, 29, 23))], day1), isTrue);
    expect(hasOverdue([r(DateTime(2026, 12, 1), ReminderStatus.hecho)], day1), isFalse);
  });
}
