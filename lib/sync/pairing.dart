// Emparejamiento: par de claves X25519 del dispositivo, contenido del QR y
// dispositivos emparejados.
//
// La clave privada vive solo en SecureStore (Keystore en Android, DPAPI en
// Windows) y nunca sale del dispositivo. Nada de esto se registra en logs.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:cryptography/helpers.dart' show constantTimeBytesEquality;

import '../security/key_crypto.dart' show randomBytes, wipe;
import '../security/secure_store.dart';
import 'private_address.dart';
import 'sync_errors.dart';

/// Diffie-Hellman X25519. Rechaza claves de orden bajo (resultado todo en ceros).
Future<Uint8List> x25519Shared(SimpleKeyPair mine, List<int> remotePublic) async {
  if (remotePublic.length != 32) {
    throw const SyncException(SyncErrorCode.handshakeFailed);
  }
  final secret = await X25519().sharedSecretKey(
    keyPair: mine,
    remotePublicKey: SimplePublicKey(remotePublic, type: KeyPairType.x25519),
  );
  final bytes = Uint8List.fromList(await secret.extractBytes());
  var nonZero = 0;
  for (final b in bytes) {
    nonZero |= b;
  }
  if (nonZero == 0) throw const SyncException(SyncErrorCode.handshakeFailed);
  return bytes;
}

/// Par X25519 efímero a partir de bytes aleatorios.
Future<SimpleKeyPair> newEphemeralKeyPair([Random? random]) =>
    X25519().newKeyPairFromSeed(randomBytes(32, random));

/// Par de claves X25519 estático de este dispositivo.
class DeviceKeys {
  DeviceKeys._(this._keyPair, this.publicKey);

  final SimpleKeyPair _keyPair;

  /// Clave pública (32 bytes). Es la que se guarda en `devices.publicKey`.
  final Uint8List publicKey;

  /// Nombre con el que se guarda la semilla privada en [SecureStore].
  static const storageKey = 'sync.x25519.seed';

  /// Lee el par guardado o crea uno nuevo con [Random.secure].
  ///
  /// La semilla privada no se guarda sola: va cifrada con AES-256-GCM bajo una
  /// clave HKDF-SHA256([wrapKey], 'remi/sync-seed'), donde [wrapKey] es la clave
  /// de la base de datos (que solo existe con el PIN). Así, quien lea el
  /// almacén seguro sin el PIN no puede suplantar a este dispositivo. Si lo
  /// guardado no se puede abrir (otra clave, dañado, o el formato viejo sin
  /// envolver) se crea un par nuevo sin lanzar: habrá que emparejar de nuevo.
  static Future<DeviceKeys> loadOrCreate(
    SecureStore store, {
    required List<int> wrapKey,
    Random? random,
  }) async {
    final kek = await _seedKey(wrapKey);
    final saved = await store.read(storageKey);
    if (saved != null) {
      try {
        final raw = base64Decode(saved);
        if (raw.length == _wrappedLength) {
          final clear = await _seedAes.decrypt(
            SecretBox(
              raw.sublist(12, 44),
              nonce: raw.sublist(0, 12),
              mac: Mac(raw.sublist(44)),
            ),
            secretKey: kek,
            aad: _seedAad,
          );
          if (clear.length == 32) return await fromSeed(clear);
        }
      } on FormatException {
        // Dañado: se genera uno nuevo.
      } on SecretBoxAuthenticationError {
        // Otra clave o alterado: se genera uno nuevo.
      }
    }
    final seed = randomBytes(32, random);
    final nonce = randomBytes(12, random);
    final box = await _seedAes.encrypt(seed, secretKey: kek, nonce: nonce, aad: _seedAad);
    final keys = await fromSeed(seed);
    await store.write(storageKey, base64Encode([...nonce, ...box.cipherText, ...box.mac.bytes]));
    wipe(seed);
    return keys;
  }

