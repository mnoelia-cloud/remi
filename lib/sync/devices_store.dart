// Dispositivos emparejados. La tabla `devices` de la base los guarda; esta
// interfaz es lo que necesita SyncService (la implementación con Drift la conecta
// el líder). `InMemoryDevicesStore` sirve para pruebas y maquetas.
library;

import 'pairing.dart';

abstract interface class DevicesStore {
  /// Identidad de este dispositivo (id estable, nombre y plataforma).
  Future<DeviceIdentity> thisDevice();

  /// Dispositivos emparejados (no incluye este ni los desemparejados).
  Future<List<PairedDevice>> pairedDevices();

  /// Guarda o reemplaza un dispositivo emparejado (por `id`).
  Future<void> savePaired(PairedDevice device);

  /// Desempareja: borra la clave pública guardada; su clave deja de aceptarse.
  Future<void> removePaired(String id);

  /// Anota cuándo se sincronizó por última vez.
  Future<void> markSynced(String id, DateTime at);
}

class InMemoryDevicesStore implements DevicesStore {
  InMemoryDevicesStore(this.identity);

  final DeviceIdentity identity;
  final Map<String, PairedDevice> devices = {};

  @override
  Future<DeviceIdentity> thisDevice() async => identity;

  @override
  Future<List<PairedDevice>> pairedDevices() async => devices.values.toList();

  @override
  Future<void> savePaired(PairedDevice device) async => devices[device.id] = device;

  @override
  Future<void> removePaired(String id) async => devices.remove(id);

  @override
  Future<void> markSynced(String id, DateTime at) async {
    final d = devices[id];
    if (d != null) devices[id] = d.withLastSync(at);
  }
}
