// Une la sincronización y el respaldo (lib/sync) con las pantallas (lib/ui).
// Dueño: líder. Los mensajes de error son los de SyncException/BackupException:
// en español y sin datos de la persona.
import 'dart:async';

import 'dart:convert' show base64Decode, base64Encode;

import 'package:drift/drift.dart' show BooleanExpressionOperators, Value;
import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/db/database.dart';
import '../data/sync_store.dart';
import '../sync/backup.dart';
import '../sync/sync_service.dart';
import '../ui/sync/sync_controller.dart';

/// Los dispositivos emparejados viven en la tabla `devices` de la base cifrada.
class DriftDevicesStore implements DevicesStore {
  DriftDevicesStore(this._db);

  final RemiDatabase _db;

  @override
  Future<DeviceIdentity> thisDevice() async {
    final row = await (_db.select(_db.devices)
          ..where((d) => d.isThisDevice.equals(true) & d.deleted.equals(false))
          ..limit(1))
        .getSingle();
    return DeviceIdentity(id: row.id, name: row.name, platform: row.platform);
  }

  @override
  Future<List<PairedDevice>> pairedDevices() async {
    final rows = await (_db.select(_db.devices)
          ..where((d) => d.isThisDevice.equals(false) & d.deleted.equals(false) & d.publicKey.isNotNull()))
        .get();
    return [
      for (final r in rows)
        PairedDevice(
          id: r.id,
          name: r.name,
          platform: r.platform,
          publicKey: base64Decode(r.publicKey!),
          pairedAt: DateTime.fromMillisecondsSinceEpoch(r.pairedAt ?? 0),
          lastSyncAt: r.lastSyncAt == null ? null : DateTime.fromMillisecondsSinceEpoch(r.lastSyncAt!),
        ),
    ];
  }

  @override
  Future<void> savePaired(PairedDevice d) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    await _db.into(_db.devices).insertOnConflictUpdate(DevicesCompanion(
          id: Value(d.id),
          name: Value(d.name),
          platform: Value(d.platform),
          isThisDevice: const Value(false),
          publicKey: Value(base64Encode(d.publicKey)),
          pairedAt: Value(d.pairedAt.millisecondsSinceEpoch),
          lastSyncAt: Value(d.lastSyncAt?.millisecondsSinceEpoch),
          updatedAt: Value(now),
          deleted: const Value(false),
        ));
  }

  @override
  Future<void> removePaired(String id) async {
    await (_db.update(_db.devices)..where((t) => t.id.equals(id) & t.isThisDevice.equals(false))).write(
      DevicesCompanion(
        deleted: const Value(true),
        publicKey: const Value(null),
        updatedAt: Value(DateTime.now().millisecondsSinceEpoch),
      ),
    );
  }

  @override
  Future<void> markSynced(String id, DateTime at) async {
    await (_db.update(_db.devices)..where((t) => t.id.equals(id)))
        .write(DevicesCompanion(lastSyncAt: Value(at.millisecondsSinceEpoch)));
  }
}

SyncDevice _uiDevice(PairedDevice d) => SyncDevice(
      id: d.id,
      name: d.name.isEmpty ? (d.platform == 'windows' ? 'PC' : 'Celular') : d.name,
      platform: switch (d.platform) {
        'windows' => 'Windows',
        'android' => 'Android',
        final p => p,
      },
      lastSync: d.lastSyncAt,
    );

/// Adaptador de [SyncService] a lo que pide la interfaz.
class SyncUiController extends ChangeNotifier implements SyncController {
  SyncUiController(this._service, this._devices, {required this.isHost, this.onSynced}) {
    _sub = _service.statusStream.listen((_) => unawaited(_refresh()));
    _syncedSub = _service.synced.listen((r) {
      _lastResult = SyncOutcome(sent: r.sent, received: r.received, at: r.at, pendingPhotos: r.pendingPhotos);
      _lastError = null;
      onSynced?.call();
      unawaited(_refresh());
    });
    unawaited(_refresh());
  }

  final SyncService _service;
  final DevicesStore _devices;
  @override
  final bool isHost;

  /// Se llama después de cada sincronización que aplicó cambios aquí.
  final void Function()? onSynced;

