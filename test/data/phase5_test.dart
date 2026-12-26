// Fase 5 en los dos repositorios: medicinas, fotos, sincronización de tomas y
// fotos, migración 4→5 y base cifrada.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/data.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';

import 'repository_contract.dart';
import 'sync_contract.dart';

final List<int> keyA = List<int>.generate(32, (i) => (i * 7 + 3) % 256);
final List<int> keyB = List<int>.generate(32, (i) => 255 - i);

const daily = RepeatRule(freq: RepeatFreq.diaria);

Reminder pills({
  String id = 'm',
  DateTime? due,
  List<int> times = const [480, 960, 1320],
  RepeatRule repeat = daily,
}) =>
    Reminder(
      id: id,
      type: ReminderType.medicina,
      title: 'Pastillas',
      due: due ?? DateTime(2026, 12, 20, 8),
      repeat: repeat,
      doseTimes: times,
      updatedAt: DateTime.utc(2000),
    );

Reminder document([String id = 'doc']) =>
    draft('Pasaporte', DateTime(2027, 3, 1), id: id, type: ReminderType.documento, allDay: true);

List<int> photo(int seed, [int size = 1000]) => List<int>.generate(size, (i) => (i * 31 + seed) % 256);

void contract(String name, StoreFactory create) {
  group(name, () {
    late DateTime ta, tb;
    late RemiStore a, b;

    setUp(() {
      ta = DateTime(2026, 12, 20, 7);
      tb = DateTime(2026, 12, 20, 7);
      a = create(deviceId: 'pc', clock: () => ta);
      b = create(deviceId: 'cel', clock: () => tb);
    });

    tearDown(() async {
      await a.close();
      await b.close();
    });

    Future<void> sync() async {
      final t = ta.isAfter(tb) ? ta : tb;
      ta = t;
      tb = t;
      await converge(a, b);
    }

    void at(int hour, [int minute = 0, int day = 20]) => ta = DateTime(2026, 12, day, hour, minute);

    Future<Reminder> get(RemiStore s, [String id = 'm']) async => (await s.byId(id))!;
    Future<List<DoseEntry>> log(RemiStore s) => s.watchDoses(reminderId: 'm').first;

    group('guardar una medicina', () {
      test('ordena horarios y pone due en una toma', () async {
        final r = await a.save(pills(due: DateTime(2026, 12, 20, 9), times: [1320, 480, 480, 5000]));
        expect(r.doseTimes, [480, 1320]);
        expect(r.due, DateTime(2026, 12, 20, 22));
        expect((await get(a)).doseTimes, [480, 1320]);
        final late = await a.save(pills(id: 'n', due: DateTime(2026, 12, 20, 23)));
        expect(late.due, DateTime(2026, 12, 21, 8));
      });

      test('los campos nuevos van y vuelven', () async {
        await a.save(draft('Taladro', DateTime(2027, 1, 3), id: 't', type: ReminderType.prestado)
            .copyWith(lentOn: DateTime(2026, 12, 19, 18)));
        await a.save(pills().copyWith(doseUnits: 2, stockWarnDays: 10));
        expect((await get(a, 't')).lentOn, DateTime(2026, 12, 19));
        final m = await get(a);
        expect((m.doseUnits, m.stockWarnDays), (2, 10));
      });
    });

    group('tomas', () {
      test('tres tomas en un día con complete, sin crear filas, y Deshacer', () async {
        await a.save(pills());
        for (final (hour, next) in [
          (8, DateTime(2026, 12, 20, 16)),
          (16, DateTime(2026, 12, 20, 22)),
          (22, DateTime(2026, 12, 21, 8)),
        ]) {
          at(hour, 5);
          expect(await a.complete('m'), isNull);
          expect((await get(a)).due, next);
        }
        expect((await a.allIncludingDeleted()), hasLength(1));
        expect((await log(a)).map((d) => d.at.hour), [8, 16, 22]);
        expect((await log(a)).every((d) => d.kind == DoseKind.tomada && d.units == 1), isTrue);

        await a.undoComplete('m');
        expect((await get(a)).due, DateTime(2026, 12, 20, 22));
        expect(await log(a), hasLength(2));
      });

      test('takeDose devuelve la anotación y con la misma hora no se aplica dos veces', () async {
        await a.save(pills());
        at(8, 1);
        final first = await a.takeDose('m', at: DateTime(2026, 12, 20, 8));
        expect(first!.id, doseId('m', DateTime(2026, 12, 20, 8)));
        expect(await a.takeDose('m', at: DateTime(2026, 12, 20, 8)), isNull);
        expect(await log(a), hasLength(1));
        expect((await get(a)).due, DateTime(2026, 12, 20, 16));
        await a.undoDose(first.id);
        expect(await log(a), isEmpty);
        expect((await get(a)).due, DateTime(2026, 12, 20, 8));
      });

      test('Saltear anota sin gastar stock; cambiar a tomada lo descuenta', () async {
        await a.save(pills());
        await a.addStock('m', 10);
        at(8, 1);
        final skipped = await a.skipDose('m');
        expect(skipped!.kind, DoseKind.salteada);
        expect(stockRemaining('m', await log(a)), 10);
        at(8, 30);
        await a.takeDose('m', at: skipped.at);
        expect(stockRemaining('m', await log(a)), 9);
        expect((await get(a)).due, DateTime(2026, 12, 20, 16));
      });

      test('anotar una "sin anotar" vieja no mueve due', () async {
        await a.save(pills(due: DateTime(2026, 12, 20, 22)));
        at(9);
        await a.takeDose('m', at: DateTime(2026, 12, 20, 8));
        expect((await get(a)).due, DateTime(2026, 12, 20, 22));
      });

      test('atrasada de días anteriores: anota la última y no inventa las demás', () async {
        await a.save(pills(due: DateTime(2026, 12, 17, 8)));
        at(16, 30);
        await a.complete('m');
        expect((await log(a)).single.at, DateTime(2026, 12, 20, 16));
        expect((await get(a)).due, DateTime(2026, 12, 20, 22));
        await a.undoComplete('m');
        expect((await get(a)).due, DateTime(2026, 12, 17, 8));
      });

      test('posponer una toma no mueve las siguientes, y Deshacer la deja pospuesta', () async {
        final r = await a.save(pills());
        await a.save(postponeOccurrence(r, DateTime(2026, 12, 20, 8, 10)));
        at(8, 12);
        // El aviso trae la hora pospuesta: es la toma de las 08:00.
        final d = await a.takeDose('m', at: DateTime(2026, 12, 20, 8, 10));
        expect(d!.at, DateTime(2026, 12, 20, 8));
        expect((await get(a)).due, DateTime(2026, 12, 20, 16));
        expect((await get(a)).isPostponed, isFalse);
        await a.undoDose(d.id);
        final back = await get(a);
        expect((back.due, back.anchorDue), (DateTime(2026, 12, 20, 8, 10), DateTime(2026, 12, 20, 8)));
      });

      test('pospuesta y ya tomada: repetir el aviso no anota otra ni gasta stock', () async {
        final r = await a.save(pills(times: [480, 840, 1200]));
        await a.addStock('m', 10);
        await a.save(postponeOccurrence(r, DateTime(2026, 12, 20, 8, 10)));
        at(8, 11);
        final first = await a.takeDose('m', at: DateTime(2026, 12, 20, 8, 10));
        expect(first!.at, DateTime(2026, 12, 20, 8));
        at(8, 12);
        expect(await a.takeDose('m', at: DateTime(2026, 12, 20, 8, 10)), isNull);
        expect(await a.takeDose('m', at: DateTime(2026, 12, 20, 8)), isNull);
        expect(await log(a), hasLength(2)); // la carga y una toma
        expect(stockRemaining('m', await log(a)), 9);
        expect((await get(a)).due, DateTime(2026, 12, 20, 14));
        // Saltear desde el mismo aviso corrige esa anotación.
        final skipped = await a.skipDose('m', at: DateTime(2026, 12, 20, 8, 10));
        expect((skipped!.id, stockRemaining('m', await log(a))), (first.id, 10));
        expect((await get(a)).due, DateTime(2026, 12, 20, 14));
      });

      test('pospuesta justo a la hora de otra toma: esa toma se anota aparte', () async {
        for (final postponedFirst in [true, false]) {
          final id = postponedFirst ? 'm' : 'n';
          at(7);
          final r = await a.save(pills(id: id, times: [480, 960, 1320]));
          await a.save(postponeOccurrence(r, DateTime(2026, 12, 20, 16)));
          at(16, 1);
          // La pospuesta llega con la hora de la serie; la otra, con la suya.
          final order = postponedFirst ? [8, 16] : [16, 8];
          for (final hour in order) {
            expect(await a.takeDose(id, at: DateTime(2026, 12, 20, hour)), isNotNull);
          }
          expect(await a.takeDose(id, at: DateTime(2026, 12, 20, 16)), isNull);
          final taken = await a.watchDoses(reminderId: id).first;
          expect(taken.map((d) => d.at.hour), [8, 16]);
          expect((await get(a, id)).due, DateTime(2026, 12, 20, 22));
        }
      });

      test('sin horarios: la pospuesta se anota una sola vez por ambos caminos', () async {
        for (final (id, again) in [('m', 8), ('n', 9)]) {
          at(7);
          final r = await a.save(pills(id: id, times: const []));
          await a.save(postponeOccurrence(r, DateTime(2026, 12, 20, 9)));
          at(9, 1);
          expect((await a.takeDose(id, at: DateTime(2026, 12, 20, again)))!.at, DateTime(2026, 12, 20, 8));
          for (final hour in [8, 9]) {
            expect(await a.takeDose(id, at: DateTime(2026, 12, 20, hour)), isNull);
          }
          expect(await a.watchDoses(reminderId: id).first, hasLength(1));
          expect((await get(a, id)).due, DateTime(2026, 12, 21, 8));
        }
      });

      test('semanal pospuesta al día siguiente a la misma hora: no se duplica', () async {
        // 20/12/2026 es domingo.
        final r = await a.save(pills(times: const [], repeat: const RepeatRule(freq: RepeatFreq.semanal)));
        await a.save(postponeOccurrence(r, DateTime(2026, 12, 21, 8)));
        at(8, 1, 21);
        expect((await a.takeDose('m', at: DateTime(2026, 12, 21, 8)))!.at, DateTime(2026, 12, 20, 8));
        expect(await a.takeDose('m', at: DateTime(2026, 12, 21, 8)), isNull);
        expect(await log(a), hasLength(1));
        expect((await get(a)).due, DateTime(2026, 12, 27, 8));
      });

      test('respeta until y sin repetición: queda hecha, y Deshacer la reactiva', () async {
        await a.save(pills(times: [480], repeat: RepeatRule(freq: RepeatFreq.diaria, until: DateTime(2026, 12, 20))));
        await a.save(pills(id: 'sola', times: const [], repeat: RepeatRule.none));
        at(8, 5);
        await a.complete('m');
        await a.complete('sola');
        expect((await get(a)).status, ReminderStatus.hecho);
        expect((await get(a, 'sola')).status, ReminderStatus.hecho);
        expect(await a.takeDose('m'), isNull);
        await a.undoComplete('m');
        expect((await get(a)).status, ReminderStatus.activo);
      });

      test('una tarea no tiene tomas; stock solo en medicinas', () async {
        await a.save(draft('X', DateTime(2026, 12, 20), id: 'x'));
        expect(await a.takeDose('x'), isNull);
        await expectLater(a.addStock('x', 1), throwsArgumentError);
        await a.save(pills());
        expect(() async => a.addStock('m', 0), throwsArgumentError);
        expect(() async => a.setStock('m', -1), throwsArgumentError);
      });

      test('setStock deja el valor pedido y undoDose lo revierte', () async {
        await a.save(pills());
        at(8, 1);
        await a.complete('m');
        at(9);
        await a.setStock('m', 30);
        expect(stockRemaining('m', await log(a)), 30);
        at(16, 1);
        await a.complete('m');
        expect(stockRemaining('m', await log(a)), 29);
        at(17);
        final adjust = await a.setStock('m', 5);
        expect(stockRemaining('m', await log(a)), 5);
        await a.undoDose(adjust.id);
        expect(stockRemaining('m', await log(a)), 29);
      });
    });

    group('fotos', () {
      test('agregar, ver, borrar y topes', () async {
        await a.save(document());
        final ids = <String>[];
        for (var i = 0; i < 3; i++) {
          at(9, i);
          ids.add((await a.addAttachment(reminderId: 'doc', bytes: photo(i))).id);
        }
        await expectLater(a.addAttachment(reminderId: 'doc', bytes: photo(9)), throwsArgumentError);
        var list = await a.watchAttachments(reminderId: 'doc').first;
        expect(list.map((x) => x.id), ids);
        expect(list.first.bytes, photo(0));
        await a.deleteAttachment(ids.first);
        list = await a.watchAttachments(reminderId: 'doc').first;
        expect(list, hasLength(2));
        await a.addAttachment(reminderId: 'doc', bytes: photo(3, kMaxPhotoBytes));
        for (final bad in [<int>[], photo(1, kMaxPhotoBytes + 1)]) {
          await a.deleteAttachment((await a.watchAttachments().first).last.id);
          await expectLater(a.addAttachment(reminderId: 'doc', bytes: bad), throwsArgumentError);
        }
        await expectLater(a.addAttachment(reminderId: 'doc', bytes: photo(1), mime: 'text/plain'),
            throwsArgumentError);
        await expectLater(a.addAttachment(reminderId: 'no', bytes: photo(1)), throwsArgumentError);
      });

      test('borrar el recordatorio vacía tomas y fotos; "Deshacer" las devuelve', () async {
        final doc = await a.save(document());
        await a.save(pills());
        await a.addAttachment(reminderId: 'doc', bytes: photo(1));
        at(8, 1);
        await a.complete('m');
        final med = await get(a);
        at(9);
        await a.delete('doc');
        await a.delete('m');
        expect(await a.watchAttachments().first, isEmpty);
        expect(await a.watchDoses().first, isEmpty);
        final rows = await a.exportAll();
        final tomb = rows.singleWhere((r) => r.kind == SyncKind.attachment);
        expect((tomb.fields['deleted'], tomb.fields['data'], tomb.fields['mime']), (true, '', ''));
        expect(rows.singleWhere((r) => r.kind == SyncKind.dose).fields['units'], 0);
        final medTomb = rows.singleWhere((r) => r.id == 'm');
        expect(medTomb.fields['doseTimes'], '');

        at(9, 1);
        await a.save(doc);
        await a.save(med);
        expect((await a.watchAttachments().first).single.bytes, photo(1));
        expect((await a.watchDoses().first).single.units, 1);
      });
    });

    group('sincronización', () {
      test('la misma toma anotada en los dos queda una sola y due coincide', () async {
        await a.save(pills());
        await sync();
        at(8, 1);
        tb = DateTime(2026, 12, 20, 8, 2);
        await a.complete('m');
        await b.complete('m');
        await sync();
        expect(await log(a), hasLength(1));
        expect(await log(b), hasLength(1));
        expect((await get(a)).due, DateTime(2026, 12, 20, 16));
        expect(await dump(a), await dump(b));
      });

      test('uno anota dos tomas y el otro, más tarde, solo la primera: due no retrocede', () async {
        await a.save(pills());
        await sync();
        at(8, 1);
        await a.takeDose('m');
        at(16, 1);
        await a.takeDose('m');
        tb = DateTime(2026, 12, 20, 16, 30);
        await b.takeDose('m', at: DateTime(2026, 12, 20, 8));
        await sync();
        for (final s in [a, b]) {
          expect((await get(s)).due, DateTime(2026, 12, 20, 22));
          expect(await log(s), hasLength(2));
        }
      });

      test('una foto viaja por id, una sola vez, y su borrado también', () async {
        await a.save(document());
        final ph = await a.addAttachment(reminderId: 'doc', bytes: photo(7));
        expect(await a.photoIds(), [ph.id]);
        final light = await a.rowsWithoutPhotos();
        expect(light.where(isLivePhotoRow), isEmpty);
        expect(light.where((r) => r.kind == SyncKind.attachment), isEmpty);
        await b.applyRows(light);
        expect(await b.photoIds(), isEmpty);

        final missing = (await a.photoIds()).toSet().difference((await b.photoIds()).toSet());
        final sent = await a.photoRows([...missing, 'no-existe']);
        expect(sent.map((r) => r.id), [ph.id]);
        // Ida y vuelta por el formato de red.
        final wire = [for (final r in sent) SyncRow.fromJson(jsonDecode(jsonEncode(r.toJson())))];
        expect((await b.applyRows(wire)).applied, 1);
        expect((await b.applyRows(wire)).applied, 0);
        expect((await b.watchAttachments().first).single.bytes, photo(7));
        expect(await dump(a), await dump(b));

        tb = DateTime(2026, 12, 20, 10);
        await b.deleteAttachment(ph.id);
        expect(await b.photoRows([ph.id]), isEmpty);
        final tombs = await b.rowsWithoutPhotos();
        expect(tombs.where((r) => r.kind == SyncKind.attachment), hasLength(1));
        ta = tb;
        await a.applyRows(tombs);
        expect(await a.photoIds(), isEmpty);
      });

      test('borrar un documento borra en el otro lado las fotos que solo estaban allí', () async {
        await a.save(document());
        await sync();
        tb = DateTime(2026, 12, 20, 9);
        await b.addAttachment(reminderId: 'doc', bytes: photo(2));
        ta = DateTime(2026, 12, 20, 9, 30);
        await a.delete('doc');
        await sync();
        expect(await a.photoIds(), isEmpty);
        expect(await b.photoIds(), isEmpty);
      });

      test('tomas y fotos sin su recordatorio se guardan igual', () async {
        await a.save(pills());
        await a.save(document());
        await a.addStock('m', 3);
        await a.addAttachment(reminderId: 'doc', bytes: photo(1));
        final orphans = (await a.exportAll()).where((r) => r.kind != SyncKind.reminder).toList();
        expect((await b.applyRows(orphans)).applied, 2);
        expect(await b.watchDoses().first, hasLength(1));
        expect(await b.photoIds(), hasLength(1));
      });

      test('filas de foto inválidas o demasiado grandes no dejan nada', () async {
        await a.save(document());
        await a.addAttachment(reminderId: 'doc', bytes: photo(1));
        final good = (await a.exportAll()).singleWhere((r) => r.kind == SyncKind.attachment);
        SyncRow bad(String data) => SyncRow(
            kind: good.kind,
            id: 'otra',
            fields: {...good.fields, 'data': data},
            stamps: good.stamps,
            originDevice: 'x');
        for (final data in ['no es base64!', '', base64Encode(Uint8List(kMaxPhotoBytes + 1))]) {
          await expectLater(b.applyRows([good, bad(data)]), throwsFormatException);
        }
        expect(await b.exportAll(), isEmpty);
        expect(() => SyncRow.fromJson(bad('a' * (kMaxPhotoBase64Length + 1)).toJson()), throwsFormatException);
        final full = base64Encode(Uint8List(kMaxPhotoBytes));
        expect(full.length, lessThanOrEqualTo(kMaxPhotoBase64Length));
        expect(SyncRow.fromJson(bad(full).toJson()).fields['data'], full);
        // Los demás textos siguen con su tope de 256 KB.
        final text = good.toJson()..['f'] = {'mime': 'a' * (kMaxSyncTextLength + 1)};
        text['s'] = {'mime': 1};
        expect(() => SyncRow.fromJson(text), throwsFormatException);
      });

      test('filas de una versión anterior (sin campos nuevos) no pisan los horarios', () async {
        await a.save(pills());
        final row = (await a.exportAll()).single;
        const added = {'doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn'};
        final old = SyncRow(
          kind: row.kind,
          id: row.id,
          fields: {...row.fields, 'title': 'Editado'}..removeWhere((k, _) => added.contains(k)),
          stamps: {for (final e in row.stamps.entries) e.key: e.value + 1000},
          originDevice: 'viejo',
        );
        await a.applyRows([old]);
        final r = await get(a);
        expect(r.title, 'Editado');
        expect(r.doseTimes, [480, 960, 1320]);
      });
    });
  });
}

