// Protocolo de sincronización: apretón de manos, canal cifrado y mensajes.
//
// Apretón de manos (X25519 + HKDF-SHA256, estilo Noise con claves estáticas):
//
//   cliente -> servidor  "RMS1" | modo | EI | nonceI | AES-GCM_k1(SI)
//   servidor -> cliente  ER | nonceR | AES-GCM_kR2I(vacío, contador 0)
//
// EI/ER efímeras, SI/SR estáticas. El cliente conoce SR de antemano (viene del
// QR o de lo emparejado). k1 sale de HKDF(DH(EI,SR) || secreto del QR): sin el
// secreto, en modo emparejar, el servidor no puede abrir el primer mensaje y
// corta sin responder. La sesión sale de HKDF(ee || es || se || ss || secreto)
// con sal = hash de todo el intercambio, y da dos claves AES-256 (una por
// dirección) más 4 bytes para el código de confirmación. Cada mensaje del canal
// usa AES-256-GCM con nonce = dirección + contador (los dos lados llevan la
// cuenta): un mensaje repetido, alterado, reordenado o perdido no se descifra.
//
// Nada de lo que pasa por aquí se registra.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../security/key_crypto.dart' show randomBytes, wipe;
import 'pairing.dart';
import 'sync_errors.dart';

/// Tamaño máximo de un mensaje (sin cifrar). Los lotes de filas se parten antes.
const int kMaxMessageBytes = 2 * 1024 * 1024;

/// Tope de bytes que se aceptan por sesión (por dirección): las filas más hasta
/// `kMaxPhotosPerSession` fotos.
const int kMaxSessionBytes = 128 * 1024 * 1024;

/// Tiempo máximo del apretón de manos y de cada mensaje.
const Duration kHandshakeTimeout = Duration(seconds: 10);
const Duration kMessageTimeout = Duration(seconds: 20);

const int _tagLength = 16;
const List<int> _magic = [0x52, 0x4d, 0x53, 0x31]; // "RMS1"
const int _modeSync = 1;
const int _modePair = 2;
const int _headerLength = 4 + 1 + 32 + 16;
const int _msg1Length = _headerLength + 32 + _tagLength;
const int _msg2Length = 32 + 16 + _tagLength;

final AesGcm _aes = AesGcm.with256bits();
final Hkdf _hkdf32 = Hkdf(hmac: Hmac.sha256(), outputLength: 32);

/// Transporte de mensajes con largo (un mensaje por llamada). Lo implementa
/// `SocketTransport`; las pruebas usan uno en memoria.
abstract interface class FrameTransport {
  Future<Uint8List> readFrame({required int maxLength, required Duration timeout});
  Future<void> writeFrame(Uint8List data);
  Future<void> close();
}

/// Tipos de mensaje del canal.
abstract final class MessageType {
  static const hello = 'hello';
  static const confirm = 'confirm';
  static const vector = 'vector';
  static const photos = 'photos';
  static const rows = 'rows';
  static const ack = 'ack';
  static const done = 'done';
  static const error = 'error';
}

/// Un mensaje del canal: tipo y cuerpo JSON.
class SyncMessage {
  const SyncMessage(this.type, [this.body = const {}]);

  final String type;
  final Map<String, Object?> body;

  Uint8List encode() => Uint8List.fromList(utf8.encode(jsonEncode({'t': type, 'b': body})));

  /// Lee un mensaje que llegó (no es de confianza). Lanza [SyncException].
  factory SyncMessage.decode(List<int> bytes) {
    const bad = SyncException(SyncErrorCode.protocolError);
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes));
    } on FormatException {
      throw bad;
    }
    if (json is! Map) throw bad;
    final t = json['t'], b = json['b'];
    if (t is! String || t.isEmpty || t.length > 32 || b is! Map) throw bad;
    return SyncMessage(t, Map<String, Object?>.from(b));
  }

  @override
  String toString() => 'SyncMessage($type)';
}

