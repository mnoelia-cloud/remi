// Servicio de sincronización: lo que usa la interfaz.
//
// Todo es a mano: no hay segundo plano ni temporizadores de sincronización.
// - PC (o quien reciba): `startListening()` abre el servidor y anuncia por mDNS.
// - `startPairing()` muestra el QR; el otro lado usa `pairWith()`.
// - `syncNow()` se conecta a cada dispositivo emparejado y une los cambios.
// Nada de lo que pasa por aquí (títulos, montos, claves) se registra.
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';

import '../data/sync_store.dart';
import 'address_store.dart';
import 'devices_store.dart';
import 'network.dart';
import 'pairing.dart';
import 'protocol.dart';
import 'session.dart';
import 'sync_errors.dart';

export 'address_store.dart' show AddressStore, FileAddressStore, MemoryAddressStore;
export 'devices_store.dart' show DevicesStore, InMemoryDevicesStore;
export 'pairing.dart' show DeviceIdentity, DeviceKeys, PairedDevice, PairingOffer;
export 'sync_errors.dart' show SyncErrorCode, SyncException;

/// Lo que dice la interfaz tras sincronizar: "3 cambios enviados, 5 recibidos".
class SyncReport {
  const SyncReport({
    required this.sent,
    required this.received,
    required this.devices,
    required this.at,
    this.pendingPhotos = 0,
  });

  /// Fotos que no entraron esta vez: viajan al volver a sincronizar.
  final int pendingPhotos;

  /// Cambios que aplicaron los otros dispositivos.
  final int sent;

  /// Cambios que se aplicaron aquí.
  final int received;

  /// Con cuántos dispositivos se sincronizó.
  final int devices;
  final DateTime at;

  @override
  String toString() =>
      'SyncReport(sent: $sent, received: $received, devices: $devices, pendingPhotos: $pendingPhotos)';
}

/// Estado para mostrar en Ajustes.
class SyncStatus {
  const SyncStatus({
    this.listening = false,
    this.pairing = false,
    this.syncing = false,
    this.lastReport,
    this.lastError,
  });

  /// "Aceptar sincronización" está activo.
  final bool listening;

  /// Hay un QR vigente.
  final bool pairing;
  final bool syncing;
  final SyncReport? lastReport;

  /// Último error (con su texto en español en `message`); se borra al siguiente éxito.
  final SyncException? lastError;

