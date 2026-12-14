import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/db/database.dart';
import 'package:remi/data/drift_repository.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';

import 'repository_contract.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  repositoryContract(
    'DriftReminderRepository',
    ({required deviceId, required clock}) =>
        DriftReminderRepository(RemiDatabase.inMemory(), deviceId: deviceId, clock: clock),
  );

  group('detalles de la base', () {
    late RemiDatabase db;
    late DriftReminderRepository repo;
    final now = DateTime(2026, 12, 12, 10);

    setUp(() {
      db = RemiDatabase.inMemory();
      repo = DriftReminderRepository(db, deviceId: 'pc-1', clock: () => now);
    });

    tearDown(() => repo.close());

    test('la fila borrada sigue en la tabla con deleted = 1', () async {
      final r = await repo.save(draft('Borrar', DateTime(2026, 12, 13)));
      await repo.delete(r.id);
      final rows = await db.select(db.reminders).get();
      expect(rows, hasLength(1));
      expect(rows.single.deleted, isTrue);
      expect(rows.single.updatedAt, now.millisecondsSinceEpoch);
      expect(rows.single.originDevice, 'pc-1');
    });

    test('fechas en hora local de pared, ancho fijo; montos en centavos', () async {
      await repo.save(Reminder(
        id: 'f',
        type: ReminderType.factura,
        title: 'Luz',
        due: DateTime(2026, 12, 19, 7, 5),
        amountCents: 4000,
        repeat: RepeatRule(freq: RepeatFreq.mensual, until: DateTime(2027, 6, 30)),
        updatedAt: DateTime.utc(2000),
      ));
      final row = await (db.select(db.reminders)..where((t) => t.id.equals('f'))).getSingle();
      expect(row.due, '2026-12-19T07:05:00.000');
      expect(row.repeatUntil, '2027-06-30T00:00:00.000');
      expect(row.type, 'factura');
      expect(row.status, 'activo');
      expect(row.repeatFreq, 'mensual');
      expect(row.amountCents, 4000);
      expect(row.alertOffsets, isNull);
    });

    test('el siguiente creado por "Hecho" guarda de dónde salió', () async {
      final r = await repo.save(draft('Regar', DateTime(2026, 12, 12, 9),
          repeat: const RepeatRule(freq: RepeatFreq.diaria)));
      final next = (await repo.complete(r.id))!;
      final row = await (db.select(db.reminders)..where((t) => t.id.equals(next.id))).getSingle();
      expect(row.spawnedFrom, r.id);
      // Editarlo no borra el vínculo.
      await repo.save(next.copyWith(title: 'Regar plantas'));
      final edited = await (db.select(db.reminders)..where((t) => t.id.equals(next.id))).getSingle();
      expect(edited.spawnedFrom, r.id);
    });

    test('valores desconocidos (de una versión más nueva) no rompen la lectura', () async {
      await repo.save(draft('Raro', DateTime(2026, 12, 13), id: 'raro'));
      await db.customStatement(
          "UPDATE reminders SET type = 'nuevoTipo', status = 'otro', repeat_freq = 'cada_luna' WHERE id = 'raro'");
      final r = (await repo.byId('raro'))!;
      expect(r.type, ReminderType.tarea);
      expect(r.status, ReminderStatus.activo);
      expect(r.repeat.repeats, isFalse);
    });

    test('el ancla se guarda como hora de pared; sin posponer queda NULL', () async {
      final r = await repo.save(draft('Luz', DateTime(2026, 12, 19),
          id: 'luz', type: ReminderType.factura, allDay: true,
          repeat: const RepeatRule(freq: RepeatFreq.mensual)));
      var row = await (db.select(db.reminders)..where((t) => t.id.equals('luz'))).getSingle();
      expect(row.anchorDue, isNull);
      expect(row.anchorAllDay, isFalse);
      await repo.save(postponeOccurrence(r, DateTime(2026, 12, 19, 20)));
      row = await (db.select(db.reminders)..where((t) => t.id.equals('luz'))).getSingle();
      expect(row.due, '2026-12-19T20:00:00.000');
      expect(row.anchorDue, '2026-12-19T00:00:00.000');
      expect(row.anchorAllDay, isTrue);
    });

    test('ensureThisDevice devuelve siempre el mismo id', () async {
      final a = await db.ensureThisDevice(name: 'PC', platform: 'windows');
      final b = await db.ensureThisDevice(name: 'otra', platform: 'android');
      expect(a, isNotEmpty);
      expect(b, a);
      final rows = await db.select(db.devices).get();
      expect(rows, hasLength(1));
      expect(rows.single.isThisDevice, isTrue);
      expect(rows.single.platform, 'windows');
    });

    test('tablas de personas, pagos y dispositivos existen', () async {
      final tables = await db
          .customSelect("SELECT name FROM sqlite_master WHERE type = 'table' ORDER BY name")
          .get();
      expect([for (final t in tables) t.read<String>('name')],
          containsAll(['devices', 'payments', 'people', 'reminders']));
    });
  });

  test('migración del esquema 1 al 2: agrega el ancla y conserva los datos', () async {
    final dir = Directory.systemTemp.createTempSync('remi_mig_');
    final file = File(p.join(dir.path, 'v1.db'));
    try {
      // Arma una base como la del esquema 1: la de ahora sin las columnas nuevas.
      var db = RemiDatabase(NativeDatabase(file));
      var repo = DriftReminderRepository(db, deviceId: 'pc');
      await repo.save(draft('De antes', DateTime(2026, 12, 13, 8), id: 'v',
          repeat: const RepeatRule(freq: RepeatFreq.diaria)));
      await db.customStatement('ALTER TABLE reminders DROP COLUMN anchor_due');
      await db.customStatement('ALTER TABLE reminders DROP COLUMN anchor_all_day');
      await db.customStatement('PRAGMA user_version = 1');
      await repo.close();

      db = RemiDatabase(NativeDatabase(file));
      repo = DriftReminderRepository(db, deviceId: 'pc');
      final old = (await repo.byId('v'))!;
      expect(old.title, 'De antes');
      expect(old.anchorDue, isNull);
      await repo.save(postponeOccurrence(old, DateTime(2026, 12, 13, 9)));
      expect((await repo.byId('v'))!.anchorDue, DateTime(2026, 12, 13, 8));
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.data.values.single, 2);
      await repo.close();
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // En Windows el archivo puede seguir tomado un instante; es temporal.
      }
    }
  });
}
