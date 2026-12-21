// Última dirección conocida de cada dispositivo emparejado ("host|puerto").
// Va en un archivo propio y no en SecureStore: en Windows, escribir en
// flutter_secure_storage.dat reescribe el archivo donde está la bóveda del PIN.
// La dirección no es secreta (el otro lado igual se verifica con su clave).
library;

import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract interface class AddressStore {
  Future<String?> read(String id);
  Future<void> write(String id, String value);
  Future<void> delete(String id);
}

/// En memoria, para pruebas. `writes` cuenta las escrituras reales.
class MemoryAddressStore implements AddressStore {
  final Map<String, String> values = {};
  int writes = 0;

  @override
  Future<String?> read(String id) async => values[id];

  @override
  Future<void> write(String id, String value) async {
    if (values[id] == value) return;
    values[id] = value;
    writes++;
  }

  @override
  Future<void> delete(String id) async => values.remove(id);
}

/// Un archivo JSON `{id: "host|puerto"}`, escrito en temporal + renombrado. Solo
/// escribe si el valor cambió.
class FileAddressStore implements AddressStore {
  FileAddressStore(this._resolvePath);

  /// `<carpeta de soporte de la app>/remi_sync_addresses.json`.
  factory FileAddressStore.inAppSupportDir({String fileName = 'remi_sync_addresses.json'}) =>
      FileAddressStore(() async {
        final dir = await getApplicationSupportDirectory();
        return p.join(dir.path, fileName);
      });

  final Future<String> Function() _resolvePath;
  Map<String, String>? _cache;

  Future<Map<String, String>> _load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final map = <String, String>{};
    try {
      final file = File(await _resolvePath());
      if (await file.exists()) {
        final json = jsonDecode(await file.readAsString());
        if (json is Map) {
          for (final e in json.entries) {
            if (e.key is String && e.value is String) map[e.key as String] = e.value as String;
          }
        }
      }
    } on FormatException {
      // Archivo dañado: se empieza vacío (se vuelve a descubrir por mDNS).
    } on FileSystemException {
      // Igual.
    }
    return _cache = map;
  }

  Future<void> _save(Map<String, String> map) async {
    final path = await _resolvePath();
    final tmp = File('$path.tmp');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsString(jsonEncode(map), flush: true);
    try {
      await tmp.rename(path);
    } on FileSystemException {
      final target = File(path);
      if (await target.exists()) await target.delete();
      await tmp.rename(path);
    }
  }

  @override
  Future<String?> read(String id) async => (await _load())[id];

  @override
  Future<void> write(String id, String value) async {
    final map = await _load();
    if (map[id] == value) return;
    map[id] = value;
    await _save(map);
  }

  @override
  Future<void> delete(String id) async {
    final map = await _load();
    if (map.remove(id) != null) await _save(map);
  }
}
