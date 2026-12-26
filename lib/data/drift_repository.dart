import 'package:drift/drift.dart';

import '../domain/doses.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/repository.dart';
import 'db/database.dart';
import 'db/medicine_mapping.dart';
import 'db/money_mapping.dart';
import 'db/reminder_mapping.dart';
import 'repository_rules.dart';
import 'sync_mapping.dart';
import 'sync_store.dart';
import 'db/sync_rows.dart';

/// [RemiStore] sobre la base cifrada (drift + SQLite3 Multiple Ciphers):
/// recordatorios, personas, pagos, tomas, fotos y preferencias de este
/// dispositivo.
///
/// Misma conducta que [InMemoryReminderRepository]: borrado lógico,
/// `updatedAt`/`originDevice` en cada cambio, "Hecho" crea el siguiente si se
/// repite y "Deshacer" lo revierte. [close] cierra también la base.
class DriftReminderRepository implements RemiStore, BatchReminderRepository {
  DriftReminderRepository(
    this.db, {
    required String deviceId,
    DateTime Function()? clock,
    String Function()? localTimeZone,
  }) : _rules = RepositoryRules(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone);

  final RemiDatabase db;
  final RepositoryRules _rules;

  /// Tomas y fotos que se borraron junto con su recordatorio, para que
  /// "Deshacer" (guardarlo de nuevo) las devuelva. Solo en memoria.
  final Map<String, ({List<DoseEntry> doses, List<Attachment> photos})> _removed = {};

  // ---- Recordatorios ----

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

  /// Una deuda activa que queda saldada al guardarla (p. ej. se bajó el monto
  /// a lo ya pagado) se completa y devuelve hecha.
  @override
  Future<Reminder> save(Reminder reminder) => db.transaction(() => _save(reminder));

  @override
  Future<List<Reminder>> saveAll(List<Reminder> reminders) {
    return db.transaction(() async => [for (final r in reminders) await _save(r)]);
  }

  /// El cuerpo de [save]; se llama dentro de una transacción.
  Future<Reminder> _save(Reminder reminder) async {
    final r = _rules.prepareForSave(reminder);
    final undeleted = !r.deleted && ((await _row(r.id))?.deleted ?? false);
    await _upsert(r);
    if (undeleted) await _revive(r.id);
    if (r.deleted || !_rules.paymentCompletes(r, balanceCents(r, await _paymentsOf(r.id)))) return r;
    await _complete(r);
    return reminderFromRow((await _row(r.id))!);
  }

