import 'package:drift/drift.dart';

import '../../domain/doses.dart' show normalizeDoseTimes;
import '../../domain/models.dart';
import '../wall_clock.dart';
import 'database.dart';

/// Fila de la base → `Reminder`. Tolera valores desconocidos (p. ej. un tipo
/// nuevo que llegó por sincronización desde una versión más nueva).
Reminder reminderFromRow(ReminderRow row) {
  return Reminder(
    id: row.id,
    type: _byName(ReminderType.values, row.type, ReminderType.tarea),
    title: row.title,
    notes: row.notes,
    listName: row.listName,
    due: parseWallClock(row.due),
    timeZone: row.timeZone,
    allDay: row.allDay,
    repeat: RepeatRule(
      freq: _byName(RepeatFreq.values, row.repeatFreq, RepeatFreq.ninguna),
      interval: row.repeatInterval,
      weekdays: _intList(row.repeatWeekdays),
      dayOfMonth: row.repeatDayOfMonth,
      until: row.repeatUntil == null ? null : parseWallClock(row.repeatUntil!),
    ),
    alertOffsetsMinutes: row.alertOffsets == null ? null : _intList(row.alertOffsets!),
    status: _byName(ReminderStatus.values, row.status, ReminderStatus.activo),
    personId: row.personId,
    amountCents: row.amountCents,
    currency: row.currency,
    updatedAt: utcMillis(row.updatedAt),
    originDevice: row.originDevice,
    deleted: row.deleted,
    anchorDue: row.anchorDue == null ? null : parseWallClock(row.anchorDue!),
    anchorAllDay: row.anchorDue != null && row.anchorAllDay,
    doseTimes: normalizeDoseTimes(_intList(row.doseTimes)),
    doseUnits: row.doseUnits,
    stockWarnDays: row.stockWarnDays,
    lentOn: row.lentOn == null ? null : parseWallClock(row.lentOn!),
  );
}

/// `Reminder` → fila completa para insertar o actualizar. [spawnedFrom] solo se
/// escribe si se pasa (al crear el siguiente con "Hecho"); si no, se conserva.
/// [fieldStamps] (JSON) se escribe si se pasa; la fusión de la sincronización
/// siempre lo pasa, y [spawnedFromValue] fija ese vínculo incluso a null.
RemindersCompanion reminderToCompanion(
  Reminder r, {
  String? spawnedFrom,
  Value<String?>? spawnedFromValue,
  String? fieldStamps,
}) {
  final offsets = r.alertOffsetsMinutes;
  final until = r.repeat.until;
  final anchor = r.anchorDue;
  return RemindersCompanion(
    id: Value(r.id),
    type: Value(r.type.name),
    title: Value(r.title),
    notes: Value(r.notes),
    listName: Value(r.listName),
    due: Value(formatWallClock(r.due)),
    timeZone: Value(r.timeZone),
    allDay: Value(r.allDay),
    repeatFreq: Value(r.repeat.freq.name),
    repeatInterval: Value(r.repeat.interval),
    repeatWeekdays: Value(r.repeat.weekdays.join(',')),
    repeatDayOfMonth: Value(r.repeat.dayOfMonth),
    repeatUntil: Value(until == null ? null : formatWallClock(until)),
    alertOffsets: Value(offsets?.join(',')),
    status: Value(r.status.name),
    personId: Value(r.personId),
    amountCents: Value(r.amountCents),
    currency: Value(r.currency),
    updatedAt: Value(r.updatedAt.millisecondsSinceEpoch),
    originDevice: Value(r.originDevice),
    deleted: Value(r.deleted),
    spawnedFrom: spawnedFromValue ?? (spawnedFrom == null ? const Value.absent() : Value(spawnedFrom)),
    fieldStamps: fieldStamps == null ? const Value.absent() : Value(fieldStamps),
    anchorDue: Value(anchor == null ? null : formatWallClock(anchor)),
    anchorAllDay: Value(anchor != null && r.anchorAllDay),
    doseTimes: Value(r.doseTimes.join(',')),
    doseUnits: Value(r.doseUnits),
    stockWarnDays: Value(r.stockWarnDays),
    lentOn: Value(r.lentOn == null ? null : formatWallClock(r.lentOn!)),
  );
}

T _byName<T extends Enum>(List<T> values, String name, T fallback) =>
    values.asNameMap()[name] ?? fallback;

List<int> _intList(String s) => [
      for (final part in s.split(',')) ?int.tryParse(part.trim()),
    ];
