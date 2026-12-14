// Almacenamiento seguro detrás de una interfaz pequeña (para probar sin
// plugins).
//
// Qué protección usa flutter_secure_storage 11.2.0 (leído en su código):
// - Android: valores cifrados con AES-GCM; la clave AES va envuelta con
//   RSA-OAEP por una clave del Android Keystore (AndroidOptions por defecto).
//   Remi usa su propio espacio (`storageNamespace`) para no mezclarse con
//   otros datos de la app.
// - Windows (flutter_secure_storage_windows 4.2.2, clase
//   DpapiJsonFileMapStorage): todos los valores van en un JSON cifrado con
//   DPAPI (CryptProtectData, ámbito del usuario de Windows, sin entropía
//   extra) en `<carpeta de soporte de la app>\flutter_secure_storage.dat`.
//   Con `useBackwardCompatibility: false` (por defecto) no se usa el
//   Administrador de credenciales.
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<bool> contains(String key);
}

/// Implementación real con flutter_secure_storage.
class FlutterSecureStore implements SecureStore {
  const FlutterSecureStore({
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(storageNamespace: 'remi_security'),
      wOptions: WindowsOptions(),
    ),
  });

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<bool> contains(String key) => _storage.containsKey(key: key);
}

/// En memoria, para pruebas. Se puede compartir entre dos servicios para
/// simular que la app se cerró y se volvió a abrir.
class MemorySecureStore implements SecureStore {
  MemorySecureStore([Map<String, String>? initial])
      : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);

  @override
  Future<bool> contains(String key) async => values.containsKey(key);
}
