// Lo que Remi guarda de su llave: solo copias envueltas, nunca la clave sola.
import 'dart:convert';

import 'key_crypto.dart';

/// Las dos copias envueltas de la clave de la base: con el PIN y con el código
/// de recuperación. Se guarda en el almacenamiento seguro (DPAPI en Windows,
/// Keystore en Android).
class KeyVault {
  const KeyVault({required this.pin, required this.recovery});

  static const int version = 1;

  final WrappedKey pin;
  final WrappedKey recovery;

  KeyVault withPin(WrappedKey newPin) =>
      KeyVault(pin: newPin, recovery: recovery);

  String encode() => jsonEncode({
        'v': version,
        'pin': pin.toJson(),
        'rec': recovery.toJson(),
      });

  /// Lanza [FormatException] si el contenido está dañado.
  static KeyVault decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map || json['v'] != version) {
      throw const FormatException('versión de llave desconocida');
    }
    final pin = WrappedKey.fromJson(json['pin']);
    final rec = WrappedKey.fromJson(json['rec']);
    if (pin.kind != WrapKind.pin || rec.kind != WrapKind.recovery) {
      throw const FormatException('copias de la llave mezcladas');
    }
    return KeyVault(pin: pin, recovery: rec);
  }
}

/// Respaldo en un archivo normal con SOLO la copia envuelta con el código de
/// recuperación (120 bits al azar: no se puede adivinar aunque alguien copie
/// el archivo). Sirve si el almacenamiento seguro se borra o se daña: con el
/// código se recupera la llave y se pone un PIN nuevo.
///
/// La copia del PIN nunca va aquí: un PIN de 6 dígitos sí se podría probar
/// fuera de la app, por eso solo vive dentro de DPAPI / Keystore.
class RecoveryBackup {
  const RecoveryBackup(this.recovery);

  static const int version = 1;

  final WrappedKey recovery;

  String encode() => jsonEncode({'v': version, 'rec': recovery.toJson()});

  static RecoveryBackup decode(String text) {
    final json = jsonDecode(text);
    if (json is! Map || json['v'] != version) {
      throw const FormatException('versión de respaldo desconocida');
    }
    final rec = WrappedKey.fromJson(json['rec']);
    if (rec.kind != WrapKind.recovery) {
      throw const FormatException('el respaldo no es de recuperación');
    }
    return RecoveryBackup(rec);
  }
}
