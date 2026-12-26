// Arnés de los flujos de la fase 3 (dueño: qa-tester).
//
// Dos "dispositivos" completos (repositorio + SyncService + dispositivos
// emparejados + claves) que hablan por sockets reales en 127.0.0.1. Nada toca
// datos reales: bases en memoria (Drift con SQLite en memoria o repositorio en
// memoria), claves en MemorySecureStore y descubrimiento falso (sin mDNS).
import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/app/sync_wiring.dart';
import 'package:remi/data/db/database.dart';
import 'package:remi/data/drift_repository.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/data/repository_rules.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/security/key_crypto.dart' show KdfParams;
import 'package:remi/security/secure_store.dart';
import 'package:remi/sync/backup.dart';
import 'package:remi/sync/network.dart';
import 'package:remi/sync/sync_service.dart';
import 'package:remi/ui/sync/sync_controller.dart';
import 'package:remi/ui/sync/sync_io.dart' show BackupFiles, PickedBackup;

import '../sync/helpers.dart' show FakeDiscovery;

/// Qué guarda los datos de cada dispositivo.
enum StoreKind {
  memory('repositorio en memoria'),
  drift('Drift (SQLite en memoria)');

  const StoreKind(this.label);
  final String label;
}

/// Reloj de la prueba, compartido por los dos dispositivos (la sincronización
/// recorta sellos que se pasan de 5 minutos del reloj local).
class TestClock {
  TestClock(this.now);
  DateTime now;
  DateTime call() => now;
  void advance(Duration d) => now = now.add(d);
}

class Node {
  Node._({
    required this.id,
    required this.name,
    required this.store,
    required this.devices,
    required this.keys,
    required this.service,
    required this.discovery,
  });

  final String id;
  final String name;
  final RemiStore store;
  final DevicesStore devices;
  final DeviceKeys keys;
  final SyncService service;
  final FakeDiscovery discovery;

  static Future<Node> create(
    StoreKind kind,
    String id,
    String platform,
    String name,
    TestClock clock, {
    // Para espiar lo que la sincronización lee y aplica en este equipo.
    SyncStore Function(RemiStore store)? wrap,
  }) async {
    final RemiStore store;
    final DevicesStore devices;
    var deviceId = id;
    switch (kind) {
      case StoreKind.memory:
        store = InMemoryReminderRepository(deviceId: id, clock: clock.call);
        devices = InMemoryDevicesStore(DeviceIdentity(id: id, name: name, platform: platform));
      case StoreKind.drift:
        // Cada dispositivo tiene su propia base en memoria: el aviso de drift
        // de "varias bases" no aplica.
        driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
        final db = RemiDatabase.inMemory();
        deviceId = await db.ensureThisDevice(name: name, platform: platform);
        store = DriftReminderRepository(db, deviceId: deviceId, clock: clock.call);
        devices = DriftDevicesStore(db);
    }
    final discovery = FakeDiscovery();
    final keys = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: List<int>.filled(32, 7));
    final service = SyncService(
      store: wrap == null ? store : wrap(store),
      keys: keys,
      devices: devices,
      discovery: discovery,
      addressStore: MemoryAddressStore(),
      allowLoopback: true,
      clock: clock.call,
      preferredPort: 0,
      addressProvider: () async => [InternetAddress.loopbackIPv4],
    );
    return Node._(
      id: deviceId,
      name: name,
      store: store,
      devices: devices,
      keys: keys,
      service: service,
      discovery: discovery,
    );
  }

  Future<void> dispose() async {
    await service.dispose();
    await store.close();
  }
}

/// La PC empieza a escuchar y el anuncio (falso) del celular apunta a ella.
Future<void> listenOn(Node host, Node client) async {
  await host.service.startListening();
  client.discovery.peers = [PeerAddress(InternetAddress.loopbackIPv4, host.service.port!)];
}

/// Empareja [client] con [host] por el camino del QR y devuelve los dos
/// códigos de 4 dígitos que vieron (el de [host] y el de [client]).
Future<(String, String)> pairNodes(
  Node host,
  Node client,
  TestClock clock, {
  bool hostOk = true,
  bool clientOk = true,
}) async {
  String? hostCode, clientCode;
  final offer = await host.service.startPairing(confirm: (code) async {
    hostCode = code;
    return hostOk;
  });
  final scanned = PairingOffer.fromQrString(offer.toQrString(), now: clock.now, allowLoopback: true);
  // Si el emparejamiento falla, este future termina solo (false) al cerrar el servicio.
  final hostSaw = host.service.pairingEvents
      .firstWhere((e) => e.kind == PairingEventKind.paired)
      .then<bool>((_) => true, onError: (Object _) => false);
  await client.service.pairWith(scanned, confirm: (code) async {
    clientCode = code;
    return clientOk;
  });
  expect(await hostSaw.timeout(const Duration(seconds: 2)), isTrue, reason: 'la PC también quedó emparejada');
  return (hostCode!, clientCode!);
}

