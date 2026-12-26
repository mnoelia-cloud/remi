// Calendario del mes (fase 5). Dueño: data-engineer.
import 'doses.dart';
import 'models.dart';
import 'recurrence.dart';

/// Tope de repeticiones que se recorren por recordatorio.
const int _guard = 100000;

/// Qué hay cada día entre [from] y [to] (los dos días incluidos): los
/// recordatorios **activos** en su `due` y sus repeticiones futuras. La clave es
/// el día a las 00:00; los días sin nada no están.
///
/// Las repeticiones son copias de solo lectura (mismo id, con el `due` de ese
/// día): para editar o completar usa el recordatorio original (`byId`). Una
/// medicina de varias tomas aparece una vez por día (en los días siguientes, a la
/// hora de la primera toma).
///
/// Con [now], no se proyectan repeticiones en días anteriores a hoy (salvo en
/// deudas y facturas, que no saltean vencimientos). Pásalo siempre desde la UI.
Map<DateTime, List<Reminder>> occurrencesInRange(
  List<Reminder> all,
  DateTime from,
  DateTime to, {
  DateTime? now,
}) {
  final start = DateTime(from.year, from.month, from.day);
  final end = DateTime(to.year, to.month, to.day + 1);
  final today = now == null ? null : DateTime(now.year, now.month, now.day);
  final found = <DateTime, List<Reminder>>{};

  void add(Reminder r) {
    if (r.due.isBefore(start) || !r.due.isBefore(end)) return;
    found.putIfAbsent(DateTime(r.due.year, r.due.month, r.due.day), () => []).add(r);
  }

  for (final r in all) {
    if (!r.isActive) continue;
    add(r);
    if (!r.repeat.repeats) continue;
    final rule = pinDayOfMonth(r.repeat, r.seriesDue);
    DateTime? due = r.seriesDue;
    for (var i = 0; i < _guard; i++) {
      // Por días: las demás tomas del mismo día ya están representadas.
      due = nextOccurrence(rule, due!);
      if (due == null || !due.isBefore(end)) break;
      if (today != null && due.isBefore(today) && !r.type.hasAmount) continue;
      var at = due;
      if (usesDoseTimes(r)) {
        final m = r.doseTimes.first;
        at = DateTime(due.year, due.month, due.day, m ~/ 60, m % 60);
      }
      add(r.copyWith(
        due: at,
        allDay: !usesDoseTimes(r) && r.seriesAllDay,
        clearAnchor: true,
      ));
    }
  }

  for (final list in found.values) {
    list.sort((a, b) {
      final c = a.due.compareTo(b.due);
      if (c != 0) return c;
      if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
      final t = a.title.compareTo(b.title);
      return t != 0 ? t : a.id.compareTo(b.id);
    });
  }
  return {for (final k in found.keys.toList()..sort()) k: found[k]!};
}
