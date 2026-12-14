// CONTRATO COMPARTIDO (firma fija). Dueño: data-engineer, que la completa y la prueba.
import 'models.dart';

/// Siguiente vencimiento estrictamente posterior a [from] según [rule],
/// conservando la hora del día de [from]. Null si no se repite o pasó `until`.
///
/// Reglas:
/// - `interval` menor que 1 cuenta como 1.
/// - Diaria: cada `interval` días.
/// - Semanal sin `weekdays`: cada `interval` semanas, el mismo día de la semana.
/// - Semanal con `weekdays` (1 = lunes … 7 = domingo): el siguiente de esos días
///   que quede en la semana de [from] (semanas de lunes a domingo); si no queda
///   ninguno, el primero de la semana que está `interval` semanas después.
/// - Mensual: el día `dayOfMonth` (o el día de [from]); si el mes es más corto,
///   el último día del mes. Si ese día aún no llegó en el mes de [from], vale ese
///   mismo mes; si no, `interval` meses después.
/// - Anual: el mes de [from] y el día `dayOfMonth` (o el día de [from]); el 29 de
///   febrero cae el 28 en los años que no son bisiestos.
/// - `until` es un día que cuenta entero: una repetición ese mismo día sí vale.
///
/// Para no perder el día 29, 30 o 31 tras pasar por un mes corto hay que guardar
/// `dayOfMonth` (ver [pinDayOfMonth]); el repositorio lo hace solo al completar.
DateTime? nextOccurrence(RepeatRule rule, DateTime from) {
  if (!rule.repeats) return null;
  final n = rule.interval < 1 ? 1 : rule.interval;
  final DateTime next;
  switch (rule.freq) {
    case RepeatFreq.ninguna:
      return null;
    case RepeatFreq.diaria:
      next = _plusDays(from, n);
    case RepeatFreq.semanal:
      next = _nextWeekly(rule, from, n);
    case RepeatFreq.mensual:
      final day = rule.dayOfMonth ?? from.day;
      final sameMonth = _clamped(from, from.year, from.month, day);
      next = sameMonth.isAfter(from)
          ? sameMonth
          : _clamped(from, from.year, from.month + n, day);
    case RepeatFreq.anual:
      final day = rule.dayOfMonth ?? from.day;
      final sameYear = _clamped(from, from.year, from.month, day);
      next = sameYear.isAfter(from)
          ? sameYear
          : _clamped(from, from.year + n, from.month, day);
  }
  final until = rule.until;
  if (until != null) {
    // `until` es inclusive y cuenta como día completo: vale hasta las 23:59 de ese día.
    final afterUntil = next.isUtc
        ? DateTime.utc(until.year, until.month, until.day + 1)
        : DateTime(until.year, until.month, until.day + 1);
    if (!next.isBefore(afterUntil)) return null;
  }
  return next;
}

/// Siguiente vencimiento de la serie de [r] después de la repetición actual, o
/// null si no se repite o pasó `until`. Sale del ancla si se pospuso
/// ([Reminder.seriesDue]), con `dayOfMonth` fijado. La repetición siguiente es
/// de "todo el día" si lo es [Reminder.seriesAllDay].
DateTime? nextSeriesDue(Reminder r) {
  if (!r.repeat.repeats) return null;
  final from = r.seriesDue;
  return nextOccurrence(pinDayOfMonth(r.repeat, from), from);
}

/// Devuelve [rule] con `dayOfMonth` fijado al día de [due] cuando la regla es
/// mensual o anual y no lo tenía. Así "cada mes el 31" sigue siendo el 31 después
/// de febrero, y "cada año el 29 de febrero" vuelve al 29 en los años bisiestos.
RepeatRule pinDayOfMonth(RepeatRule rule, DateTime due) {
  final monthly = rule.freq == RepeatFreq.mensual || rule.freq == RepeatFreq.anual;
  if (!monthly || rule.dayOfMonth != null) return rule;
  return RepeatRule(
    freq: rule.freq,
    interval: rule.interval,
    weekdays: rule.weekdays,
    dayOfMonth: due.day,
    until: rule.until,
  );
}

DateTime _nextWeekly(RepeatRule rule, DateTime from, int n) {
  final days = {
    for (final d in rule.weekdays)
      if (d >= DateTime.monday && d <= DateTime.sunday) d,
  }.toList()
    ..sort();
  if (days.isEmpty) return _plusDays(from, 7 * n);
  final today = from.weekday;
  for (final d in days) {
    if (d > today) return _plusDays(from, d - today);
  }
  // Ninguno queda en esta semana: el primero de la semana `n` semanas después.
  return _plusDays(from, 7 * n - (today - days.first));
}

/// [from] desplazado [days] días de calendario, a la misma hora de pared.
DateTime _plusDays(DateTime from, int days) =>
    _wall(from, from.year, from.month, from.day + days);

/// Fecha con el día limitado al último del mes, a la hora de [from].
DateTime _clamped(DateTime from, int year, int month, int day) {
  // DateTime normaliza el mes 13 como enero del año siguiente, igual en las dos llamadas.
  final lastDay = DateTime(year, month + 1, 0).day;
  final d = day < 1 ? 1 : (day > lastDay ? lastDay : day);
  return _wall(from, year, month, d);
}

/// Día dado con la hora de pared de [time], respetando si [time] es UTC.
DateTime _wall(DateTime time, int year, int month, int day) => time.isUtc
    ? DateTime.utc(year, month, day, time.hour, time.minute, time.second,
        time.millisecond, time.microsecond)
    : DateTime(year, month, day, time.hour, time.minute, time.second,
        time.millisecond, time.microsecond);
