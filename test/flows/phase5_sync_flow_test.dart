// Fase 5 entre dos dispositivos por sockets reales en 127.0.0.1 (dueño:
// qa-tester): la misma toma en los dos, fotos que viajan una sola vez,
// prestado devuelto, respaldo con fotos y el aviso "Quedan N fotos".
@Timeout(Duration(minutes: 4))
library;

import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/data/repository_rules.dart';
import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/key_crypto.dart' show KdfParams;
import 'package:remi/sync/backup.dart';

import '../data/sync_contract.dart' show dump;
import 'sync_harness.dart';
import 'sync_ui_flow_test.dart' show Rig, pumpHome;

const _pw = 'una contraseña larga';

/// Cuenta las fotos que la sincronización manda y recibe en un equipo.
class SpyStore implements SyncStore {
  SpyStore(this.inner);

  final SyncStore inner;
  int sentPhotos = 0;
  int receivedPhotos = 0;

  @override
  Future<List<SyncRow>> photoRows(Iterable<String> ids) async {
    final rows = await inner.photoRows(ids);
    sentPhotos += rows.length;
    return rows;
  }

  @override
  Future<SyncApplyResult> applyRows(List<SyncRow> rows) {
    receivedPhotos += rows.where(isLivePhotoRow).length;
    return inner.applyRows(rows);
  }

  @override
  Future<Map<String, int>> versionVector() => inner.versionVector();
  @override
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector) => inner.rowsNewerThan(vector);
  @override
  Future<List<SyncRow>> exportAll() => inner.exportAll();
  @override
  Future<List<SyncRow>> rowsWithoutPhotos() => inner.rowsWithoutPhotos();
  @override
  Future<List<String>> photoIds() => inner.photoIds();
}

/// Bytes de "foto" reconocibles (al repositorio le basta con el tipo MIME).
Uint8List photoBytes(int seed, [int length = 2000]) =>
    Uint8List.fromList(List<int>.generate(length, (i) => (i * 7 + seed) & 0xff));

final _day = DateTime(2026, 12, 21);

Reminder medicine() => Reminder(
      id: 'med',
      type: ReminderType.medicina,
      title: 'Vitamina',
      due: DateTime(2026, 12, 21, 8),
      updatedAt: DateTime.utc(2026),
      repeat: const RepeatRule(freq: RepeatFreq.diaria),
      doseTimes: const [8 * 60, 14 * 60, 20 * 60],
      doseUnits: 2,
    );

Reminder document([String id = 'doc']) => Reminder(
      id: id,
      type: ReminderType.documento,
      title: 'Documento $id',
      due: DateTime(2027, 3, 1),
      allDay: true,
      alertOffsetsMinutes: const [45 * 1440],
      updatedAt: DateTime.utc(2026),
    );

Future<List<Attachment>> photosOf(RemiStore s, [String id = 'doc']) => s.watchAttachments(reminderId: id).first;
Future<List<DoseEntry>> dosesOf(RemiStore s) => s.watchDoses(reminderId: 'med').first;