/// [SyncUiController] (el adaptador real que une la interfaz con SyncService)
/// con los dos ajustes que las pruebas necesitan:
///
/// - `pairWith` acepta direcciones 127.0.0.1 (el real las descarta por no ser
///   de red privada, que es lo correcto fuera de las pruebas);
/// - guarda el último QR que mostró la PC, para "escanearlo".
///
/// La lista de dispositivos se relee aquí porque la del adaptador real es
/// privada y `pairWith` ya no la refresca.
class LoopbackSyncUi extends SyncUiController {
  LoopbackSyncUi(
    this.service,
    this.devicesStore, {
    required super.isHost,
    required this.clock,
    super.onSynced,
  }) : super(service, devicesStore) {
    unawaited(_reload());
    _subs = [
      service.statusStream.listen((_) => unawaited(_reload())),
      service.synced.listen((_) => unawaited(_reload())),
    ];
  }

  final SyncService service;
  final DevicesStore devicesStore;
  final TestClock clock;

  /// Último QR que generó [startPairing].
  String? lastQr;
  List<SyncDevice>? _mine;
  late final List<StreamSubscription<Object?>> _subs;
  bool _gone = false;

  Future<void> _reload() async {
    final list = [
      for (final d in await devicesStore.pairedDevices())
        SyncDevice(
          id: d.id,
          name: d.name,
          platform: d.platform == 'windows' ? 'Windows' : 'Android',
          lastSync: d.lastSyncAt,
        ),
    ];
    if (_gone) return;
    _mine = list;
    notifyListeners();
  }

  @override
  void dispose() {
    _gone = true;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    super.dispose();
  }

  @override
  SyncState get state {
    final s = super.state;
    return SyncState(
      listening: s.listening,
      pairing: s.pairing,
      syncing: s.syncing,
      lastResult: s.lastResult,
      lastError: s.lastError,
      devices: _mine ?? s.devices,
    );
  }

  @override
  Future<PairingInvite> startPairing({required PairingConfirm confirm}) async {
    final invite = await super.startPairing(confirm: confirm);
    lastQr = invite.qr;
    return invite;
  }

  @override
  Future<SyncDevice> pairWith(String qr, {required PairingConfirm confirm}) async {
    try {
      final offer = PairingOffer.fromQrString(qr, now: clock.now, allowLoopback: true);
      final d = await service.pairWith(offer, confirm: confirm);
      await _reload();
      return SyncDevice(id: d.id, name: d.name, platform: d.platform == 'windows' ? 'Windows' : 'Android');
    } on SyncException catch (e) {
      throw SyncUiException(e.message);
    }
  }

  @override
  Future<void> syncNow() async {
    await super.syncNow();
    await _reload();
  }

  @override
  Future<void> unpair(String id) async {
    await super.unpair(id);
    await _reload();
  }
}

/// Archivos de respaldo en memoria (sin selector de archivos).
class MemoryBackupFiles implements BackupFiles {
  String? savedName;
  List<int>? savedBytes;

  /// Si es false, simula que la persona canceló el selector.
  bool saveOk = true;

  @override
  Future<bool> save(String fileName, List<int> bytes) async {
    if (!saveOk) return false;
    savedName = fileName;
    savedBytes = List.of(bytes);
    return true;
  }

  /// Entrega lo último que se guardó (como si la persona lo eligiera).
  @override
  Future<PickedBackup?> pick() async {
    final b = savedBytes;
    return b == null ? null : PickedBackup(savedName!, b);
  }
}

/// Igual que `BackupUiController` pero con Argon2id liviano (`testOnly`), para
/// que las pruebas de pantalla no tarden.
class FastBackupController implements BackupController {
  FastBackupController(this.store);

  final SyncStore store;
  int restores = 0;

  @override
  Future<List<int>> create(String password) async {
    try {
      return await createBackup(store, password, kdf: KdfParams.testOnly);
    } on BackupException catch (e) {
      throw BackupUiException(e.message);
    }
  }

  @override
  Future<RestoreSummary> restore(List<int> bytes, String password) async {
    try {
      final r = await restoreBackup(store, bytes, password, kdf: KdfParams.testOnly);
      restores++;
      return RestoreSummary(rows: r.rows, applied: r.applied);
    } on BackupException catch (e) {
      throw BackupUiException(e.message);
    }
  }
}

/// Hace [body] con la red real mientras se siguen pintando cuadros.
///
/// Hace falta cuando el otro lado nació en la zona falsa de la prueba (por
/// ejemplo, "Aceptar sincronización" tocado en la pantalla): sus
/// continuaciones solo avanzan al pintar cuadros.
Future<void> netCall(WidgetTester tester, Future<void> Function() body) async {
  var finished = false;
  Object? error;
  await tester.runAsync(() async {
    unawaited(body().then<void>((_) => finished = true, onError: (Object e) {
      error = e;
      finished = true;
    }));
  });
  await pumpNet(tester, () => finished);
  if (error != null) throw error!;
}

/// Deja correr la red real (sockets) entre cuadro y cuadro de una prueba de
/// widgets, hasta que [done] sea verdadero.
Future<void> pumpNet(WidgetTester tester, bool Function() done, {int tries = 200}) async {
  for (var i = 0; i < tries && !done(); i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 20));
  }
  expect(done(), isTrue, reason: 'la red no terminó a tiempo');
}