  late final StreamSubscription<SyncStatus> _sub;
  late final StreamSubscription<SyncReport> _syncedSub;
  SyncOutcome? _lastResult;
  String? _lastError;
  List<SyncDevice> _deviceList = const [];
  bool _disposed = false;

  Future<void> _refresh() async {
    if (_disposed) return;
    try {
      final list = [for (final d in await _devices.pairedDevices()) _uiDevice(d)];
      if (_disposed) return;
      _deviceList = list;
      notifyListeners();
    } catch (_) {
      // Al bloquear, la base se puede cerrar con la consulta en vuelo.
    }
  }

  /// Al bloquear: deja de escuchar antes de que se cierren el servicio y la base.
  /// La pantalla puede seguir montada un rato; [dispose] llega después.
  void close() {
    _disposed = true;
    _sub.cancel();
    _syncedSub.cancel();
  }

  @override
  SyncState get state {
    final s = _service.status;
    return SyncState(
      listening: s.listening,
      pairing: s.pairing,
      syncing: s.syncing,
      lastResult: _lastResult,
      lastError: _lastError ?? s.lastError?.message,
      devices: _deviceList,
    );
  }

  @override
  Future<void> syncNow() async {
    _lastError = null;
    try {
      final r = await _service.syncNow();
      _lastResult = SyncOutcome(sent: r.sent, received: r.received, at: r.at, pendingPhotos: r.pendingPhotos);
    } on SyncException catch (e) {
      _lastError = e.message;
    } catch (_) {
      _lastError = 'No se pudo sincronizar.';
    }
    await _refresh();
  }

  @override
  Future<void> setListening(bool on) async {
    try {
      on ? await _service.startListening() : await _service.stopListening();
    } on SyncException catch (e) {
      _lastError = e.message;
    } catch (_) {
      _lastError = 'No se pudo activar la sincronización.';
    }
    await _refresh();
  }

  @override
  Future<PairingInvite> startPairing({required PairingConfirm confirm}) async {
    final done = Completer<SyncDevice>();
    late final StreamSubscription<PairingEvent> events;
    events = _service.pairingEvents.listen((e) {
      if (done.isCompleted) return;
      switch (e.kind) {
        case PairingEventKind.paired:
          done.complete(_uiDevice(e.device!));
        case PairingEventKind.failed:
          done.completeError(SyncUiException(e.error?.message ?? 'No se pudo emparejar.'));
        case PairingEventKind.expired:
          done.completeError(const SyncUiException('El código venció. Genera otro.'));
        default:
          break;
      }
    });
    unawaited(done.future.then((_) {}, onError: (_) {}).whenComplete(() {
      events.cancel();
      unawaited(_refresh());
    }));
    try {
      final offer = await _service.startPairing(confirm: confirm);
      return PairingInvite(qr: offer.toQrString(), expiresAt: offer.expiresAt, result: done.future);
    } on SyncException catch (e) {
      await events.cancel();
      throw SyncUiException(e.message);
    }
  }

  @override
  Future<void> cancelPairing() async {
    _service.cancelPairing();
  }

  @override
  Future<SyncDevice> pairWith(String qr, {required PairingConfirm confirm}) async {
    try {
      final offer = PairingOffer.fromQrString(qr);
      final d = await _service.pairWith(offer, confirm: confirm);
      await _refresh();
      return _uiDevice(d);
    } on SyncException catch (e) {
      throw SyncUiException(e.message);
    }
  }

  @override
  Future<void> unpair(String id) async {
    await _service.unpair(id);
    await _refresh();
  }

  @override
  void dispose() {
    close();
    super.dispose();
  }
}

/// Adaptador de `backup.dart`. Después de restaurar llama a [onRestored]
/// (el líder reprograma los avisos).
class BackupUiController implements BackupController {
  BackupUiController(this._store, {this.onRestored});

  final SyncStore _store;
  final void Function()? onRestored;

  @override
  Future<List<int>> create(String password) async {
    try {
      return await createBackup(_store, password);
    } on BackupException catch (e) {
      throw BackupUiException(e.message);
    }
  }

  @override
  Future<RestoreSummary> restore(List<int> bytes, String password) async {
    try {
      final r = await restoreBackup(_store, bytes, password);
      onRestored?.call();
      return RestoreSummary(rows: r.rows, applied: r.applied);
    } on BackupException catch (e) {
      throw BackupUiException(e.message);
    }
  }
}