  static const int _wrappedLength = 12 + 32 + 16;
  static final AesGcm _seedAes = AesGcm.with256bits();
  static final List<int> _seedAad = utf8.encode('remi/sync-seed/v1');

  static Future<SecretKey> _seedKey(List<int> wrapKey) async {
    final out = await Hkdf(hmac: Hmac.sha256(), outputLength: 32).deriveKey(
      secretKey: SecretKey(wrapKey),
      info: utf8.encode('remi/sync-seed'),
    );
    return SecretKeyData(await out.extractBytes());
  }
  /// Para pruebas con vectores conocidos.
  static Future<DeviceKeys> fromSeed(List<int> seed) async {
    final pair = await X25519().newKeyPairFromSeed(seed);
    final pub = await pair.extractPublicKey();
    return DeviceKeys._(pair, Uint8List.fromList(pub.bytes));
  }

  /// Secreto compartido con [remotePublic] (la clave privada no sale de aquí).
  Future<Uint8List> dh(List<int> remotePublic) => x25519Shared(_keyPair, remotePublic);

  String get publicKeyBase64 => base64Encode(publicKey);

  /// Borra la clave de este dispositivo (los emparejamientos dejan de valer).
  static Future<void> forget(SecureStore store) => store.delete(storageKey);
}

/// Identidad de este dispositivo (la fila `isThisDevice` de `devices`).
class DeviceIdentity {
  const DeviceIdentity({required this.id, required this.name, required this.platform});
  final String id;
  final String name;

  /// "android" o "windows".
  final String platform;
}

/// Un dispositivo emparejado (fila de `devices` que no es este).
class PairedDevice {
  PairedDevice({
    required this.id,
    required this.name,
    required this.platform,
    required List<int> publicKey,
    required this.pairedAt,
    this.lastSyncAt,
  }) : publicKey = Uint8List.fromList(publicKey);

  final String id;
  final String name;
  final String platform;
  final Uint8List publicKey;
  final DateTime pairedAt;
  final DateTime? lastSyncAt;

  PairedDevice withLastSync(DateTime at) => PairedDevice(
        id: id,
        name: name,
        platform: platform,
        publicKey: publicKey,
        pairedAt: pairedAt,
        lastSyncAt: at,
      );

  @override
  String toString() => 'PairedDevice($id)';
}

/// Lo que se muestra en el QR de la PC. Contiene un secreto de un solo uso:
/// quien ve el QR puede emparejarse, así que vence en 2 minutos y se usa una vez.
class PairingOffer {
  PairingOffer({
    required this.deviceId,
    required this.deviceName,
    required List<int> publicKey,
    required List<int> secret,
    required List<String> addresses,
    required this.port,
    required this.expiresAt,
  })  : publicKey = Uint8List.fromList(publicKey),
        secret = Uint8List.fromList(secret),
        addresses = List.unmodifiable(addresses);

  static const int version = 1;
  static const Duration lifetime = Duration(minutes: 2);
  static const int secretLength = 16;

  /// Tamaño máximo aceptado de la cadena del QR.
  static const int maxQrLength = 1024;

  final String deviceId;
  final String deviceName;
  final Uint8List publicKey;
  final Uint8List secret;

  /// Direcciones IP privadas de la PC (texto).
  final List<String> addresses;
  final int port;
  final DateTime expiresAt;

  /// Oferta nueva con secreto aleatorio.
  factory PairingOffer.create({
    required DeviceIdentity identity,
    required List<int> publicKey,
    required List<String> addresses,
    required int port,
    DateTime? now,
    Random? random,
  }) =>
      PairingOffer(
        deviceId: identity.id,
        deviceName: identity.name,
        publicKey: publicKey,
        secret: randomBytes(secretLength, random),
        addresses: addresses,
        port: port,
        expiresAt: (now ?? DateTime.now()).add(lifetime),
      );

  bool isExpired([DateTime? now]) => !(now ?? DateTime.now()).isBefore(expiresAt);

