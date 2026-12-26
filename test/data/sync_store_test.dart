// SyncStore en los dos repositorios, entre ellos, en la migración 3→4 y sobre la base cifrada.
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/data.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart' show kSettingHideAmounts;

import 'money_contract.dart';
import 'repository_contract.dart';
import 'sync_contract.dart';

final List<int> keyA = List<int>.generate(32, (i) => (i * 7 + 3) % 256);
final List<int> keyB = List<int>.generate(32, (i) => 255 - i);

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  RemiStore memory({required String deviceId, required DateTime Function() clock, String Function()? localTimeZone}) =>
      InMemoryReminderRepository(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone);

  RemiStore drift({required String deviceId, required DateTime Function() clock, String Function()? localTimeZone}) =>
      DriftReminderRepository(RemiDatabase.inMemory(), deviceId: deviceId, clock: clock, localTimeZone: localTimeZone);

  syncStoreContract('InMemoryReminderRepository', memory);
  syncStoreContract('DriftReminderRepository', drift);

  group('memoria y base convergen entre sí', () {
    test('la PC en base y el celular en memoria (y al revés) terminan iguales', () async {
      for (final swap in [false, true]) {
        var ta = DateTime(2026, 12, 12, 10);
        var tb = DateTime(2026, 12, 12, 10);
        final a = swap ? memory(deviceId: 'pc', clock: () => ta) : drift(deviceId: 'pc', clock: () => ta);
        final b = swap ? drift(deviceId: 'cel', clock: () => tb) : memory(deviceId: 'cel', clock: () => tb);
        await a.savePerson(const Person(id: 'c', name: 'Carla'));
        await a.save(debt('d', person: 'c', amount: 30000));
        await a.addPayment(payment('d', 10000, id: 'p1'));
        await a.save(draft('Regar', DateTime(2026, 12, 12, 9),
            id: 'r', repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        await converge(a, b);

        ta = DateTime(2026, 12, 12, 11);
        await a.complete('d');
        await a.complete('r');
        tb = DateTime(2026, 12, 12, 11, 1);
        await b.save((await b.byId('r'))!.copyWith(notes: 'agua tibia'));
        await b.deletePerson('c');
        await converge(a, b);
        expect(await dump(a), await dump(b));
        expect((await a.allIncludingDeleted()).length, (await b.allIncludingDeleted()).length);
        await a.close();
        await b.close();
      }
    });

    test('tres dispositivos en cadena terminan iguales sin importar el orden', () async {
      final clocks = [DateTime(2026, 12, 12, 10), DateTime(2026, 12, 12, 10), DateTime(2026, 12, 12, 10)];
      final s = [
        for (var i = 0; i < 3; i++) drift(deviceId: 'd$i', clock: () => clocks[i]),
      ];
      await s[0].save(draft('Base', DateTime(2026, 12, 20), id: 'r1'));
      await converge(s[0], s[1]);
      await converge(s[1], s[2]);
      for (var i = 0; i < 3; i++) {
        clocks[i] = DateTime(2026, 12, 12, 11, i);
        final r = (await s[i].byId('r1'))!;
        await s[i].save(i == 0
            ? r.copyWith(title: 'Cero')
            : i == 1
                ? r.copyWith(notes: 'Uno')
                : r.copyWith(title: 'Dos'));
      }
      await converge(s[0], s[1]);
      await converge(s[1], s[2]);
      await converge(s[2], s[0]);
      await converge(s[0], s[1]);
      expect(await dump(s[0]), await dump(s[1]));
      expect(await dump(s[1]), await dump(s[2]));
      final r = (await s[0].byId('r1'))!;
      expect((r.title, r.notes), ('Dos', 'Uno'));
      for (final x in s) {
        await x.close();
      }
    });
  });

  group('migración del esquema 3 al 4', () {
    late Directory dir;
    late File file;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('remi_mig4_');
      file = File(p.join(dir.path, 'v3.db'));
    });

    tearDown(() {
      try {
        dir.deleteSync(recursive: true);
      } on FileSystemException {
        // En Windows el archivo puede seguir tomado un instante; es temporal.
      }
    });

    final t1 = DateTime(2026, 12, 12, 10);
    const added = {'doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn'};

    Future<void> buildAndDowngrade({required bool dropColumns}) async {
      final db = RemiDatabase(NativeDatabase(file));
      final repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
      await repo.savePerson(const Person(id: 'c', name: 'Carla', phone: '1155550100'));
      await repo.save(debt('d', person: 'c', amount: 30000));
      await repo.addPayment(payment('d', 10000, id: 'p1'));
      await repo.complete('d');
      await repo.writeSetting(kSettingHideAmounts, 'si');
      for (final t in ['reminders', 'people', 'payments']) {
        await db.customStatement(dropColumns
            ? 'ALTER TABLE $t DROP COLUMN field_stamps'
            : "UPDATE $t SET field_stamps = '{}'");
      }
      await db.customStatement('PRAGMA user_version = 3');
      await repo.close();
    }

    test('rellena cada campo con el updated_at de la fila y conserva los datos', () async {
      await buildAndDowngrade(dropColumns: true);

      final db = RemiDatabase(NativeDatabase(file));
      final repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
      final rows = await repo.exportAll();
      expect(rows.where((r) => r.kind == SyncKind.reminder), hasLength(1));
      expect(rows.where((r) => r.kind == SyncKind.person), hasLength(1));
      expect(rows.where((r) => r.kind == SyncKind.payment), hasLength(2));
      for (final r in rows) {
        expect(r.stamps.keys.toSet(), r.fields.keys.toSet());
        expect(
          {for (final e in r.stamps.entries) if (!added.contains(e.key)) e.value},
          {ms(t1)},
          reason: '${r.kind.name}: todos al updated_at',
        );
        // Los campos del esquema 5 nunca se cambiaron.
        expect({for (final e in r.stamps.entries) if (added.contains(e.key)) e.value},
            r.kind == SyncKind.reminder ? {0} : <int>{});
        expect(r.originDevice, 'pc');
      }
      final texts = await db.customSelect('SELECT field_stamps FROM reminders').get();
      expect(texts.single.read<String>('field_stamps'), isNot('{}'));
      final v = await db.customSelect('PRAGMA user_version').getSingle();
      expect(v.data.values.single, 5);

      expect((await repo.personById('c'))!.phone, '1155550100');
      expect(await repo.readSetting(kSettingHideAmounts), 'si');
      // Sobre la base migrada, sellar y sincronizar funcionan.
      final other = DriftReminderRepository(RemiDatabase.inMemory(), deviceId: 'cel', clock: () => t1);
      await converge(repo, other);
      expect((await other.byId('d'))!.status, ReminderStatus.hecho);
      await repo.close();
      await other.close();
    });

    test('repetirla (cortada a mitad) no pisa sellos ya escritos', () async {
      await buildAndDowngrade(dropColumns: false);
      // Una fila ya tenía sus sellos propios; las demás quedaron en '{}'.
      var db = RemiDatabase(NativeDatabase(file));
      await db.customStatement(
          'UPDATE people SET field_stamps = \'{"name":777,"phone":888,"notes":999,"deleted":1}\'');
      await db.customStatement('PRAGMA user_version = 3');
      await db.close();

      db = RemiDatabase(NativeDatabase(file));
      final repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
      final person = await rowOf(repo, SyncKind.person, 'c');
      expect(person.stamps, {'name': 777, 'phone': 888, 'notes': 999, 'deleted': 1});
      final debtRow = await rowOf(repo, SyncKind.reminder, 'd');
      expect({for (final e in debtRow.stamps.entries) if (!added.contains(e.key)) e.value}, {ms(t1)});
      await repo.close();
    });

    test('una base nueva (esquema 4) nace con field_stamps en las tres tablas', () async {
      final db = RemiDatabase.inMemory();
      for (final t in ['reminders', 'people', 'payments']) {
        final cols = await db.customSelect('PRAGMA table_info($t)').get();
        expect([for (final c in cols) c.read<String>('name')], contains('field_stamps'), reason: t);
      }
      for (final t in ['local_settings', 'devices']) {
        final cols = await db.customSelect('PRAGMA table_info($t)').get();
        expect([for (final c in cols) c.read<String>('name')], isNot(contains('field_stamps')), reason: t);
      }
      await db.close();
    });
  });

  group('base cifrada', () {
    late Directory dir;

    setUp(() => dir = Directory.systemTemp.createTempSync('remi_sync_enc_'));

    tearDown(() async {
      for (var i = 0; i < 20; i++) {
        try {
          dir.deleteSync(recursive: true);
          return;
        } on FileSystemException {
          await Future<void>.delayed(const Duration(milliseconds: 50));
        }
      }
    });

    test('sincronizar dos bases cifradas con claves distintas; los sellos sobreviven al reabrir', () async {
      final pathA = p.join(dir.path, 'a.db');
      final pathB = p.join(dir.path, 'b.db');
      var ta = DateTime(2026, 12, 12, 10);
      var tb = DateTime(2026, 12, 12, 10);
      var a = DriftReminderRepository(await openRemiDatabase(key: keyA, path: pathA), deviceId: 'pc', clock: () => ta);
      var b = DriftReminderRepository(await openRemiDatabase(key: keyB, path: pathB), deviceId: 'cel', clock: () => tb);
      await a.save(draft('Secreto-sync', DateTime(2026, 12, 20), id: 'r1'));
      await converge(a, b);
      ta = DateTime(2026, 12, 12, 11);
      tb = DateTime(2026, 12, 12, 11, 1);
      await a.save((await a.byId('r1'))!.copyWith(title: 'Desde-a'));
      await b.save((await b.byId('r1'))!.copyWith(notes: 'Desde-b'));
      await converge(a, b);
      final before = await dump(a);
      await a.close();
      await b.close();

      // Los datos sincronizados quedan cifrados en las dos bases.
      for (final path in [pathA, pathB]) {
        final text = String.fromCharCodes(File(path).readAsBytesSync());
        expect(text.contains('Desde-a'), isFalse);
        expect(text.contains('Desde-b'), isFalse);
        expect(text.contains('field_stamps'), isFalse);
      }
      await expectLater(openRemiDatabase(key: keyB, path: pathA), throwsA(isA<WrongDatabaseKeyException>()));
      await expectLater(openRemiDatabase(key: keyA, path: pathB), throwsA(isA<WrongDatabaseKeyException>()));

      a = DriftReminderRepository(await openRemiDatabase(key: keyA, path: pathA), deviceId: 'pc', clock: () => ta);
      expect(await dump(a), before);
      final r = (await a.byId('r1'))!;
      expect((r.title, r.notes), ('Desde-a', 'Desde-b'));
      await a.close();
    });

    test('una base cifrada que falla a mitad de applyRows no guarda nada', () async {
      final path = p.join(dir.path, 'c.db');
      final t = DateTime(2026, 12, 12, 10);
      final src = InMemoryReminderRepository(deviceId: 'cel', clock: () => t);
      await src.save(draft('Uno', DateTime(2026, 12, 20), id: 'r1'));
      final good = (await src.exportAll()).single;
      final bad = SyncRow(
        kind: SyncKind.reminder,
        id: 'r2',
        fields: {...good.fields, 'allDay': 'no es booleano'},
        stamps: good.stamps,
        originDevice: 'cel',
      );
      final repo = DriftReminderRepository(await openRemiDatabase(key: keyA, path: path), deviceId: 'pc', clock: () => t);
      await expectLater(repo.applyRows([good, bad]), throwsFormatException);
      expect(await repo.exportAll(), isEmpty);
      await repo.close();
    });
  });
}
