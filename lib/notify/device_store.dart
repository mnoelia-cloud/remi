import 'dart:io';

import 'package:flutter/foundation.dart';

import 'ports.dart';
import 'protected_file_store.dart';
import 'secure_key_value_store.dart';

KeyValueStore? _device;

/// Almacenamiento de los avisos en este dispositivo. Una sola instancia por
/// isolate: el servicio, la bandeja y la tarea programada la comparten.
///
/// - Windows: archivo propio cifrado con DPAPI ([ProtectedFileStore]), aparte
///   del `flutter_secure_storage.dat` donde está la llave de la base.
/// - Android: flutter_secure_storage con su propio espacio
///   ([SecureKeyValueStore]).
KeyValueStore deviceNotifyStore() => _device ??= !kIsWeb && Platform.isWindows
    ? ProtectedFileStore.forWindows()
    : const SecureKeyValueStore();
