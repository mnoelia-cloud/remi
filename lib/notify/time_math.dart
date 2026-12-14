// Cuentas de fechas en hora local de pared, sin plugins.

/// Medianoche (local) del día de [t].
DateTime localDay(DateTime t) => DateTime(t.year, t.month, t.day);

/// Próxima medianoche local estrictamente posterior a [now]. Si [now] es
/// justo las 00:00, devuelve la de mañana. `DateTime` normaliza fin de mes y de
/// año, y respeta los cambios de horario.
DateTime nextMidnight(DateTime now) => DateTime(now.year, now.month, now.day + 1);

/// Próxima vez (estrictamente después de [now]) que el reloj marca
/// [hour]:[minute]: hoy si todavía no llegó, si no mañana.
DateTime nextAt(DateTime now, int hour, [int minute = 0]) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  if (today.isAfter(now)) return today;
  return DateTime(now.year, now.month, now.day + 1, hour, minute);
}

/// Días de calendario de [from] a [to] (negativo si [to] es antes). No le
/// afectan las horas ni los cambios de horario.
int calendarDays(DateTime from, DateTime to) =>
    DateTime.utc(to.year, to.month, to.day)
        .difference(DateTime.utc(from.year, from.month, from.day))
        .inDays;

/// "HH:mm" de [t] (24 horas, como en el resto de Remi).
String hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Texto estable de una hora de pared, sin zona: "AAAA-MM-DDTHH:MM:SS".
String wallKey(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year.toString().padLeft(4, '0')}-${two(t.month)}-${two(t.day)}'
      'T${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
}

/// Hora de pared exacta (hasta el microsegundo) como texto corto y sin ":",
/// para el payload de las notificaciones: los microsegundos de la hora de
/// pared contada como si fuera UTC, y una "z" al final si [t] es UTC.
/// [decodeWall] devuelve la misma fecha (igual con `==`).
String encodeWall(DateTime t) {
  final wall = t.isUtc
      ? t
      : DateTime.utc(t.year, t.month, t.day, t.hour, t.minute, t.second,
          t.millisecond, t.microsecond);
  return '${wall.microsecondsSinceEpoch}${t.isUtc ? 'z' : ''}';
}

/// Lee lo que escribió [encodeWall]; null si el texto no es válido.
DateTime? decodeWall(String text) {
  final utc = text.endsWith('z');
  final digits = utc ? text.substring(0, text.length - 1) : text;
  if (!RegExp(r'^-?\d{1,17}$').hasMatch(digits)) return null;
  try {
    final u = DateTime.fromMicrosecondsSinceEpoch(int.parse(digits), isUtc: true);
    if (utc) return u;
    return DateTime(u.year, u.month, u.day, u.hour, u.minute, u.second,
        u.millisecond, u.microsecond);
  } catch (_) {
    return null; // fuera de rango
  }
}
