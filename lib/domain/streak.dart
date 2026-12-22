// Racha (fase 4): días seguidos sin nada vencido. Se actualiza cuando la app
// está abierta y es de cada dispositivo (`SettingsStore`). Dueño: data-engineer.
import 'models.dart';

const String kSettingStreak = 'racha';

class StreakState {
  const StreakState({this.since, this.best = 0});

  /// Primer día de la racha actual (a las 00:00); null si hay algo vencido.
  final DateTime? since;

  /// La racha más larga vista.
  final int best;

  /// Texto para `SettingsStore`: "2026-12-01|12" (sin fecha: "|12").
  String encode() {
    final d = since;
    final date = d == null
        ? ''
        : '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    return '$date|$best';
  }

  /// Lee [encode]. Con basura o null, lo que no se entienda queda vacío o en 0.
  static StreakState decode(String? text) {
    final parts = (text ?? '').split('|');
    if (parts.length != 2) return const StreakState();
    DateTime? since;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(parts[0]);
    if (m != null) {
      final y = int.parse(m[1]!), month = int.parse(m[2]!), day = int.parse(m[3]!);
      final date = DateTime(y, month, day);
      if (date.month == month && date.day == day) since = date;
    }
    final best = int.tryParse(parts[1]) ?? 0;
    return StreakState(since: since, best: best < 0 ? 0 : best);
  }

  @override
  bool operator ==(Object other) => other is StreakState && other.since == since && other.best == best;

  @override
  int get hashCode => Object.hash(since, best);

  @override
  String toString() => 'StreakState($since, best: $best)';
}

/// Hay algún activo con fecha anterior a hoy.
bool hasOverdue(Iterable<Reminder> items, DateTime now) {
  final today = DateTime(now.year, now.month, now.day);
  return items.any((r) => r.isActive && r.due.isBefore(today));
}

/// El estado tras mirar la app ahora. Con algo vencido la racha se corta
/// ([StreakState.best] se conserva); sin nada vencido sigue o empieza hoy.
StreakState updateStreak(StreakState previous, {required bool hasOverdue, required DateTime now}) {
  if (hasOverdue) return StreakState(best: previous.best);
  final today = DateTime(now.year, now.month, now.day);
  final since = previous.since;
  // Si el reloj volvió atrás, empieza hoy.
  final start = since == null || since.isAfter(today) ? today : since;
  final days = streakDays(StreakState(since: start), now);
  return StreakState(since: start, best: days > previous.best ? days : previous.best);
}

/// Días de la racha contando el primero y hoy; 0 sin racha.
int streakDays(StreakState s, DateTime now) {
  final since = s.since;
  if (since == null) return 0;
  final days = DateTime.utc(now.year, now.month, now.day)
      .difference(DateTime.utc(since.year, since.month, since.day))
      .inDays;
  return days < 0 ? 0 : days + 1;
}
