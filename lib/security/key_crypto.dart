// Criptografía de la llave de Remi: clave aleatoria de la base, derivación
// Argon2id del PIN o del código de recuperación, y envoltura AES-256-GCM.
//
// Dueño: security-sync-engineer. Nada de esto se registra en logs.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart' show constantTimeBytesEquality;

/// Largo de la clave de la base (AES-256 en SQLCipher): 32 bytes.
const int dbKeyLength = 32;

const int _saltLength = 16;
const int _nonceLength = 12;
const int _macLength = 16;

/// Bytes aleatorios de un generador criptográfico ([Random.secure]).
Uint8List randomBytes(int length, [Random? random]) {
  final r = random ?? Random.secure();
  final out = Uint8List(length);
  for (var i = 0; i < length; i++) {
    out[i] = r.nextInt(256);
  }
  return out;
}

/// Clave nueva de 32 bytes para la base de datos.
Uint8List newDatabaseKey([Random? random]) => randomBytes(dbKeyLength, random);

/// Compara dos secretos de texto en tiempo constante (para el mismo largo).
bool sameSecret(String a, String b) =>
    constantTimeBytesEquality.equals(utf8.encode(a), utf8.encode(b));

/// Borra (con ceros) una lista de bytes que ya no se necesita.
void wipe(List<int>? bytes) {
  if (bytes == null) return;
  try {
    bytes.fillRange(0, bytes.length, 0);
  } on UnsupportedError {
    // Listas inmodificables: no hay nada que hacer.
  }
}

/// Parámetros de Argon2id. Se guardan junto a cada llave envuelta, así que se
/// pueden subir en el futuro sin romper lo ya guardado.
class KdfParams {
  const KdfParams({
    required this.memoryKiB,
    required this.iterations,
    required this.parallelism,
  });

  /// Memoria en KiB (bloques de 1 KiB).
  final int memoryKiB;

  /// Pasadas sobre la memoria (t).
  final int iterations;

  /// Carriles (p).
  final int parallelism;

  /// Parámetros de Remi: 64 MiB, 3 pasadas, 4 carriles (la segunda opción
  /// recomendada por el RFC 9106).
  ///
  /// Medido el 12/12/2026 en la PC (AMD Ryzen 5 3400G, 4 núcleos, Dart 3.14.3,
  /// cryptography 2.9.0 en Dart puro con 4 isolates): mediana de 530 ms
  /// (mín. 495, máx. 553) en 5 derivaciones. Dentro del rango pedido de
  /// 0,3 a 1 s.
  static const standard =
      KdfParams(memoryKiB: 64 * 1024, iterations: 3, parallelism: 4);

  /// Solo para pruebas: casi instantáneo. Nunca usar en la app.
  static const testOnly = KdfParams(memoryKiB: 64, iterations: 1, parallelism: 1);

  /// Límites para no aceptar valores absurdos leídos del disco.
  bool get isSane =>
      parallelism >= 1 &&
      parallelism <= 16 &&
      iterations >= 1 &&
      iterations <= 32 &&
      memoryKiB >= 8 * parallelism &&
      memoryKiB <= 1024 * 1024;

  @override
  bool operator ==(Object other) =>
      other is KdfParams &&
      other.memoryKiB == memoryKiB &&
      other.iterations == iterations &&
      other.parallelism == parallelism;

  @override
  int get hashCode => Object.hash(memoryKiB, iterations, parallelism);

  @override
  String toString() =>
      'Argon2id(m=$memoryKiB KiB, t=$iterations, p=$parallelism)';
}

/// Con qué secreto se envolvió la llave.
enum WrapKind { pin, recovery }

/// La clave de la base cifrada con AES-256-GCM bajo una clave derivada con
/// Argon2id de un secreto (PIN o código de recuperación).
class WrappedKey {
  const WrappedKey({
    required this.kind,
    required this.kdf,
    required this.salt,
    required this.nonce,
    required this.cipherText,
    required this.mac,
  });

  final WrapKind kind;
  final KdfParams kdf;
  final Uint8List salt;
  final Uint8List nonce;
  final Uint8List cipherText;
  final Uint8List mac;

  Map<String, Object> toJson() => {
        'kind': kind.name,
        'kdf': 'argon2id',
        'm': kdf.memoryKiB,
        't': kdf.iterations,
        'p': kdf.parallelism,
        'salt': base64Encode(salt),
        'nonce': base64Encode(nonce),
        'ct': base64Encode(cipherText),
        'mac': base64Encode(mac),
      };

