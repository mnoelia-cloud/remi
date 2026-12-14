import '../domain/models.dart';
import '../domain/recurrence.dart';
import '../domain/repository.dart';
import 'ids.dart';
import 'wall_clock.dart';

/// Lo que la sincronización (fase 3) necesita además de [ReminderRepository]:
/// ver también los borrados (lápidas) para no revivirlos.
abstract interface class ReminderStore implements ReminderRepository {
  /// Todos, incluidos los borrados, ordenados por vencimiento.
  Future<List<Reminder>> allIncludingDeleted();
}

/// Reglas que comparten [DriftReminderRepository] e [InMemoryReminderRepository]
/// para que se comporten igual: sellos de cambio, "Hecho" que crea el siguiente
/// y normalización de fechas.
class RepositoryRules {
  RepositoryRules({required this.deviceId, DateTime Function()? clock})
      : clock = clock ?? DateTime.now;

  /// Dispositivo que hace los cambios (`originDevice`).
  final String deviceId;

  /// Reloj (inyectable en pruebas).
  final DateTime Function() clock;

  /// `updatedAt`: ahora, en UTC y con milisegundos (lo que guarda la base).
  DateTime stamp() => utcMillis(clock().millisecondsSinceEpoch);

  /// Lo que se guarda en [ReminderRepository.save]: id nuevo si viene vacío,
  /// fechas en hora local de pared, `updatedAt` y `originDevice`. El ancla de
  /// posponer ([Reminder.anchorDue]) se guarda tal cual la trae [r].
  Reminder prepareForSave(Reminder r) {
    final until = r.repeat.until;
    final anchor = r.anchorDue;
    return r.copyWith(
      id: r.id.isEmpty ? newId() : null,
      due: normalizeWallClock(r.due),
      anchorDue: anchor == null ? null : normalizeWallClock(anchor),
      repeat: until == null
          ? null
          : RepeatRule(
              freq: r.repeat.freq,
              interval: r.repeat.interval,
              weekdays: r.repeat.weekdays,
              dayOfMonth: r.repeat.dayOfMonth,
              until: normalizeWallClock(until),
            ),
      updatedAt: stamp(),
      originDevice: deviceId,
    );
  }

  Reminder markDone(Reminder r) => r.copyWith(
        status: ReminderStatus.hecho,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  Reminder reopen(Reminder r) => r.copyWith(
        status: ReminderStatus.activo,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  /// Borrado lógico: queda como lápida para que la sincronización no lo reviva.
  Reminder tombstone(Reminder r) => r.copyWith(
        deleted: true,
        updatedAt: stamp(),
        originDevice: deviceId,
      );

  /// El recordatorio que crea "Hecho" en [done] si se repite, o null.
  ///
  /// - La regla se guarda con `dayOfMonth` fijo ([pinDayOfMonth]) para no perder
  ///   el 29, 30 o 31 después de un mes corto.
  /// - Dinero (deudas y facturas): el siguiente vencimiento en orden, aunque ya
  ///   haya pasado; no se saltea ninguna factura.
  /// - Lo demás (tareas, medicinas, fechas…): se saltean los vencimientos de días
  ///   anteriores a hoy; una medicina diaria atrasada sigue desde hoy.
  /// - Si [done] se pospuso, el siguiente sale del ancla ([Reminder.seriesDue]),
  ///   con su hora y su "todo el día" originales, y nace sin ancla.
  Reminder? nextAfterComplete(Reminder done) {
    if (!done.repeat.repeats) return null;
    final anchor = done.seriesDue;
    final rule = pinDayOfMonth(done.repeat, anchor);
    var next = nextOccurrence(rule, anchor);
    if (!done.type.hasAmount) {
      final now = clock();
      final today = DateTime(now.year, now.month, now.day);
      for (var i = 0; next != null && next.isBefore(today) && i < 100000; i++) {
        next = nextOccurrence(rule, next);
      }
    }
    if (next == null) return null;
    return done.copyWith(
      id: newId(),
      due: normalizeWallClock(next),
      allDay: done.seriesAllDay,
      clearAnchor: true,
      repeat: rule,
      status: ReminderStatus.activo,
      deleted: false,
      updatedAt: stamp(),
      originDevice: deviceId,
    );
  }
}

/// Orden de las listas: por vencimiento y luego por id (estable).
int compareByDue(Reminder a, Reminder b) {
  final c = a.due.compareTo(b.due);
  return c != 0 ? c : a.id.compareTo(b.id);
}
