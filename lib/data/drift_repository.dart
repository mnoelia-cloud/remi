import 'package:drift/drift.dart';

import '../domain/models.dart';
import 'db/database.dart';
import 'db/reminder_mapping.dart';
import 'repository_rules.dart';

/// [ReminderRepository] sobre la base cifrada (drift + SQLite3 Multiple Ciphers).
///
/// Misma conducta que [InMemoryReminderRepository]: borrado lógico,
/// `updatedAt`/`originDevice` en cada cambio, "Hecho" crea el siguiente si se
/// repite y "Deshacer" lo revierte. [close] cierra también la base.
class DriftReminderRepository implements ReminderStore {
  DriftReminderRepository(this.db, {required String deviceId, DateTime Function()? clock})
      : _rules = RepositoryRules(deviceId: deviceId, clock: clock);

  final RemiDatabase db;
  final RepositoryRules _rules;

  @override
  Stream<List<Reminder>> watchAll() =>
      _query((t) => t.deleted.equals(false)).watch().map(_toDomain);

  @override
  Stream<List<Reminder>> watchActive() => _query(
        (t) => t.deleted.equals(false) & t.status.equals(ReminderStatus.activo.name),
      ).watch().map(_toDomain);

  @override
  Future<List<Reminder>> allIncludingDeleted() async =>
      _toDomain(await _query((_) => const Constant(true)).get());

  @override
  Future<Reminder?> byId(String id) async {
    final row = await _row(id);
    return (row == null || row.deleted) ? null : reminderFromRow(row);
  }

  @override
  Future<Reminder> save(Reminder reminder) async {
    final r = _rules.prepareForSave(reminder);
    await _upsert(r);
    return r;
  }

  @override
  Future<void> delete(String id) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null || row.deleted) return;
      await _upsert(_rules.tombstone(reminderFromRow(row)));
    });
  }

  @override
  Future<Reminder?> complete(String id) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null) return null;
      final current = reminderFromRow(row);
      if (!current.isActive) return null;
      await _upsert(_rules.markDone(current));
      final next = _rules.nextAfterComplete(current);
      if (next == null) return null;
      await db.into(db.reminders).insert(reminderToCompanion(next, spawnedFrom: id));
      return next;
    });
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null || row.deleted) return;
      final current = reminderFromRow(row);
      final wasDone = current.status == ReminderStatus.hecho;
      if (wasDone) await _upsert(_rules.reopen(current));

      // Solo se borra lo que creó "Hecho" en este recordatorio.
      final List<ReminderRow> candidates;
      if (createdNextId != null) {
        final next = await _row(createdNextId);
        candidates = next == null ? const [] : [next];
      } else if (wasDone) {
        candidates = await (db.select(db.reminders)
              ..where((t) =>
                  t.spawnedFrom.equals(id) &
                  t.deleted.equals(false) &
                  t.status.equals(ReminderStatus.activo.name)))
            .get();
      } else {
        candidates = const [];
      }
      for (final next in candidates) {
        if (next.deleted || next.spawnedFrom != id) continue;
        await _upsert(_rules.tombstone(reminderFromRow(next)));
      }
    });
  }

  @override
  Future<void> close() => db.close();

  SimpleSelectStatement<$RemindersTable, ReminderRow> _query(
    Expression<bool> Function($RemindersTable t) where,
  ) {
    return db.select(db.reminders)
      ..where(where)
      ..orderBy([(t) => OrderingTerm.asc(t.due), (t) => OrderingTerm.asc(t.id)]);
  }

  Future<ReminderRow?> _row(String id) =>
      (db.select(db.reminders)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<void> _upsert(Reminder r) =>
      db.into(db.reminders).insertOnConflictUpdate(reminderToCompanion(r));

  static List<Reminder> _toDomain(List<ReminderRow> rows) =>
      List.unmodifiable(rows.map(reminderFromRow));
}