/// Canal cifrado de una sesión. Los dos lados llevan un contador por dirección;
/// el nonce de 12 bytes es `dirección | 0 0 0 | contador (8 bytes)`.
class SecureChannel {
  SecureChannel._(
    this._transport,
    this._sendKey,
    this._recvKey,
    this._sendDir,
    this._recvDir,
  );

  final FrameTransport _transport;
  final SecretKey _sendKey;
  final SecretKey _recvKey;
  final int _sendDir;
  final int _recvDir;
  int _sendCounter = 0;
  int _recvCounter = 0;
  int _receivedBytes = 0;

  static const int _dirInitiatorToResponder = 1;
  static const int _dirResponderToInitiator = 2;

  Uint8List _nonce(int dir, int counter) {
    final n = Uint8List(12);
    n[0] = dir;
    ByteData.sublistView(n).setUint64(4, counter);
    return n;
  }

  List<int> _aad(int dir) => [...utf8.encode('remi/v1/msg'), dir];

  /// Cifra [plain] con el siguiente contador de envío.
  Future<Uint8List> seal(Uint8List plain) async {
    if (plain.length > kMaxMessageBytes) throw const SyncException(SyncErrorCode.tooLarge);
    // El contador se toma y se avanza antes del await: dos envíos a la vez
    // nunca comparten nonce.
    final nonce = _nonce(_sendDir, _sendCounter++);
    final box = await _aes.encrypt(
      plain,
      secretKey: _sendKey,
      nonce: nonce,
      aad: _aad(_sendDir),
    );
    final n = box.cipherText.length;
    return Uint8List(n + box.mac.bytes.length)
      ..setRange(0, n, box.cipherText)
      ..setRange(n, n + box.mac.bytes.length, box.mac.bytes);
  }

  /// Descifra con el siguiente contador de recepción. Cualquier fallo (alterado,
  /// repetido, fuera de orden) lanza [SyncException] y la sesión debe cerrarse.
  Future<Uint8List> open(Uint8List frame) async {
    if (frame.length < _tagLength || frame.length > kMaxMessageBytes + _tagLength) {
      throw const SyncException(SyncErrorCode.tooLarge);
    }
    _receivedBytes += frame.length;
    if (_receivedBytes > kMaxSessionBytes) throw const SyncException(SyncErrorCode.tooLarge);
    final split = frame.length - _tagLength;
    try {
      final clear = await _aes.decrypt(
        SecretBox(
          Uint8List.sublistView(frame, 0, split),
          nonce: _nonce(_recvDir, _recvCounter),
          mac: Mac(Uint8List.sublistView(frame, split)),
        ),
        secretKey: _recvKey,
        aad: _aad(_recvDir),
      );
      _recvCounter++;
      return Uint8List.fromList(clear);
    } on SecretBoxAuthenticationError {
      throw const SyncException(SyncErrorCode.protocolError);
    }
  }

  Future<void> send(SyncMessage message) async =>
      _transport.writeFrame(await seal(message.encode()));

  Future<SyncMessage> receive({Duration timeout = kMessageTimeout}) async {
    final frame = await _transport.readFrame(
      maxLength: kMaxMessageBytes + _tagLength,
      timeout: timeout,
    );
    return SyncMessage.decode(await open(frame));
  }

  Future<void> close() => _transport.close();
}

/// Resultado de un apretón de manos correcto.
class HandshakeResult {
  const HandshakeResult({
    required this.channel,
    required this.code,
    required this.peerPublicKey,
    required this.pairing,
  });

  final SecureChannel channel;

  /// Código de 4 dígitos igual en los dos lados (para confirmar al emparejar).
  final String code;

  /// Clave estática del otro lado.
  final Uint8List peerPublicKey;

  /// `true` si fue un apretón de emparejamiento (con el secreto del QR).
  final bool pairing;
}

