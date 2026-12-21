// Flujos de la fase 3 (sincronización y respaldo), de punta a punta y sin
// pantalla: dos dispositivos completos que hablan por sockets reales en
// 127.0.0.1. Cada flujo corre con el repositorio en memoria y con Drift.
//
// Qué NO se prueba aquí (ver la lista de pruebas a mano en el informe): mDNS
// real, cámara, selector de archivos, cortafuegos de Windows y Wi-Fi real.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/app/sync_wiring.dart' show BackupUiController;
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/security/key_crypto.dart' show KdfParams;
import 'package:remi/sync/backup.dart';
import 'package:remi/sync/network.dart' show PeerAddress;
import 'package:remi/sync/sync_service.dart';
import 'package:remi/ui/sync/sync_controller.dart' show SyncUiException, BackupUiException;

import '../data/money_contract.dart' show debt, payment;
import '../data/repository_contract.dart' show draft;
import '../data/sync_contract.dart' show dump;
import 'sync_harness.dart';

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));
Matcher hasBackupCode(BackupErrorCode c) => throwsA(isA<BackupException>().having((e) => e.code, 'code', c));

const _pw = 'una contraseña larga';

void main() {
  for (final kind in StoreKind.values) {
    group('Fase 3 · ${kind.label}', () => _flows(kind));
  }
  group('Fase 3 · privacidad del QR', _qrPrivacy);
  group('Fase 3 · adaptadores de la app', _adapters);
}

