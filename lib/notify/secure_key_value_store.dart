import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'ports.dart';

/// [KeyValueStore] real con flutter_secure_storage (Keystore en Android). Las
/// claves de los avisos empiezan con `remi.notify.` y van en su propio espacio.
///
/// En Windows los avisos NO usan esta clase (ver `deviceNotifyStore`): ahí el
/// plugin comparte un solo archivo con la llave de la base.
class SecureKeyValueStore implements KeyValueStore {
  const SecureKeyValueStore({
    this._storage = const FlutterSecureStorage(
      aOptions: AndroidOptions(storageNamespace: 'remi_avisos'),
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
}
