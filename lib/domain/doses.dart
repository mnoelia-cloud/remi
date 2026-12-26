// Medicinas (fase 5): horarios de las tomas, ids, historial y stock. Funciones
// puras. Dueño: data-engineer.
//
// Modelo: una medicina es UN recordatorio. `due` es la próxima toma pendiente;
// "Tomada" y "Saltear" la anotan en el historial (`DoseEntry`) y adelantan
// `due`. Los días en que "toca" los dice `repeat` (una medicina de varias tomas
// sin repetición solo vale el día de `due`) y las horas, `doseTimes` (vacío = la
// hora de `due`).
import 'models.dart';
import 'recurrence.dart';

const int _minutesPerDay = 24 * 60;

/// Tope de pasos al recorrer una serie atrasada (no cuelga la app).
const int _guard = 100000;

/// Es una medicina con horarios propios.
bool usesDoseTimes(Reminder r) =>
    r.type == ReminderType.medicina && r.doseTimes.isNotEmpty;

/// Minutos válidos (0 a 1439), sin repetidos y ordenados.
List<int> normalizeDoseTimes(Iterable<int> times) =>
    ({for (final t in times) if (t >= 0 && t < _minutesPerDay) t}.toList()..sort());

/// Horarios de "cada [hours] horas" empezando en [firstMinute] (08:00 por
/// defecto). Si 24 no es múltiplo de [hours], el último intervalo del día queda
/// más corto. Con 24 horas o más, solo [firstMinute] (para "cada 48 horas" usa
/// la repetición diaria con intervalo 2); con menos de 1, vacío.
List<int> doseTimesEvery(int hours, {int firstMinute = 8 * 60}) {
  if (hours < 1) return const [];
  final first = firstMinute % _minutesPerDay;
  if (hours >= 24) return [first];
  return normalizeDoseTimes([
    for (var m = 0; m < _minutesPerDay; m += hours * 60) (first + m) % _minutesPerDay,
  ]);
}

DateTime _atMinute(DateTime day, int minute) =>
    DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);

DateTime _day(DateTime t) => DateTime(t.year, t.month, t.day);

/// Primera toma programada estrictamente posterior a [from], o null si no hay
/// (no se repite o pasó `until`). [from] debe caer en un día de la serie (una
/// toma o el propio `due`).
DateTime? nextDoseAfter(Reminder r, DateTime from) {
  final rule = pinDayOfMonth(r.repeat, r.seriesDue);
  if (!usesDoseTimes(r)) return nextOccurrence(rule, from);
  final day = _day(from);
  for (final m in r.doseTimes) {
    final at = _atMinute(day, m);
    if (at.isAfter(from)) return at;
  }
  final next = nextOccurrence(rule, day);
  return next == null ? null : _atMinute(next, r.doseTimes.first);
}

/// [at] es un horario de toma programado de [r] (día de la serie y hora), aunque
/// ya haya pasado. Una hora pospuesta suele no serlo.
bool isScheduledDoseSlot(Reminder r, DateTime at) {
  final from = r.seriesDue;
  final minute = at.hour * 60 + at.minute;
  final sameTime = usesDoseTimes(r)
      ? r.doseTimes.contains(minute)
      : minute == from.hour * 60 + from.minute;
  if (!sameTime || at.second != 0 || at.millisecond != 0) return false;

  final rule = pinDayOfMonth(r.repeat, from);
  // Días de calendario en UTC: un cambio de horario no corre la cuenta.
  int number(DateTime t) =>
      DateTime.utc(t.year, t.month, t.day).millisecondsSinceEpoch ~/ Duration.millisecondsPerDay;
  final days = number(at) - number(from);
  if (!rule.repeats) return days == 0;
  final until = rule.until;
  if (until != null && number(at) > number(until)) return false;
  final n = rule.interval < 1 ? 1 : rule.interval;
  bool dayOfMonth() {
    final last = DateTime(at.year, at.month + 1, 0).day;
    final day = rule.dayOfMonth ?? from.day;
    return at.day == (day > last ? last : day);
  }

  switch (rule.freq) {
    case RepeatFreq.ninguna:
      return days == 0;
    case RepeatFreq.diaria:
      return days % n == 0;
    case RepeatFreq.semanal:
      if (rule.weekdays.isEmpty) return days % (7 * n) == 0;
      final weeks = (number(at) - at.weekday - (number(from) - from.weekday)) ~/ 7;
      return rule.weekdays.contains(at.weekday) && weeks % n == 0;
    case RepeatFreq.mensual:
      return ((at.year - from.year) * 12 + at.month - from.month) % n == 0 && dayOfMonth();
    case RepeatFreq.anual:
      return (at.year - from.year) % n == 0 && at.month == from.month && dayOfMonth();
  }
}