  @override
  Future<void> delete(String id) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null || row.deleted) return;
      await _upsert(_rules.tombstone(reminderFromRow(row)));
      final removed = await _removeChildren(id);
      if (removed.doses.isNotEmpty || removed.photos.isNotEmpty) _removed[id] = removed;
    });
  }

  @override
  Future<Reminder?> complete(String id) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null) return null;
      final current = reminderFromRow(row);
      if (!current.isActive) return null;
      if (current.type == ReminderType.medicina) {
        await _recordDose(current, DoseKind.tomada);
        return null;
      }
      final left = _rules.settlementCents(current, await _paymentsOf(id));
      if (left > 0) await _upsertPayment(_rules.settlement(current, left));
      return _complete(current);
    });
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) {
    return db.transaction(() async {
      final row = await _row(id);
      if (row == null || row.deleted) return;
      final current = reminderFromRow(row);
      if (current.type == ReminderType.medicina && createdNextId == null) {
        final dose = _rules.lastDose(await _dosesOf(id));
        if (dose != null) {
          await _undoDose(dose);
          return;
        }
      }
      final wasDone = current.status == ReminderStatus.hecho;
      if (wasDone) {
        await _upsert(_rules.reopen(current));
        // Quita el pago con el que "Hecho" saldó la deuda.
        final settled = await (db.select(db.payments)
              ..where((t) =>
                  t.reminderId.equals(id) & t.fromComplete.equals(true) & t.deleted.equals(false)))
            .get();
        for (final p in settled) {
          await _upsertPayment(_rules.tombstonePayment(paymentFromRow(p)));
        }
      }
      await _dropNext(current, createdNextId: createdNextId, wasDone: wasDone);
    });
  }

  // ---- Personas ----

  @override
  Stream<List<Person>> watchPeople() =>
      (db.select(db.people)..where((t) => t.deleted.equals(false))).watch().map(_peopleToDomain);

  @override
  Future<Person?> personById(String id) async {
    final row = await _personRow(id);
    return (row == null || row.deleted) ? null : personFromRow(row);
  }

  @override
  Future<Person> savePerson(Person person) async {
    final p = _rules.preparePerson(person);
    await _upsertPerson(p);
    return p;
  }

  @override
  Future<void> deletePerson(String id) {
    return db.transaction(() async {
      final row = await _personRow(id);
      if (row == null || row.deleted) return;
      await _upsertPerson(_rules.tombstonePerson(personFromRow(row)));
      final named = await (db.select(db.reminders)
            ..where((t) => t.personId.equals(id) & t.deleted.equals(false)))
          .get();
      for (final r in named) {
        await _upsert(_rules.unlinkPerson(reminderFromRow(r)));
      }
    });
  }

  @override
  Future<List<Person>> allPeopleIncludingDeleted() async =>
      _peopleToDomain(await db.select(db.people).get());

  // ---- Pagos ----

  @override
  Stream<List<Payment>> watchPayments({String? reminderId}) {
    final q = db.select(db.payments)
      ..where((t) {
        final alive = t.deleted.equals(false);
        return reminderId == null ? alive : alive & t.reminderId.equals(reminderId);
      })
      ..orderBy(_paymentOrder);
    return q.watch().map(_paymentsToDomain);
  }

  @override
  Future<PaymentResult> addPayment(Payment payment) {
    return db.transaction(() async {
      final row = await _row(payment.reminderId);
      if (row == null || row.deleted) throw ArgumentError('La deuda del pago no existe.');
      final current = reminderFromRow(row);
      final p = _rules.preparePayment(payment);
      await _upsertPayment(p);
      var completed = false;
      Reminder? next;
      if (_rules.paymentCompletes(current, balanceCents(current, await _paymentsOf(current.id)))) {
        completed = true;
        next = await _complete(current);
      }
      return PaymentResult(payment: p, completed: completed, createdNextId: next?.id);
    });
  }

  /// Si la deuda se reabre, el siguiente que creó su "Hecho" se borra solo si
  /// nadie lo tocó ([RepositoryRules.nextUntouched]); por eso no hace falta
  /// pasar su id.
  @override
  Future<void> deletePayment(String id) {
    return db.transaction(() async {
      final row = await (db.select(db.payments)..where((t) => t.id.equals(id))).getSingleOrNull();
      if (row == null || row.deleted) return;
      final debtRow = await _row(row.reminderId);
      final debt = debtRow == null ? null : reminderFromRow(debtRow);
      final before = debt == null ? 0 : balanceCents(debt, await _paymentsOf(debt.id));
      await _upsertPayment(_rules.tombstonePayment(paymentFromRow(row)));
      if (debt == null) return;
      final after = balanceCents(debt, await _paymentsOf(debt.id));
      if (!_rules.paymentReopens(debt, before, after)) return;
      await _upsert(_rules.reopen(debt));
      // Los pagos que quedan ya no son "de Hecho": un "Deshacer" posterior no
      // los toca. Cada cambio se sella para la sincronización.
      for (final q in await _paymentsOf(debt.id)) {
        if (q.fromComplete) await _upsertPayment(_rules.releaseSettlement(q));
      }
      await _dropNext(debt, wasDone: true);
    });
  }

  @override
  Future<List<Payment>> allPaymentsIncludingDeleted() async =>
      _paymentsToDomain(await (db.select(db.payments)..orderBy(_paymentOrder)).get());

  // ---- Medicinas ----

  @override
  Stream<List<DoseEntry>> watchDoses({String? reminderId}) {
    final q = db.select(db.doseLog)
      ..where((t) {
        final alive = t.deleted.equals(false);
        return reminderId == null ? alive : alive & t.reminderId.equals(reminderId);
      });
    return q.watch().map((rows) => List.unmodifiable(rows.map(doseFromRow).toList()..sort(compareDoses)));
  }

  @override
  Future<DoseEntry?> takeDose(String reminderId, {DateTime? at}) =>
      _doseAction(reminderId, DoseKind.tomada, at);

  @override
  Future<DoseEntry?> skipDose(String reminderId, {DateTime? at}) =>
      _doseAction(reminderId, DoseKind.salteada, at);

  @override
  Future<void> undoDose(String doseId) {
    return db.transaction(() async {
      final row = await _doseRow(doseId);
      if (row == null || row.deleted) return;
      await _undoDose(doseFromRow(row));
    });
  }

  @override
  Future<DoseEntry> addStock(String reminderId, int units) {
    if (units <= 0) throw ArgumentError('La carga debe ser mayor que cero.');
    return db.transaction(() async {
      final entry = _rules.stockEntry(await _medicine(reminderId), DoseKind.carga, units);
      await _upsertDose(entry);
      return entry;
    });
  }

  @override
  Future<DoseEntry> setStock(String reminderId, int units) {
    if (units < 0) throw ArgumentError('El stock no puede ser negativo.');
    return db.transaction(() async {
      final r = await _medicine(reminderId);
      final current = stockRemaining(reminderId, await _dosesOf(reminderId)) ?? 0;
      final entry = _rules.stockEntry(r, DoseKind.ajuste, units - current);
      await _upsertDose(entry);
      return entry;
    });
  }

  // ---- Fotos ----

  @override
  Stream<List<Attachment>> watchAttachments({String? reminderId}) {
    final q = db.select(db.attachments)
      ..where((t) {
        final alive = t.deleted.equals(false);
        return reminderId == null ? alive : alive & t.reminderId.equals(reminderId);
      });
    return q
        .watch()
        .map((rows) => List.unmodifiable(rows.map(attachmentFromRow).toList()..sort(compareAttachments)));
  }

  @override
  Future<Attachment> addAttachment({
    required String reminderId,
    required List<int> bytes,
    String mime = 'image/jpeg',
  }) {
    return db.transaction(() async {
      final row = await _row(reminderId);
      if (row == null || row.deleted) throw ArgumentError('El recordatorio de la foto no existe.');
      final photo =
          _rules.prepareAttachment(reminderId, bytes, mime, (await _photoIdsOf(reminderId)).length);
      await _upsertAttachment(photo);
      return photo;
    });
  }

  @override
  Future<void> deleteAttachment(String id) {
    return db.transaction(() async {
      final row = await _attachmentRow(id);
      if (row == null || row.deleted) return;
      await _upsertAttachment(_rules.tombstoneAttachment(attachmentFromRow(row)));
    });
  }

  // ---- Preferencias de este dispositivo ----

  @override
  Future<String?> readSetting(String key) async {
    final row = await (db.select(db.localSettings)..where((t) => t.key.equals(key)))
        .getSingleOrNull();
    return row?.value;
  }

  @override
  Future<void> writeSetting(String key, String value) => db
      .into(db.localSettings)
      .insertOnConflictUpdate(LocalSettingsCompanion(key: Value(key), value: Value(value)));

  @override
  Future<void> close() => db.close();

  // ---- Interno ----

  Future<DoseEntry?> _doseAction(String reminderId, DoseKind kind, DateTime? at) {
    return db.transaction(() async {
      final row = await _row(reminderId);
      if (row == null || row.deleted) return null;
      return _recordDose(reminderFromRow(row), kind, at: at);
    });
  }

  Future<DoseEntry?> _recordDose(Reminder r, DoseKind kind, {DateTime? at}) async {
    final result = _rules.recordDose(r, kind, await _dosesOf(r.id), at: at);
    if (result.entry != null) await _upsertDose(result.entry!);
    if (result.reminder != null) await _upsert(result.reminder!);
    return result.entry;
  }

  Future<void> _undoDose(DoseEntry dose) async {
    final row = await _row(dose.reminderId);
    final restored = row == null ? null : _rules.restoreBeforeDose(reminderFromRow(row), dose);
    await _upsertDose(_rules.tombstoneDose(dose));
    if (restored != null) await _upsert(restored);
  }

  Future<Reminder> _medicine(String id) async {
    final row = await _row(id);
    if (row == null || row.deleted || row.type != ReminderType.medicina.name) {
      throw ArgumentError('La medicina no existe.');
    }
    return reminderFromRow(row);
  }

  /// Lápidas para las tomas y fotos vivas de [reminderId]; devuelve cómo estaban.
  Future<({List<DoseEntry> doses, List<Attachment> photos})> _removeChildren(String reminderId) async {
    final doses = await _dosesOf(reminderId);
    for (final d in doses) {
      await _upsertDose(_rules.tombstoneDose(d));
    }
    final photos = <Attachment>[];
    for (final id in await _photoIdsOf(reminderId)) {
      final photo = attachmentFromRow((await _attachmentRow(id))!);
      photos.add(photo);
      await _upsertAttachment(_rules.tombstoneAttachment(photo));
    }
    return (doses: doses, photos: photos);
  }

  Future<void> _revive(String reminderId) async {
    final removed = _removed[reminderId];
    if (removed == null) return;
    for (final d in removed.doses) {
      if ((await _doseRow(d.id))?.deleted ?? false) await _upsertDose(_rules.reviveDose(d));
    }
    for (final a in removed.photos) {
      if ((await _attachmentRow(a.id))?.deleted ?? false) {
        await _upsertAttachment(_rules.reviveAttachment(a));
      }
    }
  }

  Future<DoseRow?> _doseRow(String id) =>
      (db.select(db.doseLog)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<AttachmentRow?> _attachmentRow(String id) =>
      (db.select(db.attachments)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<DoseEntry>> _dosesOf(String reminderId) async => [
        for (final row in await (db.select(db.doseLog)
              ..where((t) => t.reminderId.equals(reminderId) & t.deleted.equals(false)))
            .get())
          doseFromRow(row),
      ];

  /// Ids de fotos vivas (de [reminderId] o todas), sin leer su contenido.
  Future<List<String>> _photoIdsOf([String? reminderId]) {
    var where = db.attachments.deleted.equals(false);
    if (reminderId != null) where = where & db.attachments.reminderId.equals(reminderId);
    final q = db.selectOnly(db.attachments)
      ..addColumns([db.attachments.id])
      ..where(where)
      ..orderBy([OrderingTerm.asc(db.attachments.id)]);
    return q.map((row) => row.read(db.attachments.id)!).get();
  }

  Future<void> _upsertDose(DoseEntry d) async {
    final old = await _doseRow(d.id);
    final oldFields = old == null ? null : doseRowFields(old);
    final stamps = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null ? const {} : fillStamps(oldFields!, decodeStamps(old.fieldStamps), old.updatedAt),
      newFields: doseFields(d),
      at: d.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    await db.into(db.doseLog)
        .insertOnConflictUpdate(doseToCompanion(d, fieldStamps: encodeStamps(stamps)));
  }

  Future<void> _upsertAttachment(Attachment a) async {
    final old = await _attachmentRow(a.id);
    final oldFields = old == null ? null : attachmentRowFields(old);
    final stamps = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null ? const {} : fillStamps(oldFields!, decodeStamps(old.fieldStamps), old.updatedAt),
      newFields: attachmentFields(a),
      at: a.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    await db.into(db.attachments)
        .insertOnConflictUpdate(attachmentToCompanion(a, fieldStamps: encodeStamps(stamps)));
  }

  /// Marca hecho y crea el siguiente si se repite (lo devuelve), salvo que ya
  /// haya uno vivo creado por un "Hecho" anterior de [current]. Dentro de una
  /// transacción.
  Future<Reminder?> _complete(Reminder current) async {
    final live = await (db.select(db.reminders)
          ..where((t) => t.spawnedFrom.equals(current.id) & t.deleted.equals(false))
          ..limit(1))
        .getSingleOrNull();
    final c = _rules.completion(current, hasLiveNext: live != null);
    await _upsert(c.done);
    final next = c.next;
    if (next == null) return null;
    await _upsert(next, spawnedFrom: current.id);
    return next;
  }

  /// Al reabrir [parent] (leído antes de reabrirlo), borra lo que creó su
  /// "Hecho" y nadie tocó: [createdNextId] o, si no se da y estaba hecho, los
  /// siguientes que creó.
  Future<void> _dropNext(Reminder parent, {String? createdNextId, required bool wasDone}) async {
    final List<ReminderRow> candidates;
    if (createdNextId != null) {
      final next = await _row(createdNextId);
      candidates = next == null ? const [] : [next];
    } else if (wasDone) {
      candidates = await (db.select(db.reminders)
            ..where((t) => t.spawnedFrom.equals(parent.id) & t.deleted.equals(false)))
          .get();
    } else {
      candidates = const [];
    }
    for (final row in candidates) {
      if (row.deleted || row.spawnedFrom != parent.id) continue;
      final next = reminderFromRow(row);
      if (!_rules.nextUntouched(parent, next, await _paymentsOf(next.id))) continue;
      await _upsert(_rules.tombstone(next));
    }
  }

  SimpleSelectStatement<$RemindersTable, ReminderRow> _query(
    Expression<bool> Function($RemindersTable t) where,
  ) {
    return db.select(db.reminders)
      ..where(where)
      ..orderBy([(t) => OrderingTerm.asc(t.due), (t) => OrderingTerm.asc(t.id)]);
  }

  Future<ReminderRow?> _row(String id) =>
      (db.select(db.reminders)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<PersonRow?> _personRow(String id) =>
      (db.select(db.people)..where((t) => t.id.equals(id))).getSingleOrNull();

  Future<List<Payment>> _paymentsOf(String reminderId) async => _paymentsToDomain(
        await (db.select(db.payments)
              ..where((t) => t.reminderId.equals(reminderId) & t.deleted.equals(false)))
            .get(),
      );

  /// Guarda [r] sellando solo los campos que cambiaron (`field_stamps`).
  /// [spawnedFrom] solo se da al crear el siguiente de un "Hecho".
  Future<void> _upsert(Reminder r, {String? spawnedFrom}) async {
    final old = await _row(r.id);
    final oldFields = old == null ? null : reminderRowFields(old);
    final stamps = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null ? const {} : fillStamps(oldFields!, decodeStamps(old.fieldStamps), old.updatedAt),
      newFields: reminderFields(r, spawnedFrom: spawnedFrom ?? old?.spawnedFrom),
      at: r.updatedAt.millisecondsSinceEpoch,
    );
    await db.into(db.reminders).insertOnConflictUpdate(
        reminderToCompanion(r, spawnedFrom: spawnedFrom, fieldStamps: encodeStamps(stamps)));
  }

  Future<void> _upsertPayment(Payment p) async {
    final old = await (db.select(db.payments)..where((t) => t.id.equals(p.id))).getSingleOrNull();
    final oldFields = old == null ? null : paymentRowFields(old);
    final stamps = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null ? const {} : fillStamps(oldFields!, decodeStamps(old.fieldStamps), old.updatedAt),
      newFields: paymentFields(p),
      at: p.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    await db.into(db.payments)
        .insertOnConflictUpdate(paymentToCompanion(p, fieldStamps: encodeStamps(stamps)));
  }

  Future<void> _upsertPerson(Person p) async {
    final old = await _personRow(p.id);
    final oldFields = old == null ? null : personRowFields(old);
    final stamps = sealStamps(
      oldFields: oldFields,
      oldStamps: old == null ? const {} : fillStamps(oldFields!, decodeStamps(old.fieldStamps), old.updatedAt),
      newFields: personFields(p),
      at: p.updatedAt?.millisecondsSinceEpoch ?? 0,
    );
    await db.into(db.people)
        .insertOnConflictUpdate(personToCompanion(p, fieldStamps: encodeStamps(stamps)));
  }

  // ---- Sincronización (SyncStore) ----

  @override
  Future<List<SyncRow>> exportAll() async => _export(photos: true);

  @override
  Future<List<SyncRow>> rowsWithoutPhotos() async => _export(photos: false);

  Future<List<SyncRow>> _export({required bool photos}) async {
    final attachments = db.select(db.attachments);
    if (!photos) attachments.where((t) => t.deleted.equals(true));
    return clampRows([
      for (final r in await db.select(db.reminders).get()) reminderSyncRow(r),
      for (final p in await db.select(db.people).get()) personSyncRow(p),
      for (final p in await db.select(db.payments).get()) paymentSyncRow(p),
      for (final d in await db.select(db.doseLog).get()) doseSyncRow(d),
      for (final a in await attachments.get()) attachmentSyncRow(a),
    ], _rules.clock());
  }

  @override
  Future<List<String>> photoIds() => _photoIdsOf();

  @override
  Future<List<SyncRow>> photoRows(Iterable<String> ids) async {
    final rows = <SyncRow>[];
    for (final id in ids) {
      final row = await _attachmentRow(id);
      if (row != null && !row.deleted) rows.add(attachmentSyncRow(row));
    }
    return clampRows(rows, _rules.clock());
  }

  @override
  Future<Map<String, int>> versionVector() async => versionVectorOf(await exportAll());

  @override
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector) async =>
      rowsNewerThanOf(await exportAll(), vector);

  @override
  Future<SyncApplyResult> applyRows(List<SyncRow> rows) async {
    final now = _rules.clock();
    // Valida y normaliza todo antes de abrir la transacción: una fila mala no deja nada a medias.
    final incoming = foldIncoming(rows, canonicalRow, now);
    return db.transaction(() async {
      var applied = 0;
      final debts = <String>{};
      final paymentsChanged = <String>{};
      // Recordatorios tocados por las tomas y fotos que llegaron.
      final parents = <String>{};
      for (final row in incoming) {
        final existing = await _syncRow(row.kind, row.id);
        final merged = mergeRows(existing ?? row, row, now: now);
        if (existing != null && merged == existing) continue;
        await _writeSyncRow(merged);
        applied++;
        switch (merged.kind) {
          case SyncKind.reminder:
            debts.add(merged.id);
            parents.add(merged.id);
          case SyncKind.payment:
            final debt = merged.fields['reminderId'] as String;
            debts.add(debt);
            paymentsChanged.add(debt);
          case SyncKind.dose || SyncKind.attachment:
            parents.add(merged.fields['reminderId'] as String);
          case SyncKind.person:
            break;
        }
      }
      for (final id in debts) {
        final row = await _row(id);
        if (row == null || row.deleted) continue;
        final debt = reminderFromRow(row);
        final fixed = _rules.reconcileWithBalance(debt, balanceCents(debt, await _paymentsOf(id)),
            paymentsChanged: paymentsChanged.contains(id));
        if (fixed != null) await _upsert(fixed);
      }
      for (final id in parents) {
        final row = await _row(id);
        // Sin recordatorio todavía: se guardan igual y esperan.
        if (row == null) continue;
        if (row.deleted) {
          await _removeChildren(id);
        } else {
          final fixed = _rules.reconcileDoses(reminderFromRow(row), await _dosesOf(id));
          if (fixed != null) await _upsert(fixed);
        }
      }
      return SyncApplyResult(sent: rows.length, applied: applied);
    });
  }

  Future<SyncRow?> _syncRow(SyncKind kind, String id) async {
    switch (kind) {
      case SyncKind.reminder:
        final r = await _row(id);
        return r == null ? null : reminderSyncRow(r);
      case SyncKind.person:
        final p = await _personRow(id);
        return p == null ? null : personSyncRow(p);
      case SyncKind.payment:
        final p = await (db.select(db.payments)..where((t) => t.id.equals(id))).getSingleOrNull();
        return p == null ? null : paymentSyncRow(p);
      case SyncKind.dose:
        final d = await _doseRow(id);
        return d == null ? null : doseSyncRow(d);
      case SyncKind.attachment:
        final a = await _attachmentRow(id);
        return a == null ? null : attachmentSyncRow(a);
    }
  }

  Future<void> _writeSyncRow(SyncRow row) async {
    final ms = row.updatedAt;
    final stamps = encodeStamps(row.stamps);
    switch (row.kind) {
      case SyncKind.reminder:
        final r = reminderFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
        await db.into(db.reminders).insertOnConflictUpdate(reminderToCompanion(r,
            spawnedFromValue: Value(row.fields['spawnedFrom'] as String?), fieldStamps: stamps));
      case SyncKind.person:
        final p = personFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
        await db.into(db.people).insertOnConflictUpdate(personToCompanion(p, fieldStamps: stamps));
      case SyncKind.payment:
        final p = paymentFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
        await db.into(db.payments).insertOnConflictUpdate(paymentToCompanion(p, fieldStamps: stamps));
      case SyncKind.dose:
        final d = doseFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
        await db.into(db.doseLog).insertOnConflictUpdate(doseToCompanion(d, fieldStamps: stamps));
      case SyncKind.attachment:
        final a = attachmentFromFields(row.id, row.fields, updatedAtMs: ms, originDevice: row.originDevice);
        await db.into(db.attachments).insertOnConflictUpdate(attachmentToCompanion(a, fieldStamps: stamps));
    }
  }
  static List<OrderingTerm Function($PaymentsTable t)> get _paymentOrder => [
        (t) => OrderingTerm.asc(t.date),
        (t) => OrderingTerm.asc(t.updatedAt),
        (t) => OrderingTerm.asc(t.id),
      ];

  static List<Reminder> _toDomain(List<ReminderRow> rows) =>
      List.unmodifiable(rows.map(reminderFromRow));

  static List<Person> _peopleToDomain(List<PersonRow> rows) =>
      List.unmodifiable(rows.map(personFromRow).toList()..sort(comparePeople));

  static List<Payment> _paymentsToDomain(List<PaymentRow> rows) =>
      List.unmodifiable(rows.map(paymentFromRow));
}
