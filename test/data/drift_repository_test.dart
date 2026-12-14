import 'dart:io';

import 'package:drift/drift.dart' show OrderingTerm, driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/db/database.dart';
import 'package:remi/data/drift_repository.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/postpone.dart';

import 'money_contract.dart';
import 'repository_contract.dart';

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  DriftReminderRepository create({
    required String deviceId,
    required DateTime Function() clock,
    String Function()? localTimeZone,
  }) =>
      DriftReminderRepository(RemiDatabase.inMemory(),
          deviceId: deviceId, clock: clock, localTimeZone: localTimeZone);

  repositoryContract('DriftReminderRepository', create);
  moneyContract('DriftReminderRepository', create);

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
          containsAll(['devices', 'local_settings', 'payments', 'people', 'reminders']));
    });

    test('las preferencias van en una tabla local, sin sellos de sincronización', () async {
      final cols = await db.customSelect('PRAGMA table_info(local_settings)').get();
      expect([for (final c in cols) c.read<String>('name')], ['key', 'value']);
      await repo.writeSetting('montos_ocultos', 'si');
      final rows = await db.select(db.localSettings).get();
      expect(rows.single.key, 'montos_ocultos');
      expect(rows.single.value, 'si');
    });

    test('personas y pagos: sellos, fecha de pared y el pago de "Hecho" marcado', () async {
      await repo.savePerson(const Person(id: 'c', name: 'Carla'));
      final person = await (db.select(db.people)..where((t) => t.id.equals('c'))).getSingle();
      expect(person.updatedAt, now.millisecondsSinceEpoch);
      expect(person.originDevice, 'pc-1');

      await repo.save(Reminder(
        id: 'd',
        type: ReminderType.meDeben,
        title: 'Carla te debe',
        due: DateTime(2026, 12, 10),
        amountCents: 30000,
        personId: 'c',
        updatedAt: DateTime.utc(2000),
      ));
      await repo.addPayment(Payment(id: 'p', reminderId: 'd', amountCents: 10000, date: DateTime(2026, 11, 25, 18, 5)));
      await repo.complete('d');
      final rows = await (db.select(db.payments)..orderBy([(t) => OrderingTerm.asc(t.date)])).get();
      expect(rows, hasLength(2));
      expect(rows.first.date, '2026-11-25T18:05:00.000');
      expect(rows.first.fromComplete, isFalse);
      expect(rows.last.amountCents, 20000);
      expect(rows.last.note, 'Pagado');
      expect(rows.last.fromComplete, isTrue);
      expect(rows.last.updatedAt, now.millisecondsSinceEpoch);
      expect(rows.last.originDevice, 'pc-1');
    });
  });

  test('migración del esquema 2 al 3: agrega lo del dinero y conserva los datos', () async {
    final dir = Directory.systemTemp.createTempSync('remi_mig3_');
    final file = File(p.join(dir.path, 'v2.db'));
    final now = DateTime(2026, 12, 12, 10);
    try {
      // Arma una base como la del esquema 2: la de ahora sin lo del esquema 3.
      var db = RemiDatabase(NativeDatabase(file));
      var repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => now);
      await repo.savePerson(const Person(id: 'c', name: 'Carla', phone: '1155550100'));
      await repo.save(Reminder(
        id: 'd',
        type: ReminderType.meDeben,
        title: 'Carla te debe',
        due: DateTime(2026, 12, 10),
        amountCents: 30000,
        personId: 'c',
        updatedAt: DateTime.utc(2000),
      ));
      await repo.addPayment(Payment(id: 'p', reminderId: 'd', amountCents: 10000, date: DateTime(2026, 11, 25)));
      await db.customStatement('DROP TABLE local_settings');
      await db.customStatement('ALTER TABLE payments DROP COLUMN from_complete');
      await db.customStatement('PRAGMA user_version = 2');
      await repo.close();

      db = RemiDatabase(NativeDatabase(file));
      repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => now);
      expect((await repo.personById('c'))!.phone, '1155550100');
      final d = (await repo.byId('d'))!;
      expect(d.personId, 'c');
      final pays = await repo.watchPayments(reminderId: 'd').first;
      expect(pays.single.amountCents, 10000);
      expect(balanceCents(d, pays), 20000);
      final version = await db.customSelect('PRAGMA user_version').getSingle();
      expect(version.data.values.single, 3);

      // Lo nuevo funciona sobre la base migrada.
      expect(await repo.readSetting(kSettingHideAmounts), isNull);
      await repo.writeSetting(kSettingHideAmounts, 'si');
      await repo.complete('d');
      expect(balanceCents(d, await repo.watchPayments(reminderId: 'd').first), 0);
      await repo.undoComplete('d');
      expect(balanceCents(d, await repo.watchPayments(reminderId: 'd').first), 20000);
      await repo.close();

      // La preferencia queda guardada en el dispositivo.
      db = RemiDatabase(NativeDatabase(file));
      repo = DriftReminderRepository(db, deviceId: 'pc');
      expect(await repo.readSetting(kSettingHideAmounts), 'si');
      await repo.close();
    } finally {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // En Windows el archivo puede seguir tomado un instante; es temporal.
      }
    }
  });

  group('migración interrumpida (Remi se cerró a mitad, con la versión vieja)', () {
    /// Arma una base del esquema actual con un recordatorio, le aplica [undo]
    /// para dejarla como quedó a mitad de la migración, le pone [version] y
    /// comprueba que al abrir de nuevo termina bien.
    Future<void> reopenAfter(int version, List<String> undo) async {
      final dir = Directory.systemTemp.createTempSync('remi_mig_int_');
      final file = File(p.join(dir.path, 'medio.db'));
      try {
        var db = RemiDatabase(NativeDatabase(file));
        var repo = DriftReminderRepository(db, deviceId: 'pc');
        await repo.save(draft('De antes', DateTime(2026, 12, 13, 8), id: 'v'));
        for (final sql in undo) {
          await db.customStatement(sql);
        }
        await db.customStatement('PRAGMA user_version = $version');
        await repo.close();

        db = RemiDatabase(NativeDatabase(file));
        repo = DriftReminderRepository(db, deviceId: 'pc');
        expect((await repo.byId('v'))!.title, 'De antes');
        final v = await db.customSelect('PRAGMA user_version').getSingle();
        expect(v.data.values.single, 3);
        await repo.writeSetting(kSettingHideAmounts, 'si');
        expect(await repo.readSetting(kSettingHideAmounts), 'si');
        await repo.save(debt('d', amount: 1000));
        await repo.complete('d'); // escribe un pago con from_complete
        expect((await repo.watchPayments(reminderId: 'd').first).single.fromComplete, isTrue);
        await repo.save(postponeOccurrence(
            draft('Diaria', DateTime(2026, 12, 13, 8), id: 'x', repeat: const RepeatRule(freq: RepeatFreq.diaria)),
            DateTime(2026, 12, 13, 9)));
        expect((await repo.byId('x'))!.anchorDue, DateTime(2026, 12, 13, 8));
        await repo.close();
      } finally {
        try {
          dir.deleteSync(recursive: true);
        } on FileSystemException {
          // En Windows el archivo puede seguir tomado un instante; es temporal.
        }
      }
    }

    test('2 → 3: ya tenía from_complete pero no local_settings', () async {
      await reopenAfter(2, ['DROP TABLE local_settings']);
    });

    test('2 → 3: ya tenía local_settings pero no from_complete', () async {
      await reopenAfter(2, ['ALTER TABLE payments DROP COLUMN from_complete']);
    });

    test('2 → 3: ya tenía todo (se cortó antes de guardar la versión)', () async {
      await reopenAfter(2, const []);
    });

    test('1 → 3: ya tenía anchor_due pero no anchor_all_day', () async {
      await reopenAfter(1, [
        'ALTER TABLE reminders DROP COLUMN anchor_all_day',
        'DROP TABLE local_settings',
        'ALTER TABLE payments DROP COLUMN from_complete',
      ]);
    });
  });

  test('migración del esquema 1 al 3: agrega el ancla y lo del dinero, y conserva los datos', () async {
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
      await db.customStatement('DROP TABLE local_settings');
      await db.customStatement('ALTER TABLE payments DROP COLUMN from_complete');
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
      expect(version.data.values.single, 3);
      expect(await repo.readSetting(kSettingHideAmounts), isNull);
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