void _flows(StoreKind kind) {
  late TestClock clock;
  late Node pc, phone;
  final due = DateTime(2026, 12, 25, 9);

  setUp(() async {
    clock = TestClock(DateTime(2026, 12, 21, 10));
    pc = await Node.create(kind, 'pc', 'windows', 'PC de casa', clock);
    phone = await Node.create(kind, 'cel', 'android', 'Celular', clock);
  });

  tearDown(() async {
    await pc.dispose();
    await phone.dispose();
  });

  Future<Reminder> reminder(Node n, String id) async => (await n.store.byId(id))!;
  Future<List<Payment>> livePayments(Node n, String id) => n.store.watchPayments(reminderId: id).first;
  Future<int> balance(Node n, String id) async => balanceCents(await reminder(n, id), await livePayments(n, id));
  void minute([int m = 1]) => clock.advance(Duration(minutes: m));

  group('emparejar', () {
    test('QR de un solo uso: los dos ven el mismo código de 4 dígitos y se guardan mutuamente', () async {
      final (a, b) = await pairNodes(pc, phone, clock);
      expect(a, b);
      expect(a, matches(RegExp(r'^\d{4}$')));
      final onPc = (await pc.devices.pairedDevices()).single;
      final onPhone = (await phone.devices.pairedDevices()).single;
      expect(onPc.id, phone.id);
      expect(onPc.publicKey, phone.keys.publicKey);
      expect(onPhone.id, pc.id);
      expect(onPhone.publicKey, pc.keys.publicKey);
      expect(pc.service.status.pairing, isFalse, reason: 'el QR ya se usó');
    });

    test('un segundo teléfono con el mismo QR no se empareja', () async {
      final offer = await pc.service.startPairing(confirm: (_) async => true);
      final scanned = PairingOffer.fromQrString(offer.toQrString(), now: clock.now, allowLoopback: true);
      await phone.service.pairWith(scanned, confirm: (_) async => true);
      final other = await Node.create(kind, 'otro', 'android', 'Otro', clock);
      addTearDown(other.dispose);
      await expectLater(other.service.pairWith(scanned, confirm: (_) async => true), throwsA(isA<SyncException>()));
      expect(await pc.devices.pairedDevices(), hasLength(1));
      expect(await other.devices.pairedDevices(), isEmpty);
    });

    test('"No coincide" en cualquiera de los dos lados: no se guarda nada', () async {
      await expectLater(pairNodes(pc, phone, clock, clientOk: false), hasCode(SyncErrorCode.rejected));
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(await pc.devices.pairedDevices(), isEmpty);
      expect(await phone.devices.pairedDevices(), isEmpty);

      // La PC dice que no: el celular tampoco guarda.
      await expectLater(pairNodes(pc, phone, clock, hostOk: false), hasCode(SyncErrorCode.rejected));
      expect(await pc.devices.pairedDevices(), isEmpty);
      expect(await phone.devices.pairedDevices(), isEmpty);
    });

    test('QR vencido (más de 2 minutos): el celular lo rechaza', () async {
      final offer = await pc.service.startPairing(confirm: (_) async => true);
      clock.advance(const Duration(minutes: 3));
      await expectLater(
        phone.service.pairWith(offer, confirm: (_) async => true),
        hasCode(SyncErrorCode.offerExpired),
      );
      expect(await phone.devices.pairedDevices(), isEmpty);
    });
  });

  group('sincronizar', () {
    test('un cambio en cada lado se une; sincronizar otra vez no manda nada', () async {
      await pairNodes(pc, phone, clock);
      await pc.store.save(draft('Solo en la PC', due, id: 'r-pc'));
      minute();
      await phone.store.save(draft('Solo en el celular', due, id: 'r-cel'));
      await listenOn(pc, phone);

      final report = await phone.service.syncNow();
      expect(report.sent, 1);
      expect(report.received, 1);
      expect(report.devices, 1);
      expect(await dump(pc.store), await dump(phone.store));
      for (final n in [pc, phone]) {
        expect([for (final r in await n.store.watchAll().first) r.title]..sort(),
            ['Solo en el celular', 'Solo en la PC']);
      }

      final again = await phone.service.syncNow();
      expect((again.sent, again.received), (0, 0));
    });

    test('editar el mismo recordatorio en los dos lados: gana el más reciente campo por campo', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      final r = await pc.store.save(draft('Original', due, id: 'r1'));
      await phone.service.syncNow();

      minute();
      await pc.store.save(r.copyWith(title: 'Título de la PC'));
      minute();
      await phone.store.save((await reminder(phone, 'r1')).copyWith(notes: 'Nota del celular'));
      minute();
      await phone.store.save((await reminder(phone, 'r1')).copyWith(title: 'Título del celular'));
      minute();
      await pc.store.save((await reminder(pc, 'r1')).copyWith(title: 'Título final de la PC'));
      await phone.service.syncNow();

      for (final n in [pc, phone]) {
        final x = await reminder(n, 'r1');
        expect(x.title, 'Título final de la PC', reason: 'el cambio más reciente del título');
        expect(x.notes, 'Nota del celular', reason: 'campos distintos se juntan');
      }
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('posponer en un lado y editar otro campo en el otro: se juntan', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(draft('Reunión', due, id: 'r1'));
      await phone.service.syncNow();

      minute();
      final later = due.add(const Duration(days: 1));
      await phone.store.save((await reminder(phone, 'r1')).copyWith(due: later));
      minute();
      await pc.store.save((await reminder(pc, 'r1')).copyWith(listName: 'Trabajo'));
      await phone.service.syncNow();

      for (final n in [pc, phone]) {
        final x = await reminder(n, 'r1');
        expect(x.due, later);
        expect(x.listName, 'Trabajo');
      }
    });

    test('"Hecho" de una repetición crea el siguiente una sola vez aunque se haga en los dos lados', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(draft('Regar', DateTime(2026, 12, 21, 9), id: 'r1', repeat: const RepeatRule(freq: RepeatFreq.diaria)));
      await phone.service.syncNow();

      minute();
      final next = await phone.store.complete('r1');
      expect(next, isNotNull);
      await phone.service.syncNow();
      expect((await pc.store.allIncludingDeleted()), hasLength(2));
      expect((await reminder(pc, 'r1')).status, ReminderStatus.hecho);

      minute();
      expect(await pc.store.complete('r1'), isNull, reason: 'ya estaba hecho');
      await phone.service.syncNow();
      expect((await pc.store.allIncludingDeleted()), hasLength(2));
      expect((await phone.store.allIncludingDeleted()), hasLength(2));
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('borrar en un lado y editar en el otro: el borrado se mantiene en los dos', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(draft('Se borra en el celular', due, id: 'r1'));
      await pc.store.save(draft('Se borra en la PC', due, id: 'r2'));
      await pc.store.save(draft('Intacto', due, id: 'r3'));
      await phone.service.syncNow();

      minute();
      await phone.store.delete('r1');
      minute();
      await pc.store.save((await reminder(pc, 'r1')).copyWith(notes: 'editado después de borrado en el otro'));
      minute();
      await pc.store.delete('r2');
      minute();
      await phone.store.save((await reminder(phone, 'r2')).copyWith(notes: 'editado en el celular'));
      await phone.service.syncNow();

      for (final n in [pc, phone]) {
        expect(await n.store.byId('r1'), isNull);
        expect(await n.store.byId('r2'), isNull);
        expect((await n.store.byId('r3'))!.title, 'Intacto');
        expect([for (final r in await n.store.watchAll().first) r.id], ['r3']);
      }
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('la preferencia local (ojito) no viaja', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.writeSetting('hide_amounts', 'true');
      await pc.store.save(draft('X', due, id: 'r1'));
      await phone.service.syncNow();
      expect(await phone.store.readSetting('hide_amounts'), isNull);
    });
  });

  group('dinero', () {
    test('deuda con pagos en los dos lados: el saldo es el mismo y manda sobre el estado', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.savePerson(const Person(id: 'carla', name: 'Carla', phone: '11 5555 0100'));
      await pc.store.save(debt('d1', amount: 30000, person: 'carla'));
      await phone.service.syncNow();
      expect((await phone.store.personById('carla'))!.name, 'Carla');
      expect((await reminder(phone, 'd1')).personId, 'carla');

      // Sin conexión, cada lado cobra una parte.
      minute();
      await pc.store.addPayment(payment('d1', 10000, id: 'p-pc'));
      minute();
      await phone.store.addPayment(payment('d1', 5000, id: 'p-cel'));
      expect(await balance(pc, 'd1'), 20000);
      expect(await balance(phone, 'd1'), 25000);

      await phone.service.syncNow();
      for (final n in [pc, phone]) {
        expect(await balance(n, 'd1'), 15000, reason: 'los dos pagos suman');
        expect((await livePayments(n, 'd1')).map((p) => p.id).toSet(), {'p-pc', 'p-cel'});
        expect((await reminder(n, 'd1')).status, ReminderStatus.activo);
      }

      // El celular cobra el resto: la deuda se salda en los dos.
      minute();
      final res = await phone.store.addPayment(payment('d1', 15000, id: 'p-fin'));
      expect(res.payment.id, 'p-fin');
      await phone.service.syncNow();
      for (final n in [pc, phone]) {
        expect(await balance(n, 'd1'), 0);
        expect((await reminder(n, 'd1')).status, ReminderStatus.hecho);
      }

      // La PC se equivoca y borra ese pago: la deuda se vuelve a abrir en los dos.
      minute();
      await pc.store.deletePayment('p-fin');
      await phone.service.syncNow();
      for (final n in [pc, phone]) {
        expect(await balance(n, 'd1'), 15000);
        expect((await reminder(n, 'd1')).status, ReminderStatus.activo);
      }
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('los dos cobran la deuda entera sin hablarse: queda saldada (sin saldo negativo) y sin duplicar pagos', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(debt('d1', amount: 30000));
      await phone.service.syncNow();

      minute();
      await pc.store.addPayment(payment('d1', 30000, id: 'p-pc'));
      minute();
      await phone.store.addPayment(payment('d1', 30000, id: 'p-cel'));
      await phone.service.syncNow();

      for (final n in [pc, phone]) {
        expect(await balance(n, 'd1'), 0);
        expect((await reminder(n, 'd1')).status, ReminderStatus.hecho);
        expect(await livePayments(n, 'd1'), hasLength(2), reason: 'cada pago real se conserva una vez');
      }
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('"Hecho" en una deuda con pagos parciales viaja como un pago más y "Deshacer" lo quita', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(debt('d1', amount: 30000));
      await pc.store.addPayment(payment('d1', 10000, id: 'p1'));
      await phone.service.syncNow();

      minute();
      await pc.store.complete('d1');
      await phone.service.syncNow();
      expect(await balance(phone, 'd1'), 0);
      expect((await reminder(phone, 'd1')).status, ReminderStatus.hecho);
      expect((await livePayments(phone, 'd1')).where((p) => p.fromComplete), hasLength(1));

      minute();
      await phone.store.undoComplete('d1');
      await phone.service.syncNow();
      for (final n in [pc, phone]) {
        expect((await reminder(n, 'd1')).status, ReminderStatus.activo);
        expect(await balance(n, 'd1'), 20000);
        expect((await livePayments(n, 'd1')).map((p) => p.id), ['p1']);
      }
    });

    test('borrar una persona en un lado deja la deuda "sin persona" en los dos', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.savePerson(const Person(id: 'carla', name: 'Carla'));
      await pc.store.save(debt('d1', person: 'carla'));
      await phone.service.syncNow();

      minute();
      await phone.store.deletePerson('carla');
      await phone.service.syncNow();
      for (final n in [pc, phone]) {
        expect(await n.store.personById('carla'), isNull);
        expect((await reminder(n, 'd1')).personId, isNull);
      }
    });
  });

  group('sin conexión y desemparejar', () {
    test('si el otro no escucha: error en español sin datos, y lo hecho aquí se conserva y se une después', () async {
      await pairNodes(pc, phone, clock);
      await Future<void>.delayed(const Duration(milliseconds: 200)); // el servidor del QR ya se cerró
      await phone.store.save(draft('Secreto de la tarde', due, id: 'r1'));

      Object? error;
      try {
        await phone.service.syncNow();
      } catch (e) {
        error = e;
      }
      expect(error, isA<SyncException>().having((e) => e.code, 'code', SyncErrorCode.peerNotFound));
      final msg = (error as SyncException).message;
      expect(msg, contains('No encontré'));
      expect(msg, isNot(contains('Secreto')));
      expect(phone.service.status.lastError?.code, SyncErrorCode.peerNotFound);
      expect((await phone.store.byId('r1'))!.title, 'Secreto de la tarde');
      expect(await pc.store.allIncludingDeleted(), isEmpty);

      // Después, en casa: la PC escucha y todo se une.
      await listenOn(pc, phone);
      minute();
      await pc.store.save(draft('Mientras tanto en la PC', due, id: 'r2'));
      final report = await phone.service.syncNow();
      expect(report.sent, 1);
      expect(report.received, 1);
      expect(phone.service.status.lastError, isNull, reason: 'el error se borra al primer éxito');
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('un dispositivo desemparejado ya no sincroniza, no cambia nada y se puede emparejar de nuevo', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await phone.store.save(draft('Antes', due, id: 'r1'));
      await phone.service.syncNow();
      expect(await pc.store.byId('r1'), isNotNull);

      await pc.service.unpair(phone.id);
      expect(await pc.devices.pairedDevices(), isEmpty);

      minute();
      await phone.store.save(draft('Intento después de desemparejar', due, id: 'r2'));
      final before = await dump(pc.store);
      await expectLater(phone.service.syncNow(), throwsA(isA<SyncException>()));
      expect(await dump(pc.store), before, reason: 'la PC no recibió nada');
      expect(await pc.store.byId('r2'), isNull);

      // También cuando el celular desempareja: ya no tiene a quién llamar.
      await phone.service.unpair(pc.id);
      await expectLater(phone.service.syncNow(), hasCode(SyncErrorCode.notPaired));

      // Emparejar otra vez trae lo que faltaba.
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await phone.service.syncNow();
      expect((await pc.store.byId('r2'))!.title, 'Intento después de desemparejar');
      expect(await dump(pc.store), await dump(phone.store));
    });

    test('desemparejar solo en la PC: el celular, que aún la tiene, es rechazado en el apretón de manos', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.service.unpair(phone.id);
      await phone.store.save(draft('X', due, id: 'r1'));
      await expectLater(phone.service.syncNow(), throwsA(isA<SyncException>()));
      expect(await pc.store.allIncludingDeleted(), isEmpty);
      expect((await phone.devices.pairedDevices()), hasLength(1), reason: 'el celular sigue creyendo que está emparejado');
    });
  });

  group('respaldo', () {
    Future<List<int>> backupOf(Node n, [String pw = _pw]) =>
        createBackup(n.store, pw, kdf: KdfParams.testOnly, now: clock.now);

    test('creado en un lado y restaurado en el otro: fusiona, no pisa lo más nuevo ni resucita lo borrado', () async {
      // Estado compartido y respaldo en el celular.
      await phone.store.save(draft('Compartido', due, id: 'r1'));
      await phone.store.save(draft('Se borrará después', due, id: 'r2'));
      await phone.store.savePerson(const Person(id: 'carla', name: 'Carla'));
      await phone.store.save(debt('d1', amount: 30000, person: 'carla'));
      await phone.store.addPayment(payment('d1', 10000, id: 'p1'));
      final bak = await backupOf(phone);
      expect(utf8.decode(bak.sublist(0, 8)), 'REMIBAK1');
      expect(latin1.decode(bak), isNot(contains('Carla')), reason: 'va cifrado');

      // La PC tiene sus propios datos, y después del respaldo editó y borró.
      await pc.store.applyRows(await phone.store.exportAll());
      clock.advance(const Duration(hours: 1));
      await pc.store.save((await reminder(pc, 'r1')).copyWith(title: 'Compartido (editado en la PC)'));
      await pc.store.delete('r2');
      await pc.store.save(draft('Solo de la PC', due, id: 'r3'));
      final pcBefore = await dump(pc.store);

      final report = await restoreBackup(pc.store, bak, _pw, kdf: KdfParams.testOnly);
      expect(report.rows, 5, reason: 'dos recordatorios, una persona, una deuda y un pago');
      expect(report.applied, 0, reason: 'todo lo del respaldo ya estaba o es más viejo');
      expect(await dump(pc.store), pcBefore);
      expect((await reminder(pc, 'r1')).title, 'Compartido (editado en la PC)');
      expect(await pc.store.byId('r2'), isNull, reason: 'lo borrado no resucita');

      // Una PC vacía recibe todo, y restaurar dos veces no cambia nada.
      final fresh = await Node.create(kind, 'nueva', 'windows', 'PC nueva', clock);
      addTearDown(fresh.dispose);
      final first = await restoreBackup(fresh.store, bak, _pw, kdf: KdfParams.testOnly);
      expect(first.applied, 5);
      expect((await reminder(fresh, 'r1')).title, 'Compartido');
      expect((await fresh.store.personById('carla'))!.name, 'Carla');
      expect(await balance(fresh, 'd1'), 20000);
      final snapshot = await dump(fresh.store);
      expect((await restoreBackup(fresh.store, bak, _pw, kdf: KdfParams.testOnly)).applied, 0);
      expect(await dump(fresh.store), snapshot);
    });

    test('contraseña mala, corta o archivo alterado: error claro y no se toca nada', () async {
      await phone.store.save(draft('Dentista', due, id: 'r1'));
      final bak = await backupOf(phone);
      await pc.store.save(draft('Mío', due, id: 'r9'));
      final before = await dump(pc.store);

      await expectLater(restoreBackup(pc.store, bak, 'otra contraseña larga', kdf: KdfParams.testOnly),
          hasBackupCode(BackupErrorCode.wrongPasswordOrCorrupt));
      await expectLater(restoreBackup(pc.store, bak, 'corta', kdf: KdfParams.testOnly), hasBackupCode(BackupErrorCode.passwordTooShort));
      await expectLater(createBackup(pc.store, 'corta', kdf: KdfParams.testOnly),
          hasBackupCode(BackupErrorCode.passwordTooShort));

      final flipped = Uint8List.fromList(bak)..[bak.length - 20] ^= 0x01;
      await expectLater(restoreBackup(pc.store, flipped, _pw, kdf: KdfParams.testOnly), hasBackupCode(BackupErrorCode.wrongPasswordOrCorrupt));
      final flippedHeader = Uint8List.fromList(bak)..[20] ^= 0x01; // dentro de la sal: va como dato autenticado
      await expectLater(restoreBackup(pc.store, flippedHeader, _pw, kdf: KdfParams.testOnly), throwsA(isA<BackupException>()));
      final wrongMagic = Uint8List.fromList(bak)..[0] ^= 0x01;
      await expectLater(restoreBackup(pc.store, wrongMagic, _pw, kdf: KdfParams.testOnly), hasBackupCode(BackupErrorCode.notABackup));
      final newerVersion = Uint8List.fromList(bak)..[8] = 9;
      await expectLater(restoreBackup(pc.store, newerVersion, _pw, kdf: KdfParams.testOnly), hasBackupCode(BackupErrorCode.unsupportedVersion));
      await expectLater(restoreBackup(pc.store, bak.sublist(0, 30), _pw, kdf: KdfParams.testOnly), hasBackupCode(BackupErrorCode.notABackup));
      await expectLater(restoreBackup(pc.store, utf8.encode('esto no es un respaldo, solo texto largo' * 3), _pw, kdf: KdfParams.testOnly),
          hasBackupCode(BackupErrorCode.notABackup));

      expect(await dump(pc.store), before, reason: 'ningún intento fallido cambió algo');
      expect(await pc.store.byId('r1'), isNull);
      // Y con la contraseña buena sí entra.
      expect((await restoreBackup(pc.store, bak, _pw, kdf: KdfParams.testOnly)).applied, 1);
      expect((await reminder(pc, 'r1')).title, 'Dentista');
    });

    test('el respaldo no lleva las preferencias locales', () async {
      await phone.store.writeSetting('hide_amounts', 'true');
      await phone.store.save(draft('X', due, id: 'r1'));
      final bak = await backupOf(phone);
      await restoreBackup(pc.store, bak, _pw, kdf: KdfParams.testOnly);
      expect(await pc.store.readSetting('hide_amounts'), isNull);
    });

    test('un respaldo puede convivir con la sincronización: restaurar y luego sincronizar converge', () async {
      await pairNodes(pc, phone, clock);
      await listenOn(pc, phone);
      await pc.store.save(draft('De la PC', due, id: 'r1'));
      final bak = await backupOf(pc);
      await restoreBackup(phone.store, bak, _pw, kdf: KdfParams.testOnly);
      minute();
      await phone.store.save((await reminder(phone, 'r1')).copyWith(notes: 'agregado en el celular'));
      final report = await phone.service.syncNow();
      expect(report.sent, 1, reason: 'solo lo nuevo viaja');
      expect(await dump(pc.store), await dump(phone.store));
    });
  });
}

/// Los adaptadores reales que une la app (`SyncUiController`, `BackupUiController`),
/// sin pantalla.
void _adapters() {
  late TestClock clock;
  late Node pc, phone;

  setUp(() async {
    clock = TestClock(DateTime(2026, 12, 21, 10));
    pc = await Node.create(StoreKind.memory, 'pc', 'windows', 'PC de casa', clock);
    phone = await Node.create(StoreKind.memory, 'cel', 'android', 'Celular', clock);
  });

  tearDown(() async {
    await pc.dispose();
    await phone.dispose();
  });

  test('SyncUiController: emparejar por QR, sincronizar, avisar a la app y desemparejar', () async {
    var pcSynced = 0, phoneSynced = 0;
    final pcUi = LoopbackSyncUi(pc.service, pc.devices, isHost: true, clock: clock, onSynced: () => pcSynced++);
    final phoneUi = LoopbackSyncUi(phone.service, phone.devices, isHost: false, clock: clock, onSynced: () => phoneSynced++);
    addTearDown(() {
      pcUi.dispose();
      phoneUi.dispose();
    });

    await pcUi.setListening(true);
    expect(pcUi.state.listening, isTrue);
    phone.discovery.peers = [PeerAddress(InternetAddress.loopbackIPv4, pc.service.port!)];

    String? pcCode, phoneCode;
    final invite = await pcUi.startPairing(confirm: (c) async {
      pcCode = c;
      return true;
    });
    expect(invite.expiresAt.difference(clock.now), const Duration(minutes: 2));
    final device = await phoneUi.pairWith(invite.qr, confirm: (c) async {
      phoneCode = c;
      return true;
    });
    final onPcSide = await invite.result.timeout(const Duration(seconds: 2));
    expect(pcCode, phoneCode);
    expect(device.platform, 'Windows');
    expect(onPcSide.platform, 'Android');
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(pcUi.state.devices.single.id, phone.id);
    expect(phoneUi.state.devices.single.id, pc.id);

    await phone.store.save(draft('Desde el celular', DateTime(2026, 12, 25, 9), id: 'r1'));
    await phoneUi.syncNow();
    expect(phoneUi.state.lastError, isNull);
    expect((phoneUi.state.lastResult!.sent, phoneUi.state.lastResult!.received), (1, 0));
    expect(phoneUi.state.devices.single.lastSync, isNotNull);
    expect(phoneSynced, 1);
    // La PC, que solo escuchó, también se entera (de ahí se reprograman los avisos).
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(pcSynced, 1);
    expect((pcUi.state.lastResult!.sent, pcUi.state.lastResult!.received), (0, 1));
    expect((await pc.store.byId('r1'))!.title, 'Desde el celular');

    await pcUi.unpair(phone.id);
    expect(pcUi.state.devices, isEmpty);
    await phone.store.save(draft('Otro', DateTime(2026, 12, 25, 9), id: 'r2'));
    await phoneUi.syncNow();
    expect(phoneUi.state.lastError, isNotNull, reason: 'queda en español para mostrar');
    expect(phoneUi.state.lastError, isNot(contains('Otro')));
    expect(await pc.store.byId('r2'), isNull);
    expect(phoneSynced, 1, reason: 'una sincronización fallida no reprograma nada');
  });

  test('SyncUiController: errores de emparejar llegan como SyncUiException en español', () async {
    final phoneUi = LoopbackSyncUi(phone.service, phone.devices, isHost: false, clock: clock);
    addTearDown(phoneUi.dispose);
    await expectLater(
      phoneUi.pairWith('no es un QR', confirm: (_) async => true),
      throwsA(isA<SyncUiException>().having((e) => e.message, 'message', 'Ese código QR no es válido.')),
    );
    final pcUi = LoopbackSyncUi(pc.service, pc.devices, isHost: true, clock: clock);
    addTearDown(pcUi.dispose);
    final invite = await pcUi.startPairing(confirm: (_) async => true);
    clock.advance(const Duration(minutes: 3));
    await expectLater(
      phoneUi.pairWith(invite.qr, confirm: (_) async => true),
      throwsA(isA<SyncUiException>().having((e) => e.message, 'message', contains('venció'))),
    );
    await pcUi.cancelPairing();
    expect(pc.service.status.pairing, isFalse);
  });

  test('BackupUiController (Argon2id real: 64 MiB): crear, contraseña mala sin cambios, restaurar y avisar', () async {
    await phone.store.save(draft('Cita', DateTime(2026, 12, 25, 9), id: 'r1'));
    var restored = 0;
    final source = BackupUiController(phone.store);
    final target = BackupUiController(pc.store, onRestored: () => restored++);

    final watch = Stopwatch()..start();
    final bytes = await source.create(_pw);
    await expectLater(
      target.restore(bytes, 'otra contraseña larga'),
      throwsA(isA<BackupUiException>().having((e) => e.message, 'message', contains('No se cambió nada'))),
    );
    expect(restored, 0, reason: 'si falla no se reprograman avisos');
    expect(await pc.store.allIncludingDeleted(), isEmpty);
    await expectLater(source.create('corta'), throwsA(isA<BackupUiException>()));

    final summary = await target.restore(bytes, _pw);
    watch.stop();
    expect((summary.rows, summary.applied), (1, 1));
    expect(restored, 1);
    expect((await pc.store.byId('r1'))!.title, 'Cita');
    // Anotado en el informe: cuánto tardan las tres derivaciones reales.
    // ignore: avoid_print
    print('Argon2id real (3 derivaciones): ${watch.elapsedMilliseconds} ms');
  }, timeout: const Timeout(Duration(minutes: 2)));
}

void _qrPrivacy() {
  late TestClock clock;
  late Node pc;

  setUp(() async {
    clock = TestClock(DateTime(2026, 12, 21, 10));
    pc = await Node.create(StoreKind.memory, 'pc', 'windows', 'PC de casa', clock);
  });

  tearDown(() => pc.dispose());

  test('un QR con una dirección pública o solo de loopback se rechaza (el celular real no la usa)', () async {
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    final json = jsonDecode(offer.toQrString()) as Map<String, Object?>;

    // Tal como lo lee el celular real (sin allowLoopback): 127.0.0.1 no es una red privada.
    expect(() => PairingOffer.fromQrString(offer.toQrString(), now: clock.now),
        throwsA(isA<SyncException>().having((e) => e.code, 'code', SyncErrorCode.offerInvalid)));

    for (final bad in ['8.8.8.8', '1.1.1.1', '203.0.113.7', '2001:4860:4860::8888']) {
      final forged = jsonEncode({...json, 'a': [bad]});
      expect(() => PairingOffer.fromQrString(forged, now: clock.now, allowLoopback: true),
          throwsA(isA<SyncException>().having((e) => e.code, 'code', SyncErrorCode.offerInvalid)),
          reason: bad);
    }
    // Una privada sí se acepta, y la pública mezclada se descarta.
    final mixed = jsonEncode({...json, 'a': ['8.8.8.8', '192.168.1.20']});
    expect(PairingOffer.fromQrString(mixed, now: clock.now).addresses, ['192.168.1.20']);
  });

  test('el QR no contiene el PIN, ni títulos ni claves privadas: solo lo mínimo para emparejar', () async {
    await pc.store.save(draft('Secreto', DateTime(2026, 12, 25, 9), id: 'r1'));
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    final json = jsonDecode(offer.toQrString()) as Map<String, Object?>;
    expect(json.keys.toSet(), {'v', 'id', 'n', 'pub', 'sec', 'a', 'p', 'exp'});
    expect(offer.toQrString(), isNot(contains('Secreto')));
    expect(offer.expiresAt.difference(clock.now), const Duration(minutes: 2));
  });

  test('si nadie escucha ni muestra el QR, no queda ningún puerto abierto', () async {
    expect(pc.service.port, isNull);
    await pc.service.startListening();
    expect(pc.service.port, isNotNull);
    await pc.service.stopListening();
    expect(pc.service.port, isNull);
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    expect(offer.port, greaterThan(0));
    pc.service.cancelPairing();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(pc.service.port, isNull, reason: 'cancelar el QR cierra el servidor');
  });
}
