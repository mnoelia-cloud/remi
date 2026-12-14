/// Fechas guardadas como hora local de pared (sin zona), en texto de ancho fijo
/// "AAAA-MM-DDTHH:MM:SS.mmm": se ordena bien como texto y no cambia si el equipo
/// cambia de zona horaria. La zona IANA va aparte (`Reminder.timeZone`).
library;

/// Lleva [t] a hora local con precisión de milisegundos (lo que guarda la base).
DateTime normalizeWallClock(DateTime t) {
  final l = t.isUtc ? t.toLocal() : t;
  return DateTime(l.year, l.month, l.day, l.hour, l.minute, l.second, l.millisecond);
}

/// Texto de ancho fijo para guardar [t] (hora local de pared).
String formatWallClock(DateTime t) {
  final l = normalizeWallClock(t);
  String two(int v) => v.toString().padLeft(2, '0');
  return '${l.year.toString().padLeft(4, '0')}-${two(l.month)}-${two(l.day)}'
      'T${two(l.hour)}:${two(l.minute)}:${two(l.second)}'
      '.${l.millisecond.toString().padLeft(3, '0')}';
}

/// Lee lo que escribió [formatWallClock] como hora local.
DateTime parseWallClock(String s) {
  final t = DateTime.parse(s);
  return t.isUtc ? t.toLocal() : t;
}

/// Instante para `updatedAt`: milisegundos UTC (comparables entre dispositivos).
DateTime utcMillis(int ms) => DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);
