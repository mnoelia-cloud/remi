// Posponer una repetición sin mover la serie. Dueño: data-engineer.
//
// Al posponer, solo cambia esta repetición: [Reminder.due] pasa a la nueva hora
// y [Reminder.anchorDue]/[Reminder.anchorAllDay] guardan dónde estaba. "Hecho"
// calcula el siguiente desde el ancla (ver `nextSeriesDue`), así una medicina
// de las 08:00 pospuesta a las 09:00 sigue mañana a las 08:00.
import 'doses.dart';
import 'models.dart';

/// Pospone [r] a [to]. Con [allDay], [to] se toma como día (a las 00:00).
///
/// - Si se repite: guarda el ancla la primera vez; si se pospone varias veces
///   seguidas conserva la primera. Volver justo al ancla la borra.
/// - Si no se repite: solo mueve `due` (y `allDay`), sin ancla.
///
/// No pone `updatedAt` ni `originDevice`: eso lo hace el repositorio al guardar.
Reminder postponeOccurrence(Reminder r, DateTime to, {bool allDay = false}) {
  final when = allDay ? DateTime(to.year, to.month, to.day) : to;
  // Una medicina de varias tomas también guarda el ancla: posponer una no mueve
  // los horarios siguientes.
  if (!r.repeat.repeats && !usesDoseTimes(r)) {
    return r.copyWith(due: when, allDay: allDay, clearAnchor: true);
  }
  final anchor = r.seriesDue;
  final anchorAllDay = r.seriesAllDay;
  if (when == anchor && allDay == anchorAllDay) {
    return r.copyWith(due: when, allDay: allDay, clearAnchor: true);
  }
  return r.copyWith(due: when, allDay: allDay, anchorDue: anchor, anchorAllDay: anchorAllDay);
}

/// Para el editor, al guardar: [edited] es lo que arma la pantalla y [before]
/// el recordatorio como estaba (null si es nuevo).
///
/// - Si la persona no tocó la fecha, la hora ni "todo el día" (y sigue
///   repitiéndose), conserva el ancla de [before]: editar el título de una
///   repetición pospuesta no mueve la serie.
/// - Si los cambió a mano, borra el ancla: la serie sigue desde la fecha nueva.
Reminder carryPostponeAnchor(Reminder edited, Reminder? before) {
  final anchor = before?.anchorDue;
  final sameWhen = before != null && edited.due == before.due && edited.allDay == before.allDay;
  if (anchor == null || !sameWhen || (!edited.repeat.repeats && !usesDoseTimes(edited))) {
    return edited.copyWith(clearAnchor: true);
  }
  return edited.copyWith(anchorDue: anchor, anchorAllDay: before.anchorAllDay);
}