Future<Uint8List> _derive(List<int> ikm, List<int> salt, String info, int length) async {
  final out = await Hkdf(hmac: Hmac.sha256(), outputLength: length).deriveKey(
    secretKey: SecretKey(ikm),
    nonce: salt,
    info: utf8.encode(info),
  );
  return Uint8List.fromList(await out.extractBytes());
}

Future<Uint8List> _hs1Key(List<int> es, List<int>? secret, List<int> ei, List<int> sr) async {
  final out = await _hkdf32.deriveKey(
    secretKey: SecretKey([...es, ...?secret]),
    nonce: [...ei, ...sr],
    info: utf8.encode('remi/v1/hs1'),
  );
  return Uint8List.fromList(await out.extractBytes());
}

Future<Uint8List> _transcript(
  List<int> msg1,
  List<int> sr,
  List<int> si,
  List<int> er,
  List<int> nonceR,
) async {
  final h = await Sha256().hash([...utf8.encode('remi/v1/transcript'), ...msg1, ...sr, ...si, ...er, ...nonceR]);
  return Uint8List.fromList(h.bytes);
}

Future<(SecureChannel, String)> _session({
  required FrameTransport transport,
  required bool initiator,
  required List<int> ee,
  required List<int> es,
  required List<int> se,
  required List<int> ss,
  required List<int>? secret,
  required List<int> transcript,
}) async {
  final okm = await _derive([...ee, ...es, ...se, ...ss, ...?secret], transcript, 'remi/v1/session', 68);
  final i2r = SecretKey(okm.sublist(0, 32));
  final r2i = SecretKey(okm.sublist(32, 64));
  final codeNumber = ByteData.sublistView(okm, 64, 68).getUint32(0) % 10000;
  final code = codeNumber.toString().padLeft(4, '0');
  wipe(okm);
  final channel = initiator
      ? SecureChannel._(transport, i2r, r2i, SecureChannel._dirInitiatorToResponder,
          SecureChannel._dirResponderToInitiator)
      : SecureChannel._(transport, r2i, i2r, SecureChannel._dirResponderToInitiator,
          SecureChannel._dirInitiatorToResponder);
  return (channel, code);
}

/// Lado que se conecta. [serverPublic] viene del QR o del dispositivo
/// emparejado; si [pairingSecret] no es nulo, es un emparejamiento.
/// Lanza [SyncException] (handshakeFailed, timeout, etc.).
Future<HandshakeResult> clientHandshake(
  FrameTransport transport, {
  required DeviceKeys keys,
  required List<int> serverPublic,
  List<int>? pairingSecret,
  Random? random,
  Duration timeout = kHandshakeTimeout,
}) async {
  final eph = await newEphemeralKeyPair(random);
  final ei = Uint8List.fromList((await eph.extractPublicKey()).bytes);
  final nonceI = randomBytes(16, random);
  final es = await x25519Shared(eph, serverPublic);
  final header = Uint8List.fromList([..._magic, pairingSecret == null ? _modeSync : _modePair, ...ei, ...nonceI]);
  final k1 = await _hs1Key(es, pairingSecret, ei, serverPublic);
  final box = await _aes.encrypt(keys.publicKey, secretKey: SecretKey(k1), nonce: Uint8List(12), aad: header);
  final msg1 = Uint8List.fromList([...header, ...box.cipherText, ...box.mac.bytes]);
  wipe(k1);
  await transport.writeFrame(msg1);

  final msg2 = await transport.readFrame(maxLength: _msg2Length, timeout: timeout);
  if (msg2.length != _msg2Length) throw const SyncException(SyncErrorCode.handshakeFailed);
  final er = Uint8List.sublistView(msg2, 0, 32);
  final nonceR = Uint8List.sublistView(msg2, 32, 48);
  final frame0 = Uint8List.sublistView(msg2, 48);
  final ee = await x25519Shared(eph, er);
  final se = await keys.dh(er);
  final ss = await keys.dh(serverPublic);
  final transcript = await _transcript(msg1, serverPublic, keys.publicKey, er, nonceR);
  final (channel, code) = await _session(
    transport: transport,
    initiator: true,
    ee: ee,
    es: es,
    se: se,
    ss: ss,
    secret: pairingSecret,
    transcript: transcript,
  );
  try {
    final proof = await channel.open(Uint8List.fromList(frame0));
    if (proof.isNotEmpty) throw const SyncException(SyncErrorCode.handshakeFailed);
  } on SyncException {
    throw const SyncException(SyncErrorCode.handshakeFailed);
  } finally {
    wipe(es);
    wipe(ee);
    wipe(se);
    wipe(ss);
  }
  return HandshakeResult(
    channel: channel,
    code: code,
    peerPublicKey: Uint8List.fromList(serverPublic),
    pairing: pairingSecret != null,
  );
}

