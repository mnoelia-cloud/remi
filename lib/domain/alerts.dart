// CONTRATO COMPARTIDO (firma fija). Dueño: data-engineer, que completa las reglas
// "insistir" y las prueba. notifications-engineer programa lo que esto devuelve.
import 'doses.dart';
import 'models.dart';
import 'recurrence.dart';

const int _day = 24 * 60;

/// Avisos por defecto de cada tipo (plan, sección 2), como minutos antes del vencimiento.
/// Un valor negativo es "después". Las horas fijas (9:00, 8:00) se resuelven en [plannedAlertsFor].
///
/// "Prestado": el vencimiento es el día de pedirlo de vuelta (al crearlo, la
/// pantalla propone 2 semanas después del préstamo); se avisa ese día y luego
/// cada semana (ver [insistEveryDays]).
const Map<ReminderType, List<int>> defaultOffsetsMinutes = {
  ReminderType.fecha: [3 * _day, 0],
  ReminderType.meDeben: [0],
  ReminderType.debo: [2 * _day, 0],
  ReminderType.factura: [3 * _day, 0],
  ReminderType.tarea: [0],
  ReminderType.medicina: [0],
  ReminderType.documento: [30 * _day, 7 * _day],
  ReminderType.prestado: [0],
};

/// Cada cuántos días se insiste después del vencimiento mientras siga activo.
const Map<ReminderType, int> insistEveryDays = {
  ReminderType.meDeben: 3,
  ReminderType.prestado: 7,
};

/// Hora de los avisos de los recordatorios de "todo el día".
const int allDayAlertHour = 9;

/// Aviso de una toma que cae justo a la hora en que ya avisa la toma pospuesta
/// de la misma medicina. Son dos tomas distintas, así que van los dos avisos;
/// este tipo los distingue (el de la pospuesta es un [PlannedAlert] común).
class CoincidentDoseAlert extends PlannedAlert {
  const CoincidentDoseAlert({required super.reminderId, required super.at, required super.kind});
}

/// Avisos futuros (posteriores a [now]) de [r], ordenados por hora.
/// Como mucho [maxCount] para no llenar el límite de alarmas de Android.
///
/// Reglas del plan con los avisos por defecto (`alertOffsetsMinutes == null`):
/// - Fecha: 3 días antes a las 9:00 y el mismo día a las 8:00 (o a su hora, si es antes).
/// - Me deben: el día del vencimiento a las 9:00 y luego cada 3 días a las 9:00.
/// - Debo: 2 días antes y el día. Factura: 3 días antes y el día.
/// - Tarea y medicina: a la hora. Documento: 30 y 7 días antes.
/// - Prestado: el día del vencimiento y luego cada semana.
/// - Los de "todo el día" usan las 9:00 ([allDayAlertHour]).
///
/// Con avisos propios (`alertOffsetsMinutes`), cada valor son minutos antes de la
/// hora del vencimiento (o de las 9:00 si es de todo el día); los negativos son
/// "después". Una lista vacía significa sin avisos, ni siquiera los de insistir.
///
/// Si se repite y los avisos de este vencimiento ya pasaron (o no alcanzan), se
/// agregan los de los vencimientos siguientes: una medicina diaria sin marcar
/// sigue avisando mañana. Insistir solo aplica al vencimiento actual y se corta
/// cuando empieza el siguiente.
///
/// Una medicina con `doseTimes` avisa en cada toma, desde `due`.
///
/// Si esta repetición se pospuso ([Reminder.anchorDue]), tiene un solo aviso, a
/// la hora pospuesta (9:00 si es de todo el día), más insistir si el tipo lo
/// tiene; las siguientes salen del ancla (ver `nextSeriesDue`). En una medicina,
/// si una toma siguiente avisa a esa misma hora, se devuelven los dos avisos
/// (el segundo es un [CoincidentDoseAlert]).
///
/// Fecha y "me deben" con hora: si el aviso fijo de la mañana ya pasó pero la
/// hora del vencimiento no, avisa a esa hora.
List<PlannedAlert> plannedAlertsFor(Reminder r, DateTime now, {int maxCount = 8}) {
  if (!r.isActive || maxCount <= 0) return const [];
  final custom = r.alertOffsetsMinutes;
  final offsets = custom ?? defaultOffsetsMinutes[r.type] ?? const [0];
  if (offsets.isEmpty) return const [];
  final useFixedHours = custom == null;

  final found = <DateTime, AlertKind>{};
  void add(DateTime at, AlertKind kind) {
    if (at.isAfter(now)) found.putIfAbsent(at, () => kind);
  }

  // Medicina pospuesta: hora de su aviso y el de otra toma que cae ahí.
  DateTime? postponedAt;
  CoincidentDoseAlert? twin;

  DateTime cutoff() => (found.keys.toList()..sort())[maxCount - 1];

  // La repetición actual avisa a su hora (pospuesta o no); las siguientes salen
  // del ancla de la serie, con su "todo el día" original.
  final rule = pinDayOfMonth(r.repeat, r.seriesDue);
  // Medicina de varias tomas: cada toma es un vencimiento (ver doses.dart).
  final doses = usesDoseTimes(r);
  final limit = doses ? _maxOccurrences * r.doseTimes.length : _maxOccurrences;
  DateTime? due = r.due;
  var allDay = !doses && r.allDay;
  for (var i = 0; due != null && i < limit; i++) {
    final occurrence = i == 0 && r.isPostponed
        // Pospuesta: un solo aviso, a la hora elegida (9:00 si es de todo el día).
        ? [(allDay ? _atHour(due, allDayAlertHour) : due, AlertKind.vencimiento)]
        : _occurrenceAlerts(r, due, allDay, offsets, useFixedHours, now);
    // Los avisos de cada vencimiento siguiente son iguales o más tardíos: si el
    // primero ya no entra entre los [maxCount] más próximos, ninguno entra.
    if (found.length >= maxCount &&
        occurrence.isNotEmpty &&
        occurrence.first.$1.isAfter(cutoff())) {
      break;
    }
    if (i == 0 && r.isPostponed && r.type == ReminderType.medicina) {
      postponedAt = occurrence.first.$1;
    }
    for (final (at, kind) in occurrence) {
      if (i > 0 && at == postponedAt && at.isAfter(now)) {
        twin ??= CoincidentDoseAlert(reminderId: r.id, at: at, kind: kind);
      } else {
        add(at, kind);
      }
    }
    final from = i == 0 ? r.seriesDue : due;
    final next = doses
        ? nextDoseAfter(r, from)
        : (r.repeat.repeats ? nextOccurrence(rule, from) : null);
    if (i == 0) _addInsist(r, due, next, now, maxCount, add);
    due = next;
    allDay = !doses && r.seriesAllDay;
  }

  final times = found.keys.toList()..sort();
  return [
    for (final at in times) ...[
      PlannedAlert(reminderId: r.id, at: at, kind: found[at]!),
      if (twin != null && twin.at == at) twin,
    ],
  ].take(maxCount).toList();
}