  /// Cadena para el QR (JSON compacto, `v:1`).
  String toQrString() => jsonEncode({
        'v': version,
        'id': deviceId,
        'n': deviceName,
        'pub': base64Encode(publicKey),
        'sec': base64Encode(secret),
        'a': addresses,
        'p': port,
        'exp': expiresAt.toUtc().millisecondsSinceEpoch,
      });

  /// Lee y valida lo que escaneó la cámara (no es de confianza). Lanza
  /// [SyncException] (`offerInvalid` u `offerExpired`). Las direcciones que no
  /// son de red privada se descartan; si no queda ninguna, es inválido.
  factory PairingOffer.fromQrString(String qr, {DateTime? now, bool allowLoopback = false}) {
    const invalid = SyncException(SyncErrorCode.offerInvalid);
    if (qr.length > maxQrLength) throw invalid;
    final Object? json;
    try {
      json = jsonDecode(qr);
    } on FormatException {
      throw invalid;
    }
    if (json is! Map || json['v'] != version) throw invalid;
    final id = json['id'], name = json['n'], pubB64 = json['pub'], secB64 = json['sec'];
    final addrs = json['a'], port = json['p'], exp = json['exp'];
    if (id is! String || id.isEmpty || id.length > 64) throw invalid;
    if (name is! String || name.length > 64) throw invalid;
    if (pubB64 is! String || secB64 is! String) throw invalid;
    if (addrs is! List || addrs.isEmpty || addrs.length > 8) throw invalid;
    if (port is! int || port < 1 || port > 65535) throw invalid;
    if (exp is! int) throw invalid;
    final Uint8List pub, sec;
    try {
      pub = base64Decode(pubB64);
      sec = base64Decode(secB64);
    } on FormatException {
      throw invalid;
    }
    if (pub.length != 32 || sec.length != secretLength) throw invalid;
    final good = <String>[];
    for (final a in addrs) {
      if (a is! String) throw invalid;
      final parsed = InternetAddress.tryParse(a);
      if (parsed != null && isPrivateAddress(parsed, allowLoopback: allowLoopback)) good.add(a);
    }
    if (good.isEmpty) throw invalid;
    final offer = PairingOffer(
      deviceId: id,
      deviceName: name,
      publicKey: pub,
      secret: sec,
      addresses: good,
      port: port,
      expiresAt: DateTime.fromMillisecondsSinceEpoch(exp, isUtc: true),
    );
    // Un poco de tolerancia por relojes distintos; el servidor es quien manda.
    if (offer.isExpired((now ?? DateTime.now()).subtract(const Duration(seconds: 30)))) {
      throw const SyncException(SyncErrorCode.offerExpired);
    }
    return offer;
  }

  /// Sin el secreto ni la clave: no debe terminar en registros.
  @override
  String toString() => 'PairingOffer($deviceId)';
}

/// Estado del emparejamiento activo en el lado que muestra el QR: la oferta,
/// un solo uso y un tope de intentos fallidos.
class PairingSession {
  PairingSession(this.offer);

  static const int maxFailedAttempts = 5;

  final PairingOffer offer;
  bool _used = false;
  bool _cancelled = false;
  int _failures = 0;

  bool isActive([DateTime? now]) =>
      !_used && !_cancelled && _failures < maxFailedAttempts && !offer.isExpired(now);

  /// El secreto, solo mientras la sesión sirva.
  Uint8List? secretIfActive([DateTime? now]) => isActive(now) ? offer.secret : null;

  void recordFailure() => _failures++;

  /// Marca la oferta como usada (un solo uso, aunque después se rechace).
  void consume() => _used = true;

  void cancel() => _cancelled = true;
}

/// Compara una clave pública con una lista sin cortar en el primer acierto.
bool publicKeyIn(Uint8List key, Iterable<PairedDevice> devices) {
  var found = false;
  for (final d in devices) {
    if (constantTimeBytesEquality.equals(key, d.publicKey)) found = true;
  }
  return found;
}