void main() {
  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  contract(
    'InMemoryReminderRepository',
    ({required deviceId, required clock, localTimeZone}) =>
        InMemoryReminderRepository(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone),
  );
  contract(
    'DriftReminderRepository',
    ({required deviceId, required clock, localTimeZone}) => DriftReminderRepository(RemiDatabase.inMemory(),
        deviceId: deviceId, clock: clock, localTimeZone: localTimeZone),
  );

  group('base en archivo', () {
    late Directory dir;
    final t1 = DateTime(2026, 12, 20, 7);

    setUp(() => dir = Directory.systemTemp.createTempSync('remi_f5_'));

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

    /// Deja la base como la escribía el esquema 4.
    Future<void> downgrade(RemiDatabase db) async {
      for (final c in ['dose_times', 'dose_units', 'stock_warn_days', 'lent_on']) {
        await db.customStatement('ALTER TABLE reminders DROP COLUMN $c');
      }
      await db.customStatement('DROP TABLE dose_log');
      await db.customStatement('DROP TABLE attachments');
      await db.customStatement(
          "UPDATE reminders SET field_stamps = json_remove(field_stamps, '\$.doseTimes', "
          "'\$.doseUnits', '\$.stockWarnDays', '\$.lentOn')");
      await db.customStatement('PRAGMA user_version = 4');
    }

    for (final encrypted in [false, true]) {
      test('migración 4→5 ${encrypted ? "en base cifrada" : "sin cifrar"}, idempotente', () async {
        final path = p.join(dir.path, 'v4.db');
        Future<RemiDatabase> open() async => encrypted
            ? await openRemiDatabase(key: keyA, path: path)
            : RemiDatabase(NativeDatabase(File(path)));

        var db = await open();
        var repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
        await repo.save(draft('Luz', DateTime(2026, 12, 24), id: 'r', type: ReminderType.factura));
        await downgrade(db);
        await repo.close();

        db = await open();
        repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
        var row = (await repo.exportAll()).single;
        for (final f in ['doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn']) {
          expect(row.stamps[f], 0, reason: f);
        }
        expect(row.stamps['title'], ms(t1));
        final r = (await repo.byId('r'))!;
        expect((r.title, r.doseUnits, r.stockWarnDays, r.lentOn), ('Luz', 1, 5, null));
        expect(r.doseTimes, isEmpty);
        final version = await db.customSelect('PRAGMA user_version').getSingle();
        expect(version.data.values.single, 5);

        // Las tablas nuevas sirven.
        await repo.save(pills());
        await repo.addStock('m', 2);
        await repo.addAttachment(reminderId: 'r', bytes: photo(1));
        // Cortada a mitad: repetirla no falla ni pisa sellos ya escritos.
        await db.customStatement('PRAGMA user_version = 4');
        await repo.close();
        db = await open();
        repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
        final med = await rowOf(repo, SyncKind.reminder, 'm');
        expect(med.stamps['doseTimes'], ms(t1));
        expect(await repo.photoIds(), hasLength(1));
        for (final index in ['dose_log_reminder', 'attachments_reminder']) {
          final found = await db.customSelect("SELECT 1 FROM sqlite_master WHERE name = '$index'").get();
          expect(found, hasLength(1), reason: index);
        }
        await repo.close();
      });
    }

    test('las fotos y las tomas quedan cifradas; otra clave no abre', () async {
      final path = p.join(dir.path, 'c.db');
      final db = await openRemiDatabase(key: keyA, path: path);
      final repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => t1);
      await repo.save(document());
      final marker = utf8.encode('FOTO-SECRETA-DE-PRUEBA' * 20);
      await repo.addAttachment(reminderId: 'doc', bytes: marker);
      await repo.close();

      final text = String.fromCharCodes(File(path).readAsBytesSync());
      expect(text.contains('FOTO-SECRETA'), isFalse);
      expect(text.contains('attachments'), isFalse);
      await expectLater(openRemiDatabase(key: keyB, path: path), throwsA(isA<WrongDatabaseKeyException>()));

      final again = DriftReminderRepository(await openRemiDatabase(key: keyA, path: path), deviceId: 'pc');
      expect((await again.watchAttachments().first).single.bytes, marker);
      await again.close();
    });
  });

  group('datos de ejemplo', () {
    final t0 = DateTime(2026, 12, 12, 10);

    test('pastillas con dos tomas, historial y stock; prestado con fecha', () async {
      final items = sampleReminders(t0);
      final pild = items.firstWhere((r) => r.id == 'ejemplo-pild');
      expect(pild.doseTimes, [480, 1200]);
      final doses = sampleDoses(t0);
      expect(stockRemaining('ejemplo-pild', doses), 17);
      expect(daysOfStockLeft(pild, doses), 8);
      expect(items.firstWhere((r) => r.id == 'ejemplo-talad').lentOn, DateTime(2026, 11, 30));
      final repo = InMemoryReminderRepository(initial: items, doses: doses, clock: () => t0);
      expect(await repo.watchDoses().first, hasLength(5));
      await repo.close();
    });
  });
}