/// La toma que se anota al tocar "Tomada" o "Saltear" en [now]: la de `due`.
/// Si `due` es de un día anterior (quedó sin anotar), la última programada
/// hasta [now]: las intermedias quedan "sin anotar". Una pospuesta es siempre la
/// que se pospuso.
DateTime pendingDoseSlot(Reminder r, DateTime now) {
  var slot = r.seriesDue;
  if (r.isPostponed || !slot.isBefore(_day(now))) return slot;
  for (var i = 0; i < _guard; i++) {
    final next = nextDoseAfter(r, slot);
    if (next == null || next.isAfter(now)) break;
    slot = next;
  }
  return slot;
}

/// Id de la toma de [reminderId] programada a las [slot] (mismo minuto, mismo
/// id, en cualquier equipo).
String doseId(String reminderId, DateTime slot) {
  String two(int v) => v.toString().padLeft(2, '0');
  return 'dose-$reminderId-${slot.year.toString().padLeft(4, '0')}${two(slot.month)}'
      '${two(slot.day)}${two(slot.hour)}${two(slot.minute)}';
}

/// Tomas programadas anteriores a [now], de los últimos [days] días, que no se
/// anotaron ("sin anotar"). No se inventa nada anterior a la primera anotación
/// (o a `due`, si es más viejo).
List<DateTime> unloggedDoseSlots(
  Reminder r,
  Iterable<DoseEntry> doses,
  DateTime now, {
  int days = 14,
}) {
  if (r.type != ReminderType.medicina || r.deleted) return const [];
  final logged = <String>{};
  DateTime? first;
  for (final d in doses) {
    if (d.deleted || d.reminderId != r.id) continue;
    if (d.kind != DoseKind.tomada && d.kind != DoseKind.salteada) continue;
    logged.add(d.id);
    if (first == null || d.at.isBefore(first)) first = d.at;
  }
  if (r.isActive && (first == null || r.seriesDue.isBefore(first))) first = r.seriesDue;
  if (first == null) return const [];
  final since = DateTime(now.year, now.month, now.day - days);
  final out = <DateTime>[];
  DateTime? slot = first;
  for (var i = 0; slot != null && slot.isBefore(now) && i < _guard; i++) {
    if (!slot.isBefore(since) && !logged.contains(doseId(r.id, slot))) out.add(slot);
    slot = nextDoseAfter(r, slot);
  }
  return out;
}

/// Unidades que quedan, o null si no se lleva el stock (nunca hubo una carga ni
/// un ajuste). Se calcula en orden de anotación: cargas y ajustes suman; las
/// tomas "tomadas" anotadas después de la primera carga restan; nunca baja de 0.
int? stockRemaining(String reminderId, Iterable<DoseEntry> doses) {
  bool isStock(DoseEntry d) => d.kind == DoseKind.carga || d.kind == DoseKind.ajuste;
  final mine = [
    for (final d in doses)
      if (d.reminderId == reminderId && !d.deleted && d.kind != DoseKind.salteada) d,
  ]..sort((a, b) {
      var c = (a.updatedAt?.millisecondsSinceEpoch ?? 0)
          .compareTo(b.updatedAt?.millisecondsSinceEpoch ?? 0);
      if (c != 0) return c;
      if (isStock(a) != isStock(b)) return isStock(a) ? -1 : 1;
      c = a.at.compareTo(b.at);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  int? left;
  for (final d in mine) {
    if (isStock(d)) {
      left = (left ?? 0) + d.units;
    } else if (left != null) {
      left -= d.units;
    }
    if (left != null && left < 0) left = 0;
  }
  return left;
}

/// Unidades por día según los horarios y la repetición, o null si no se repite.
double? unitsPerDay(Reminder r) {
  if (!r.repeat.repeats) return null;
  final n = r.repeat.interval < 1 ? 1 : r.repeat.interval;
  final daysPerCycle = switch (r.repeat.freq) {
    RepeatFreq.ninguna => 0.0,
    RepeatFreq.diaria => n.toDouble(),
    RepeatFreq.semanal => 7.0 * n / (r.repeat.weekdays.isEmpty ? 1 : r.repeat.weekdays.length),
    RepeatFreq.mensual => 30.0 * n,
    RepeatFreq.anual => 365.0 * n,
  };
  final doses = usesDoseTimes(r) ? r.doseTimes.length : 1;
  final units = r.doseUnits < 1 ? 1 : r.doseUnits;
  return doses * units / daysPerCycle;
}

/// Para cuántos días enteros alcanza el stock, o null si no se lleva o la
/// medicina no se repite.
int? daysOfStockLeft(Reminder r, Iterable<DoseEntry> doses) {
  final left = stockRemaining(r.id, doses);
  final perDay = unitsPerDay(r);
  if (left == null || perDay == null || perDay <= 0) return null;
  return (left / perDay + 1e-9).floor();
}

/// Hay que comprar: medicina activa cuyo stock alcanza para
/// `stockWarnDays` días o menos.
bool needsRestock(Reminder r, Iterable<DoseEntry> doses) {
  if (r.type != ReminderType.medicina || !r.isActive) return false;
  final days = daysOfStockLeft(r, doses);
  return days != null && days <= r.stockWarnDays;
}