  SyncStatus copyWith({
    bool? listening,
    bool? pairing,
    bool? syncing,
    SyncReport? lastReport,
    SyncException? lastError,
    bool clearError = false,
  }) =>
      SyncStatus(
        listening: listening ?? this.listening,
        pairing: pairing ?? this.pairing,
        syncing: syncing ?? this.syncing,
        lastReport: lastReport ?? this.lastReport,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

enum PairingEventKind {
  /// Alguien con el secreto del QR se conectó (aún falta confirmar).
  peerConnected,

  /// Hay un código de 4 dígitos para confirmar.
  codeReady,

  /// Quedó emparejado.
  paired,

  /// Se canceló o falló.
  failed,

  /// El QR venció.
  expired,
}

class PairingEvent {
  const PairingEvent(this.kind, {this.code, this.device, this.error});
  final PairingEventKind kind;
  final String? code;
  final PairedDevice? device;
  final SyncException? error;
}

const Duration _pairConfirmTimeout = Duration(minutes: 2);
const Duration _announceRotation = Duration(minutes: 15);

class SyncService {
  SyncService({
    required this._store,
    required this._keys,
    required this._devices,
    SyncDiscovery? discovery,
    this._addressStore,
    this._allowLoopback = false,
    DateTime Function()? clock,
    this._random,
    Future<List<InternetAddress>> Function()? addressProvider,
    this._preferredPort = kDefaultSyncPort,
  })  : _discovery = discovery ?? MdnsSyncDiscovery(),
        _clock = clock ?? DateTime.now,
        _addressProvider = addressProvider ?? localPrivateAddresses;

  final SyncStore _store;
  final DeviceKeys _keys;
  final DevicesStore _devices;
  final SyncDiscovery _discovery;
  final AddressStore? _addressStore;
  static const int _maxCandidates = 4;
  final bool _allowLoopback;
  final DateTime Function() _clock;
  final Random? _random;
  final Future<List<InternetAddress>> Function() _addressProvider;
  final int _preferredPort;

  SyncServer? _server;
  bool _listening = false;
  PairingSession? _pairing;
  Future<bool> Function(String code)? _pairConfirm;
  Timer? _pairingTimer;
  Timer? _rotationTimer;
  bool _busy = false;
  SyncStatus _status = const SyncStatus();

  final _statusController = StreamController<SyncStatus>.broadcast();
  final _pairingController = StreamController<PairingEvent>.broadcast();
  final _syncedController = StreamController<SyncReport>.broadcast();

  SyncStatus get status => _status;

  /// Cambios del estado (escuchar, sincronizar, error...).
  Stream<SyncStatus> get statusStream => _statusController.stream;

  /// Eventos del emparejamiento que muestra el QR.
  Stream<PairingEvent> get pairingEvents => _pairingController.stream;

  /// Se emite cada vez que una sincronización termina bien (por este lado o
  /// porque otro dispositivo se conectó): el líder reprograma avisos aquí.
  Stream<SyncReport> get synced => _syncedController.stream;

  Future<List<PairedDevice>> pairedDevices() => _devices.pairedDevices();

  void _setStatus(SyncStatus s) {
    _status = s;
    if (!_statusController.isClosed) _statusController.add(s);
  }

  void _emitPairing(PairingEvent e) {
    if (!_pairingController.isClosed) _pairingController.add(e);
  }

  // -------------------------------------------------------------------------
  // Servidor

  Future<SyncServer> _ensureServer() async {
    var s = _server;
    if (s != null) return s;
    s = SyncServer(
      onConnection: _handleIncoming,
      onSessionError: (code) {
        if (code != SyncErrorCode.handshakeFailed) {
          _setStatus(_status.copyWith(lastError: SyncException(code)));
        }
      },
      allowLoopback: _allowLoopback,
      preferredPort: _preferredPort,
    );
    await s.start();
    _server = s;
    return s;
  }

  Future<void> _stopping = Future<void>.value();

  Future<void> _stopServerIfIdle() {
    if (_listening || _pairing != null) return Future<void>.value();
    final s = _server;
    _server = null;
    return _stopping = Future.wait([_stopping, if (s != null) s.stop()]).then((_) {});
  }

  /// Número de puerto del servidor (para informar o abrir el cortafuegos).
  int? get port => _server?.isRunning == true ? _server!.port : null;

  /// "Aceptar sincronización": abre el servidor y anuncia por mDNS.
  Future<void> startListening() async {
    if (_listening) return;
    _listening = true; // antes de esperar: así un cierre pendiente del QR no apaga el servidor
    final SyncServer server;
    try {
      server = await _ensureServer();
    } catch (_) {
      _listening = false;
      rethrow;
    }
    await _discovery.announce(server.port);
    _rotationTimer?.cancel();
    _rotationTimer = Timer.periodic(_announceRotation, (_) => unawaited(_discovery.rotate()));
    _setStatus(_status.copyWith(listening: true));
  }

  Future<void> stopListening() async {
    _listening = false;
    _rotationTimer?.cancel();
    _rotationTimer = null;
    await _discovery.stopAnnouncing();
    await _stopServerIfIdle();
    _setStatus(_status.copyWith(listening: false));
  }

  Future<void> _handleIncoming(FrameTransport transport, InternetAddress remote) async {
    if (_busy) return;
    _busy = true;
    try {
      final session = _pairing;
      final secret = session?.secretIfActive(_clock());
      final paired = await _devices.pairedDevices();
      final HandshakeResult hs;
      try {
        hs = await serverHandshake(
          transport,
          keys: _keys,
          // Sin "Aceptar sincronización" solo vale el QR vigente para emparejar.
          isPaired: (k) => _listening && publicKeyIn(k, paired),
          pairingSecret: secret,
          random: _random,
        );
      } on SyncException {
        if (secret != null) session!.recordFailure();
        rethrow;
      }
      if (hs.pairing) {
        session!.consume();
        await _finishPairing(hs, _pairConfirm, initiator: false, expectedId: null);
      } else {
        final peer = paired.firstWhere((d) => publicKeyIn(hs.peerPublicKey, [d]));
        _setStatus(_status.copyWith(syncing: true));
        try {
          final r = await runSyncAsServer(hs.channel, _store);
          await _devices.markSynced(peer.id, _clock());
          _reportDone(SyncReport(
              sent: r.sent,
              received: r.received,
              devices: 1,
              at: _clock(),
              pendingPhotos: r.pendingPhotos));
        } finally {
          _setStatus(_status.copyWith(syncing: false));
        }
      }
    } finally {
      _busy = false;
    }
  }

  void _reportDone(SyncReport report) {
    _setStatus(_status.copyWith(lastReport: report, clearError: true));
    if (!_syncedController.isClosed) _syncedController.add(report);
  }

  // -------------------------------------------------------------------------
  // Emparejar

  /// Muestra el QR (lado que lo muestra, la PC). [confirm] recibe el código de 4
  /// dígitos que también ve el otro lado; devuelve `true` si coincide. El
  /// resultado llega por [pairingEvents]. Vence a los 2 minutos y sirve una vez.
  Future<PairingOffer> startPairing({required Future<bool> Function(String code) confirm}) async {
    cancelPairing();
    final server = await _ensureServer();
    final identity = await _devices.thisDevice();
    final addresses = [for (final a in await _addressProvider()) a.address];
    if (_allowLoopback && addresses.isEmpty) addresses.add(InternetAddress.loopbackIPv4.address);
    final offer = PairingOffer.create(
      identity: identity,
      publicKey: _keys.publicKey,
      addresses: addresses,
      port: server.port,
      now: _clock(),
      random: _random,
    );
    _pairing = PairingSession(offer);
    _pairConfirm = confirm;
    _pairingTimer = Timer(PairingOffer.lifetime, () {
      if (_pairing?.offer == offer) {
        _endPairing();
        _emitPairing(const PairingEvent(PairingEventKind.expired));
      }
    });
    _setStatus(_status.copyWith(pairing: true));
    return offer;
  }

  /// Cierra el QR sin emparejar.
  void cancelPairing() {
    if (_pairing == null) return;
    _pairing!.cancel();
    _endPairing();
  }

  void _endPairing() {
    _pairingTimer?.cancel();
    _pairingTimer = null;
    _pairing = null;
    _pairConfirm = null;
    _setStatus(_status.copyWith(pairing: false));
    unawaited(_stopServerIfIdle());
  }

  /// Lado que escanea el QR: se conecta, confirma el código y guarda al otro.
  Future<PairedDevice> pairWith(
    PairingOffer offer, {
    required Future<bool> Function(String code) confirm,
  }) async {
    if (offer.isExpired(_clock())) throw const SyncException(SyncErrorCode.offerExpired);
    if (_busy) throw const SyncException(SyncErrorCode.busy);
    _busy = true;
    FrameTransport? transport;
    try {
      final client = SyncClient(allowLoopback: _allowLoopback);
      SyncException? last;
      HandshakeResult? hs;
      for (final text in offer.addresses) {
        final address = InternetAddress.tryParse(text);
        if (address == null) continue;
        try {
          transport = await client.connect(address, offer.port);
          hs = await clientHandshake(
            transport,
            keys: _keys,
            serverPublic: offer.publicKey,
            pairingSecret: offer.secret,
            random: _random,
          );
          await _rememberAddress(offer.deviceId, address, offer.port);
          break;
        } on SyncException catch (e) {
          last = e;
          await transport?.close();
          transport = null;
        }
      }
      if (hs == null) throw last ?? const SyncException(SyncErrorCode.peerNotFound);
      return await _finishPairing(hs, confirm, initiator: true, expectedId: offer.deviceId);
    } finally {
      await transport?.close();
      _busy = false;
    }
  }

  /// Intercambio de identidades y confirmación, igual en los dos lados.
  Future<PairedDevice> _finishPairing(
    HandshakeResult hs,
    Future<bool> Function(String code)? confirm, {
    required bool initiator,
    required String? expectedId,
  }) async {
    final ch = hs.channel;
    try {
      if (confirm == null) throw const SyncException(SyncErrorCode.failed);
      final me = await _devices.thisDevice();
      final hello = SyncMessage(MessageType.hello,
          {'id': me.id, 'n': me.name, 'p': me.platform, 'pv': kSyncProtocolVersion});
      if (initiator) await ch.send(hello);
      final m = await ch.receive(timeout: _pairConfirmTimeout);
      if (m.type != MessageType.hello) throw const SyncException(SyncErrorCode.protocolError);
      if (m.body['pv'] != kSyncProtocolVersion) {
        // La otra Remi es de otra versión: no se empareja (una vieja no podría sincronizar).
        throw const SyncException(SyncErrorCode.updateRequired);
      }
      final id = m.body['id'], name = m.body['n'], platform = m.body['p'];
      if (id is! String || id.isEmpty || id.length > 64 || name is! String || name.length > 64 ||
          platform is! String || platform.length > 16 || id == me.id) {
        throw const SyncException(SyncErrorCode.protocolError);
      }
      if (expectedId != null && id != expectedId) {
        throw const SyncException(SyncErrorCode.protocolError);
      }
      if (!initiator) await ch.send(hello);
      _emitPairing(const PairingEvent(PairingEventKind.peerConnected));
      _emitPairing(PairingEvent(PairingEventKind.codeReady, code: hs.code));

      final ok = await confirm(hs.code).timeout(_pairConfirmTimeout, onTimeout: () => false);
      await ch.send(SyncMessage(MessageType.confirm, {'ok': ok}));
      final theirs = await ch.receive(timeout: _pairConfirmTimeout);
      if (theirs.type != MessageType.confirm) throw const SyncException(SyncErrorCode.protocolError);
      if (!ok || theirs.body['ok'] != true) throw const SyncException(SyncErrorCode.rejected);

      final device = PairedDevice(
        id: id,
        name: name,
        platform: platform,
        publicKey: hs.peerPublicKey,
        pairedAt: _clock(),
      );
      await _devices.savePaired(device);
      if (!initiator) _endPairing();
      _emitPairing(PairingEvent(PairingEventKind.paired, device: device));
      return device;
    } on SyncException catch (e) {
      if (!initiator) {
        // Un intento fallido consume el QR: hay que generar otro.
        _endPairing();
      }
      _emitPairing(PairingEvent(PairingEventKind.failed, error: e));
      rethrow;
    }
  }

  // -------------------------------------------------------------------------
  // Sincronizar

  /// Se conecta a cada dispositivo emparejado y une los cambios. Lanza
  /// [SyncException] (con texto en español) si no se pudo con ninguno.
  Future<SyncReport> syncNow() async {
    if (_busy) throw const SyncException(SyncErrorCode.busy);
    final paired = await _devices.pairedDevices();
    if (paired.isEmpty) {
      final e = const SyncException(SyncErrorCode.notPaired);
      _setStatus(_status.copyWith(lastError: e));
      throw e;
    }
    _busy = true;
    _setStatus(_status.copyWith(syncing: true));
    var sent = 0, received = 0, ok = 0, pending = 0;
    SyncException? lastError;
    try {
      for (final device in paired) {
        try {
          final r = await _syncWith(device);
          sent += r.sent;
          received += r.received;
          pending += r.pendingPhotos;
          ok++;
          await _devices.markSynced(device.id, _clock());
        } on SyncException catch (e) {
          lastError = e;
        } on FormatException {
          lastError = const SyncException(SyncErrorCode.protocolError);
        } catch (_) {
          // Cualquier otra cosa (sin detalles: podrían tener datos).
          lastError = const SyncException(SyncErrorCode.failed);
        }
      }
    } finally {
      _busy = false;
      _setStatus(_status.copyWith(syncing: false));
    }
    if (ok == 0) {
      final e = lastError ?? const SyncException(SyncErrorCode.peerNotFound);
      _setStatus(_status.copyWith(lastError: e));
      throw e;
    }
    final report = SyncReport(
        sent: sent, received: received, devices: ok, at: _clock(), pendingPhotos: pending);
    _reportDone(report);
    return report;
  }

  Future<SessionResult> _syncWith(PairedDevice device) async {
    final client = SyncClient(allowLoopback: _allowLoopback);
    SyncException? last;
    await for (final peer in _candidates(device)) {
      FrameTransport? t;
      try {
        t = await client.connect(peer.address, peer.port, timeout: const Duration(seconds: 2));
        final hs = await clientHandshake(t, keys: _keys, serverPublic: device.publicKey, random: _random);
        final result = await runSyncAsClient(hs.channel, _store);
        await _rememberAddress(device.id, peer.address, peer.port);
        return result;
      } on SyncException catch (e) {
        last = e;
        // Otro equipo que no es el emparejado, o se cortó: se prueba el siguiente.
        if (e.code == SyncErrorCode.tooLarge || e.code == SyncErrorCode.updateRequired) rethrow;
      } finally {
        await t?.close();
      }
    }
    throw last ?? const SyncException(SyncErrorCode.peerNotFound);
  }

  /// Primero la última dirección conocida (rápido), luego mDNS.
  Stream<PeerAddress> _candidates(PairedDevice device) async* {
    final seen = <String>{};
    final saved = await _recallAddress(device.id);
    if (saved != null) {
      seen.add(saved.toString());
      yield saved;
    }
    // Tope de candidatos por dispositivo: nadie en la red puede hacernos probar
    // una lista larga.
    await for (final p in _discovery.discover()) {
      if (seen.length >= _maxCandidates) break;
      if (seen.add(p.toString())) yield p;
    }
  }

  Future<void> _rememberAddress(String id, InternetAddress a, int port) async {
    try {
      await _addressStore?.write(id, '${a.address}|$port');
    } on Exception {
      // La dirección es solo una ayuda: no debe romper una sincronización lograda.
    }
  }

  Future<PeerAddress?> _recallAddress(String id) async {
    final v = await _addressStore?.read(id);
    if (v == null) return null;
    final parts = v.split('|');
    if (parts.length != 2) return null;
    final a = InternetAddress.tryParse(parts[0]);
    final p = int.tryParse(parts[1]);
    if (a == null || p == null || p < 1 || p > 65535) return null;
    if (!isPrivateAddress(a, allowLoopback: _allowLoopback)) return null;
    return PeerAddress(a, p);
  }

  /// Desempareja: borra al otro dispositivo; su clave ya no se acepta. (El otro
  /// lado debe desemparejar también; no hay aviso por red.)
  Future<void> unpair(String id) async {
    await _devices.removePaired(id);
    await _addressStore?.delete(id);
  }

  /// Cierra todo y espera a que termine de verdad (servidor, conexiones y
  /// anuncio). Llamarlo antes de cerrar la base.
  Future<void> dispose() async {
    cancelPairing();
    await stopListening();
    await _stopping;
    final s = _server;
    _server = null;
    await s?.stop();
    await _statusController.close();
    await _pairingController.close();
    await _syncedController.close();
  }
}