/// Lado que recibe. [pairingSecret] es el secreto del QR activo (o `null` si no
/// hay emparejamiento en curso); [isPaired] dice si una clave pública es de un
/// dispositivo emparejado. Si el primer mensaje no se puede abrir, o la clave no
/// está emparejada, lanza [SyncException] sin responder nada.
Future<HandshakeResult> serverHandshake(
  FrameTransport transport, {
  required DeviceKeys keys,
  required bool Function(Uint8List clientPublic) isPaired,
  List<int>? pairingSecret,
  Random? random,
  Duration timeout = kHandshakeTimeout,
}) async {
  const fail = SyncException(SyncErrorCode.handshakeFailed);
  final msg1 = await transport.readFrame(maxLength: _msg1Length, timeout: timeout);
  if (msg1.length != _msg1Length) throw fail;
  for (var i = 0; i < _magic.length; i++) {
    if (msg1[i] != _magic[i]) throw fail;
  }
  final mode = msg1[4];
  if (mode != _modeSync && mode != _modePair) throw fail;
  final pairing = mode == _modePair;
  if (pairing && pairingSecret == null) throw fail;
  final header = Uint8List.sublistView(msg1, 0, _headerLength);
  final ei = Uint8List.sublistView(msg1, 5, 37);
  final es = await keys.dh(ei);
  final k1 = await _hs1Key(es, pairing ? pairingSecret : null, ei, keys.publicKey);
  final Uint8List si;
  try {
    final clear = await _aes.decrypt(
      SecretBox(
        Uint8List.sublistView(msg1, _headerLength, _headerLength + 32),
        nonce: Uint8List(12),
        mac: Mac(Uint8List.sublistView(msg1, _headerLength + 32)),
      ),
      secretKey: SecretKey(k1),
      aad: header,
    );
    si = Uint8List.fromList(clear);
  } on SecretBoxAuthenticationError {
    throw fail;
  } finally {
    wipe(k1);
  }
  if (!pairing && !isPaired(si)) throw fail;

  final eph = await newEphemeralKeyPair(random);
  final er = Uint8List.fromList((await eph.extractPublicKey()).bytes);
  final nonceR = randomBytes(16, random);
  final ee = await x25519Shared(eph, ei);
  final se = await x25519Shared(eph, si);
  final ss = await keys.dh(si);
  final transcript = await _transcript(msg1, keys.publicKey, si, er, nonceR);
  final (channel, code) = await _session(
    transport: transport,
    initiator: false,
    ee: ee,
    es: es,
    se: se,
    ss: ss,
    secret: pairing ? pairingSecret : null,
    transcript: transcript,
  );
  wipe(es);
  wipe(ee);
  wipe(se);
  wipe(ss);
  final proof = await channel.seal(Uint8List(0));
  await transport.writeFrame(Uint8List.fromList([...er, ...nonceR, ...proof]));
  return HandshakeResult(channel: channel, code: code, peerPublicKey: si, pairing: pairing);
}