  /// Lee y valida. Lanza [FormatException] si algo no cuadra.
  factory WrappedKey.fromJson(Object? json) {
    if (json is! Map) throw const FormatException('llave envuelta inválida');
    final kindName = json['kind'];
    final kind = WrapKind.values.where((k) => k.name == kindName).firstOrNull;
    if (kind == null || json['kdf'] != 'argon2id') {
      throw const FormatException('tipo de llave desconocido');
    }
    final m = json['m'], t = json['t'], p = json['p'];
    if (m is! int || t is! int || p is! int) {
      throw const FormatException('parámetros inválidos');
    }
    final kdf = KdfParams(memoryKiB: m, iterations: t, parallelism: p);
    if (!kdf.isSane) throw const FormatException('parámetros fuera de rango');
    Uint8List bytes(String name, int length) {
      final v = json[name];
      if (v is! String) throw FormatException('falta $name');
      final b = base64Decode(v);
      if (b.length != length) throw FormatException('$name con largo inválido');
      return b;
    }

    return WrappedKey(
      kind: kind,
      kdf: kdf,
      salt: bytes('salt', _saltLength),
      nonce: bytes('nonce', _nonceLength),
      cipherText: bytes('ct', dbKeyLength),
      mac: bytes('mac', _macLength),
    );
  }
}

/// Envuelve y desenvuelve la clave de la base.
class KeyWrapper {
  KeyWrapper({Random? random}) : _random = random ?? Random.secure();

  final Random _random;
  static final _aes = AesGcm.with256bits();

  /// Cifra [key] con una clave derivada de [secret] (sal y nonce nuevos).
  Future<WrappedKey> wrap({
    required List<int> key,
    required String secret,
    required WrapKind kind,
    required KdfParams kdf,
  }) async {
    if (key.length != dbKeyLength) {
      throw ArgumentError('la clave debe tener $dbKeyLength bytes');
    }
    final salt = randomBytes(_saltLength, _random);
    final nonce = randomBytes(_nonceLength, _random);
    final kek = await _derive(secret, salt, kind, kdf);
    try {
      final box = await _aes.encrypt(
        key,
        secretKey: SecretKeyData(kek),
        nonce: nonce,
        aad: _aad(kind),
      );
      return WrappedKey(
        kind: kind,
        kdf: kdf,
        salt: salt,
        nonce: nonce,
        cipherText: Uint8List.fromList(box.cipherText),
        mac: Uint8List.fromList(box.mac.bytes),
      );
    } finally {
      wipe(kek);
    }
  }

  /// Devuelve la clave, o `null` si [secret] no es el correcto (o si los datos
  /// fueron alterados: la etiqueta GCM no coincide).
  Future<Uint8List?> unwrap({
    required WrappedKey wrapped,
    required String secret,
  }) async {
    final kek = await _derive(secret, wrapped.salt, wrapped.kind, wrapped.kdf);
    try {
      final clear = await _aes.decrypt(
        SecretBox(wrapped.cipherText,
            nonce: wrapped.nonce, mac: Mac(wrapped.mac)),
        secretKey: SecretKeyData(kek),
        aad: _aad(wrapped.kind),
      );
      if (clear.length != dbKeyLength) return null;
      final out = Uint8List.fromList(clear);
      wipe(clear);
      return out;
    } on SecretBoxAuthenticationError {
      return null;
    } finally {
      wipe(kek);
    }
  }

  static Future<Uint8List> _derive(
    String secret,
    List<int> salt,
    WrapKind kind,
    KdfParams kdf,
  ) async {
    final argon = Argon2id(
      parallelism: kdf.parallelism,
      memory: kdf.memoryKiB,
      iterations: kdf.iterations,
      hashLength: 32,
    );
    final password = utf8.encode(secret);
    try {
      final derived = await argon.deriveKey(
        secretKey: SecretKeyData(password),
        nonce: salt,
        associatedData: _aad(kind),
      );
      return Uint8List.fromList(await derived.extractBytes());
    } finally {
      wipe(password);
    }
  }

  /// Separa los usos: una llave del PIN no se confunde con la de recuperación.
  static List<int> _aad(WrapKind kind) => utf8.encode('remi/llave/v1/${kind.name}');
}
