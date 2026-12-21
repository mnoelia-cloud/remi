// Sincronización de punta a punta: dos SyncService, dos repositorios en
// memoria y sockets reales en 127.0.0.1.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/security/secure_store.dart';
import 'package:remi/sync/network.dart';
import 'package:remi/sync/sync_service.dart';

import '../data/repository_contract.dart' show draft;
import '../data/sync_contract.dart' show dump;
import 'helpers.dart';

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));

final wk = List<int>.generate(32, (i) => i + 1);

class Side {
  Side(this.name, this.repo, this.devices, this.service, this.keys);
  final String name;
  final DeviceKeys keys;
  final InMemoryReminderRepository repo;
  final InMemoryDevicesStore devices;
  final SyncService service;
}

void main() {
  late DateTime now;
  late Side pc, phone;
  late FakeDiscovery phoneDiscovery;
  final due = DateTime(2026, 12, 25, 9);

  Future<Side> makeSide(String id, String platform, FakeDiscovery discovery, {int seed = 0}) async {
    final repo = InMemoryReminderRepository(deviceId: id, clock: () => now);
    final devices = InMemoryDevicesStore(DeviceIdentity(id: id, name: 'Equipo $id', platform: platform));
    final keys = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
    final service = SyncService(
      store: repo,
      keys: keys,
      devices: devices,
      discovery: discovery,
      addressStore: MemoryAddressStore(),
      allowLoopback: true,
      clock: () => now,
      preferredPort: 0,
      addressProvider: () async => [InternetAddress.loopbackIPv4],
    );
    return Side(id, repo, devices, service, keys);
  }

  setUp(() async {
    now = DateTime(2026, 12, 21, 10);
    pc = await makeSide('pc', 'windows', FakeDiscovery());
    phoneDiscovery = FakeDiscovery();
    phone = await makeSide('cel', 'android', phoneDiscovery);
  });

  tearDown(() async {
    await pc.service.dispose();
    await phone.service.dispose();
    await pc.repo.close();
    await phone.repo.close();
  });

  /// La PC escucha y el anuncio (falso) del celular apunta a su puerto actual.
  Future<void> listen() async {
    await pc.service.startListening();
    phoneDiscovery.peers = [PeerAddress(InternetAddress.loopbackIPv4, pc.service.port!)];
  }

  /// Empareja el celular con la PC y devuelve los dos códigos que se mostraron.
  Future<(String, String)> pair({bool pcOk = true, bool phoneOk = true}) async {
    String? pcCode, phoneCode;
    final offer = await pc.service.startPairing(confirm: (code) async {
      pcCode = code;
      return pcOk;
    });
    final scanned = PairingOffer.fromQrString(offer.toQrString(), now: now, allowLoopback: true);
    final pcSaw = pc.service.pairingEvents.firstWhere((e) => e.kind == PairingEventKind.paired);
    final result = phone.service.pairWith(scanned, confirm: (code) async {
      phoneCode = code;
      return phoneOk;
    });
    await result;
    await pcSaw.timeout(const Duration(seconds: 2));
    return (pcCode!, phoneCode!);
  }

  test('emparejar: los dos ven el mismo código de 4 dígitos y se guardan mutuamente', () async {
    final (a, b) = await pair();
    expect(a, b);
    expect(a, matches(RegExp(r'^\d{4}$')));
    final onPc = (await pc.devices.pairedDevices()).single;
    final onPhone = (await phone.devices.pairedDevices()).single;
    expect(onPc.id, 'cel');
    expect(onPc.publicKey, phone.keys.publicKey);
    expect(onPhone.publicKey, pc.keys.publicKey);
    expect(onPhone.id, 'pc');
    expect(onPhone.platform, 'windows');
    expect(pc.service.status.pairing, isFalse, reason: 'el QR es de un solo uso');
  });

  test('si una de las dos personas dice que el código no coincide, no se guarda nada', () async {
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    await expectLater(
      phone.service.pairWith(PairingOffer.fromQrString(offer.toQrString(), now: now, allowLoopback: true),
          confirm: (_) async => false),
      hasCode(SyncErrorCode.rejected),
    );
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(await pc.devices.pairedDevices(), isEmpty);
    expect(await phone.devices.pairedDevices(), isEmpty);
  });

  test('el QR se usa una sola vez', () async {
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    final scanned = PairingOffer.fromQrString(offer.toQrString(), now: now, allowLoopback: true);
    await phone.service.pairWith(scanned, confirm: (_) async => true);
    final other = await makeSide('otro', 'android', FakeDiscovery());
    await expectLater(other.service.pairWith(scanned, confirm: (_) async => true), throwsA(isA<SyncException>()));
    expect(await pc.devices.pairedDevices(), hasLength(1));
    await other.service.dispose();
    await other.repo.close();
  });

  test('secreto equivocado: no se empareja', () async {
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    final forged = PairingOffer(
      deviceId: offer.deviceId,
      deviceName: offer.deviceName,
      publicKey: offer.publicKey,
      secret: List.filled(16, 3),
      addresses: offer.addresses,
      port: offer.port,
      expiresAt: offer.expiresAt,
    );
    await expectLater(phone.service.pairWith(forged, confirm: (_) async => true), throwsA(isA<SyncException>()));
    expect(await pc.devices.pairedDevices(), isEmpty);
    expect(await phone.devices.pairedDevices(), isEmpty);
  });

  test('QR vencido: pairWith lo rechaza', () async {
    final offer = await pc.service.startPairing(confirm: (_) async => true);
    now = now.add(const Duration(minutes: 3));
    await expectLater(
      phone.service.pairWith(offer, confirm: (_) async => true),
      hasCode(SyncErrorCode.offerExpired),
    );
  });

  test('sincronizar: cambios en cada lado se unen y los dos quedan iguales', () async {
    await pair();
    await pc.repo.save(draft('Solo en la PC', due));
    now = now.add(const Duration(minutes: 1));
    await phone.repo.save(draft('Solo en el celular', due));

    await listen();
    expect(pc.service.port, isNotNull);
    final report = await phone.service.syncNow();
    expect(report.sent, 1);
    expect(report.received, 1);
    expect(report.devices, 1);
    expect(await dump(pc.repo), await dump(phone.repo));
    expect([for (final r in await phone.repo.watchAll().first) r.title]..sort(),
        ['Solo en el celular', 'Solo en la PC']);

    // Segunda vez: nada nuevo.
    final again = await phone.service.syncNow();
    expect(again.sent, 0);
    expect(again.received, 0);
  });

  test('conflicto: gana el cambio más reciente campo por campo', () async {
    await pair();
    final r = await pc.repo.save(draft('Original', due));
    await listen();
    await phone.service.syncNow();
    now = now.add(const Duration(minutes: 1));
    await pc.repo.save(r.copyWith(title: 'Título de la PC'));
    now = now.add(const Duration(minutes: 1));
    await phone.repo.save((await phone.repo.byId(r.id))!.copyWith(notes: 'Nota del celular'));
    await phone.service.syncNow();
    final onPc = (await pc.repo.byId(r.id))!;
    final onPhone = (await phone.repo.byId(r.id))!;
    expect(onPc.title, 'Título de la PC');
    expect(onPc.notes, 'Nota del celular');
    expect(onPhone.title, 'Título de la PC');
    expect(await dump(pc.repo), await dump(phone.repo));
  });

  test('borrar en un lado se propaga', () async {
    await pair();
    final r = await pc.repo.save(draft('Para borrar', due));
    await listen();
    await phone.service.syncNow();
    expect(await phone.repo.byId(r.id), isNotNull);
    now = now.add(const Duration(minutes: 1));
    await phone.repo.delete(r.id);
    await phone.service.syncNow();
    expect(await pc.repo.watchAll().first, isEmpty);
  });

  test('el servidor avisa por synced cuando recibe una sincronización', () async {
    await pair();
    await listen();
    final got = pc.service.synced.first;
    await phone.repo.save(draft('Nuevo', due));
    await phone.service.syncNow();
    final report = await got.timeout(const Duration(seconds: 2));
    expect(report.received, 1);
  });

  test('sin dispositivos emparejados: notPaired', () async {
    await expectLater(phone.service.syncNow(), hasCode(SyncErrorCode.notPaired));
    expect(phone.service.status.lastError?.code, SyncErrorCode.notPaired);
  });

  test('el otro lado no está escuchando: peerNotFound', () async {
    await pair();
    await Future<void>.delayed(const Duration(milliseconds: 200)); // el servidor del QR ya se cerró
    await expectLater(phone.service.syncNow(), hasCode(SyncErrorCode.peerNotFound));
  });

  test('desemparejar en la PC: su clave ya no se acepta', () async {
    await pair();
    await listen();
    await phone.service.syncNow();
    await pc.service.unpair('cel');
    expect(await pc.devices.pairedDevices(), isEmpty);
    await phone.repo.save(draft('Intento', due));
    await expectLater(phone.service.syncNow(), throwsA(isA<SyncException>()));
    expect(await pc.repo.watchAll().first, isEmpty);
  });

  test('un dispositivo que se hace pasar por emparejado (clave no registrada) es rechazado', () async {
    await pair();
    await listen();
    final intruder = await makeSide('intruso', 'android', FakeDiscovery());
    // El intruso sabe la clave pública de la PC (es pública) pero la PC no sabe la de él.
    await intruder.devices.savePaired((await phone.devices.pairedDevices()).single);
    await expectLater(intruder.service.syncNow(), throwsA(isA<SyncException>()));
    await intruder.service.dispose();
    await intruder.repo.close();
  });

  test('descubrimiento: sin dirección guardada se usa lo que anuncia mDNS', () async {
    await pair();
    await listen();
    final viaMdns = SyncService(
      store: phone.repo,
      keys: phone.keys,
      devices: phone.devices,
      discovery: FakeDiscovery([PeerAddress(InternetAddress.loopbackIPv4, pc.service.port!)]),
      allowLoopback: true,
      clock: () => now,
    );
    await phone.repo.save(draft('Por mDNS', due));
    final report = await viaMdns.syncNow();
    expect(report.sent, 1);
    expect((await pc.repo.watchAll().first).single.title, 'Por mDNS');
    await viaMdns.dispose();
  });
  test('con QR vigente pero sin "Aceptar sincronización", un emparejado no puede sincronizar', () async {
    await pair();
    await pc.service.startPairing(confirm: (_) async => true); // abre el servidor, sin escuchar
    phoneDiscovery.peers = [PeerAddress(InternetAddress.loopbackIPv4, pc.service.port!)];
    await phone.repo.save(draft('No debe pasar', due));
    await expectLater(phone.service.syncNow(), throwsA(isA<SyncException>()));
    expect(await pc.repo.watchAll().first, isEmpty);
  });

  test('syncNow prueba como máximo 4 candidatos y siempre deja syncing en false', () async {
    await pair();
    phoneDiscovery.peers = [
      for (var i = 0; i < 10; i++) PeerAddress(InternetAddress.loopbackIPv4, 1 + i), // puertos sin servicio
    ];
    final states = <bool>[];
    final sub = phone.service.statusStream.listen((s) => states.add(s.syncing));
    await expectLater(phone.service.syncNow(), throwsA(isA<SyncException>()));
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(phone.service.status.syncing, isFalse);
    expect(states.last, isFalse);
    await sub.cancel();
  });

  test('dispose cierra el servidor y las conexiones abiertas, y termina', () async {
    await listen();
    final open = await Socket.connect(InternetAddress.loopbackIPv4, pc.service.port!);
    final closed = Completer<void>();
    open.listen((_) {}, onDone: closed.complete, onError: (Object _) => closed.complete());
    await Future<void>.delayed(const Duration(milliseconds: 100));
    await pc.service.dispose().timeout(const Duration(seconds: 5));
    await closed.future.timeout(const Duration(seconds: 2));
    expect(pc.service.port, isNull);
  });
  test('escuchar anuncia el puerto por mDNS y dejar de escuchar lo quita', () async {
    final disc = FakeDiscovery();
    final side = await makeSide('x', 'windows', disc);
    await side.service.startListening();
    expect(disc.announcedPort, side.service.port);
    expect(side.service.status.listening, isTrue);
    await side.service.stopListening();
    expect(disc.announcedPort, isNull);
    expect(side.service.port, isNull);
    expect(side.service.status.listening, isFalse);
    await side.service.dispose();
    await side.repo.close();
  });

  test('el estado se publica en statusStream', () async {
    final states = <SyncStatus>[];
    final sub = pc.service.statusStream.listen(states.add);
    await listen();
    await pc.service.stopListening();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(states.map((s) => s.listening), [true, false]);
    await sub.cancel();
  });
}