/// Tope de vencimientos a recorrer (una diaria atrasada años no cuelga la app).
const int _maxOccurrences = 3000;

/// Avisos de un vencimiento concreto ([due], de "todo el día" si [allDay]),
/// ordenados por hora.
List<(DateTime, AlertKind)> _occurrenceAlerts(
  Reminder r,
  DateTime due,
  bool allDay,
  List<int> offsets,
  bool useFixedHours,
  DateTime now,
) {
  final base = allDay ? _atHour(due, allDayAlertHour) : due;
  final out = <(DateTime, AlertKind)>[];
  for (final m in offsets) {
    final kind = m > 0
        ? AlertKind.antes
        : (m == 0 ? AlertKind.vencimiento : AlertKind.insistir);
    final fixedHour = useFixedHours ? _fixedHour(r.type, kind) : null;
    DateTime at;
    if (fixedHour == null) {
      at = _minusMinutes(base, m);
    } else {
      at = _minusMinutes(_atHour(due, fixedHour), m);
      if (kind == AlertKind.vencimiento && !allDay) {
        // Una fecha con hora antes de las 8:00 avisa a su hora, no después; y si
        // el aviso de la mañana ya pasó pero la hora no (p. ej. algo que no se
        // repite pospuesto por la tarde), avisa a su hora para no perderlo.
        if (due.isBefore(at) || (!at.isAfter(now) && due.isAfter(now))) at = due;
      }
    }
    out.add((at, kind));
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  return out;
}

/// Hora fija del plan para los avisos por defecto, o null si se usa la del vencimiento.
int? _fixedHour(ReminderType type, AlertKind kind) => switch (type) {
      ReminderType.fecha => kind == AlertKind.vencimiento ? 8 : 9,
      ReminderType.meDeben => 9,
      _ => null,
    };

/// "Insistir": después del vencimiento, cada [insistEveryDays] días, mientras no
/// empiece el siguiente vencimiento ([nextDue]).
void _addInsist(
  Reminder r,
  DateTime due,
  DateTime? nextDue,
  DateTime now,
  int maxCount,
  void Function(DateTime at, AlertKind kind) add,
) {
  final step = insistEveryDays[r.type];
  if (step == null || step < 1) return;
  final base = r.type == ReminderType.meDeben
      ? _atHour(due, 9)
      : (r.allDay ? _atHour(due, allDayAlertHour) : due);
  // Salta directo cerca de [now] en vez de recorrer todos los pasados.
  final gap = _calendarDays(base, now);
  var k = gap > step ? gap ~/ step : 1;
  var added = 0;
  for (var guard = 0; added < maxCount && guard < maxCount + 4; guard++, k++) {
    final at = _wallDay(base, base.day + k * step);
    if (nextDue != null && !at.isBefore(nextDue)) break;
    if (at.isAfter(now)) {
      add(at, AlertKind.insistir);
      added++;
    }
  }
}

/// [base] menos [minutes], contando los días enteros como días de calendario
/// (así un cambio de horario no corre el aviso una hora).
DateTime _minusMinutes(DateTime base, int minutes) {
  final days = minutes ~/ _day;
  final rest = minutes - days * _day;
  return _wallDay(base, base.day - days).subtract(Duration(minutes: rest));
}

DateTime _atHour(DateTime day, int hour) => day.isUtc
    ? DateTime.utc(day.year, day.month, day.day, hour)
    : DateTime(day.year, day.month, day.day, hour);

/// Mismo año, mes y hora que [time], con el día [day] (DateTime normaliza el desborde).
DateTime _wallDay(DateTime time, int day) => time.isUtc
    ? DateTime.utc(time.year, time.month, day, time.hour, time.minute, time.second)
    : DateTime(time.year, time.month, day, time.hour, time.minute, time.second);

int _calendarDays(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;