void main() {
  for (final kind in StoreKind.values) {
    group(kind.label, () {
      late TestClock clock;
      late Node pc, phone;
      late SpyStore pcSpy, phoneSpy;

      void minute() => clock.advance(const Duration(minutes: 1));

      setUp(() async {
        clock = TestClock(DateTime(2026, 12, 21, 10));
        pc = await Node.create(kind, 'pc', 'windows', 'PC de casa', clock, wrap: (s) => pcSpy = SpyStore(s));
        phone = await Node.create(kind, 'cel', 'android', 'Celular', clock, wrap: (s) => phoneSpy = SpyStore(s));
        await pairNodes(pc, phone, clock);
        await listenOn(pc, phone);
      });

      tearDown(() async {
        await pc.dispose();
        await phone.dispose();
      });

      test('la misma toma anotada en los dos equipos queda una, con el stock descontado una vez', () async {
        await pc.store.save(medicine());
        await pc.store.addStock('med', 30);
        await phone.service.syncNow();
        expect(stockRemaining('med', await dosesOf(phone.store)), 30);

        minute();
        await pc.store.takeDose('med', at: DateTime(2026, 12, 21, 8));
        minute();
        await phone.store.takeDose('med', at: DateTime(2026, 12, 21, 8));
        await phone.service.syncNow();

        for (final n in [pc, phone]) {
          final takes = (await dosesOf(n.store)).where((d) => d.kind == DoseKind.tomada).toList();
          expect(takes.map((d) => d.id), [doseId('med', DateTime(2026, 12, 21, 8))], reason: n.name);
          expect(stockRemaining('med', await dosesOf(n.store)), 28, reason: n.name);
          expect((await n.store.byId('med'))!.due, DateTime(2026, 12, 21, 14), reason: n.name);
          expect(await n.store.watchAll().first, hasLength(1));
        }
        expect(await dump(pc.store), await dump(phone.store));
      });

      test('una foto llega al otro equipo una sola vez; borrar el documento la borra en los dos', () async {
        await pc.store.save(document());
        final added = await pc.store.addAttachment(reminderId: 'doc', bytes: photoBytes(1));
        await phone.service.syncNow();
        expect((await photosOf(phone.store)).single.bytes, photoBytes(1));
        expect((pcSpy.sentPhotos, phoneSpy.receivedPhotos), (1, 1));

        // Otras dos sincronizaciones, con un cambio en el medio: no vuelve a viajar.
        await phone.service.syncNow();
        minute();
        await phone.store.save((await phone.store.byId('doc'))!.copyWith(title: 'Renombrado'));
        await phone.service.syncNow();
        expect((pcSpy.sentPhotos, phoneSpy.receivedPhotos), (1, 1));
        expect((phoneSpy.sentPhotos, pcSpy.receivedPhotos), (0, 0));
        expect((await pc.store.byId('doc'))!.alertOffsetsMinutes, [45 * 1440]);
        expect((await photosOf(pc.store)).single.id, added.id);

        minute();
        await phone.store.delete('doc');
        await phone.service.syncNow();
        for (final n in [pc, phone]) {
          expect(await n.store.photoIds(), isEmpty, reason: n.name);
          final rows = (await n.store.exportAll()).where((r) => r.kind == SyncKind.attachment);
          expect(rows.map((r) => r.fields['data']), everyElement(anyOf(isNull, '')), reason: 'la lápida va vacía');
        }
      });

      test('prestado devuelto en un equipo llega devuelto, con persona y fecha', () async {
        final who = await pc.store.savePerson(const Person(id: 'p1', name: 'Calandria'));
        await pc.store.save(Reminder(
          id: 'lent',
          type: ReminderType.prestado,
          title: 'Taladro',
          due: DateTime(2027, 1, 4, 9),
          personId: who.id,
          lentOn: _day,
          updatedAt: DateTime.utc(2026),
        ));
        await phone.service.syncNow();
        minute();
        await phone.store.complete('lent');
        await phone.service.syncNow();
        final r = (await pc.store.byId('lent'))!;
        expect((r.status, r.personId, r.lentOn), (ReminderStatus.hecho, 'p1', _day));
      });

      test('respaldo con fotos y tomas, ida y vuelta: restaurar dos veces no duplica', () async {
        await pc.store.save(document());
        await pc.store.save(medicine());
        await pc.store.addStock('med', 12);
        await pc.store.takeDose('med', at: DateTime(2026, 12, 21, 8));
        final a = await pc.store.addAttachment(reminderId: 'doc', bytes: photoBytes(1, kMaxPhotoBytes));
        final b = await pc.store.addAttachment(reminderId: 'doc', bytes: photoBytes(2));
        final gone = await pc.store.addAttachment(reminderId: 'doc', bytes: photoBytes(3));
        await pc.store.deleteAttachment(gone.id);

        final file = await createBackup(pc.store, _pw, kdf: KdfParams.testOnly);
        await restoreBackup(phone.store, file, _pw, kdf: KdfParams.testOnly);
        final again = await restoreBackup(phone.store, file, _pw, kdf: KdfParams.testOnly);
        expect(again.applied, 0);

        final restored = {for (final p in await photosOf(phone.store)) p.id: p.bytes};
        expect(restored.keys, unorderedEquals([a.id, b.id]));
        expect(restored[a.id], photoBytes(1, kMaxPhotoBytes));
        expect(restored[b.id], photoBytes(2));
        expect(stockRemaining('med', await dosesOf(phone.store)), 10);
        expect((await phone.store.byId('med'))!.doseTimes, [8 * 60, 14 * 60, 20 * 60]);
        expect((await phone.store.byId('doc'))!.alertOffsetsMinutes, [45 * 1440]);
      });
    });
  }

  testWidgets('más fotos que el tope de una vez: "Quedan 3 fotos" y la segunda las completa', (tester) async {
    final rig = await Rig.make(tester);
    try {
      await tester.runAsync(() async {
        // 31 documentos con 3 fotos: 93, con tope de 90 por sincronización.
        for (var i = 0; i < 31; i++) {
          await rig.pc.store.save(document('d$i'));
          for (var j = 0; j < kMaxPhotosPerReminder; j++) {
            await rig.pc.store.addAttachment(reminderId: 'd$i', bytes: photoBytes(i * 3 + j));
          }
        }
        await pairNodes(rig.pc, rig.phone, rig.clock);
        await listenOn(rig.pc, rig.phone);
      });
      await rig.makeUis(tester);
      await pumpHome(tester, rig, rig.phone, rig.phoneUi);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();

      Future<void> sync() async {
        final button = find.text('Sincronizar ahora');
        await tester.ensureVisible(button);
        await tester.pump();
        await tester.tap(button);
        await tester.pump();
      }

      await sync();
      await pumpNet(tester, () => find.text('Quedan 3 fotos: vuelve a sincronizar').evaluate().isNotEmpty, tries: 1000);
      expect(await tester.runAsync(() => rig.phone.store.photoIds()), hasLength(90));

      await sync();
      await pumpNet(tester, () => find.textContaining('vuelve a sincronizar').evaluate().isEmpty, tries: 1000);
      await pumpNet(tester, () => !rig.phone.service.status.syncing);
      expect(await tester.runAsync(() => rig.phone.store.photoIds()), hasLength(93));
    } finally {
      await rig.dispose(tester);
    }
  });
}
