// Respaldo cifrado `.remibak`.
//
// Formato (todo en big-endian):
//   "REMIBAK1" (8) | versión (1) | memoria KiB (4) | pasadas (1) | carriles (1)
//   | sal Argon2id (16) | nonce AES-GCM (12) | texto cifrado + etiqueta (16)
// La cabecera completa va como dato autenticado (AAD) de AES-256-GCM: cambiar
// un parámetro la invalida. La clave sale de Argon2id(contraseña, sal). El
// contenido es JSON comprimido con gzip: recordatorios, personas y pagos con sus
// sellos; sin preferencias locales ni claves. Restaurar siempre FUSIONA
// (`applyRows`): nunca pisa lo más nuevo ni borra nada.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../data/sync_store.dart';
import '../security/key_crypto.dart' show KdfParams, randomBytes, wipe;

/// Contraseña mínima.
const int kMinBackupPasswordLength = 10;

const List<int> _magic = [0x52, 0x45, 0x4d, 0x49, 0x42, 0x41, 0x4b, 0x31]; // REMIBAK1
const int _version = 1;
const int _headerLength = 8 + 1 + 4 + 1 + 1 + 16 + 12;
const int _tagLength = 16;
const int _maxPlainBytes = 32 * 1024 * 1024;

/// Tamaño máximo de un .remibak que se acepta (se revisa antes de leerlo).
const int kMaxBackupFileBytes = 64 * 1024 * 1024;

enum BackupErrorCode {
  /// Contraseña de menos de 10 caracteres.
  passwordTooShort,

  /// El archivo no es un respaldo de Remi.
  notABackup,

  /// Versión de respaldo desconocida.
  unsupportedVersion,

  /// Contraseña equivocada o archivo alterado (no se pueden distinguir).
  wrongPasswordOrCorrupt,

  /// El contenido no tiene el formato esperado o es demasiado grande.
  invalidContent,
}

class BackupException implements Exception {
  const BackupException(this.code);
  final BackupErrorCode code;

  String get message => switch (code) {
        BackupErrorCode.passwordTooShort =>
          'La contraseña debe tener al menos $kMinBackupPasswordLength caracteres.',
        BackupErrorCode.notABackup => 'Ese archivo no es un respaldo de Remi.',
        BackupErrorCode.unsupportedVersion => 'Este respaldo es de una versión que esta Remi no conoce.',
        BackupErrorCode.wrongPasswordOrCorrupt =>
          'Contraseña incorrecta o el archivo está dañado. No se cambió nada.',
        BackupErrorCode.invalidContent => 'El respaldo no tiene un contenido válido. No se cambió nada.',
      };

  @override
  String toString() => 'BackupException(${code.name})';
}

/// Resultado de restaurar.
class RestoreReport {
  const RestoreReport({required this.rows, required this.applied});

  /// Filas que traía el respaldo.
  final int rows;

  /// Filas que cambiaron algo aquí (el resto ya estaba igual o más nuevo).
  final int applied;
}

final AesGcm _aes = AesGcm.with256bits();

void _checkPassword(String password) {
  if (password.runes.length < kMinBackupPasswordLength) {
    throw const BackupException(BackupErrorCode.passwordTooShort);
  }
}

Future<Uint8List> _deriveKey(String password, List<int> salt, KdfParams kdf) async {
  final pw = utf8.encode(password);
  try {
    final key = await Argon2id(
      parallelism: kdf.parallelism,
      memory: kdf.memoryKiB,
      iterations: kdf.iterations,
      hashLength: 32,
    ).deriveKey(secretKey: SecretKey(pw), nonce: salt);
    return Uint8List.fromList(await key.extractBytes());
  } finally {
    wipe(pw);
  }
}

/// Crea el contenido del `.remibak`. [kdf] solo se cambia en pruebas.
Future<List<int>> createBackup(
  SyncStore store,
  String password, {
  KdfParams kdf = KdfParams.standard,
  Random? random,
  DateTime? now,
}) async {
  _checkPassword(password);
  final rows = await store.exportAll();
  final json = jsonEncode({
    'v': _version,
    'created': (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch,
    'rows': [for (final r in rows) r.toJson()],
  });
  final plain = gzip.encode(utf8.encode(json));

  final salt = randomBytes(16, random);
  final nonce = randomBytes(12, random);
  final header = BytesBuilder()
    ..add(_magic)
    ..addByte(_version);
  final params = ByteData(6)
    ..setUint32(0, kdf.memoryKiB)
    ..setUint8(4, kdf.iterations)
    ..setUint8(5, kdf.parallelism);
  header
    ..add(params.buffer.asUint8List())
    ..add(salt)
    ..add(nonce);
  final headerBytes = header.toBytes();

  final key = await _deriveKey(password, salt, kdf);
  try {
    final box = await _aes.encrypt(plain, secretKey: SecretKey(key), nonce: nonce, aad: headerBytes);
    return Uint8List.fromList([...headerBytes, ...box.cipherText, ...box.mac.bytes]);
  } finally {
    wipe(key);
  }
}

/// Abre el respaldo y lo FUSIONA con lo que hay. Si la contraseña es mala o el
/// archivo está alterado, lanza [BackupException] y no se toca nada.
/// Solo se aceptan archivos con exactamente los parámetros [kdf] (por defecto
/// KdfParams.standard); [kdf] se cambia solo en pruebas.
Future<RestoreReport> restoreBackup(
  SyncStore store,
  List<int> bytes,
  String password, {
  KdfParams kdf = KdfParams.standard,
}) async {
  _checkPassword(password);
  if (bytes.length > kMaxBackupFileBytes) throw const BackupException(BackupErrorCode.notABackup);
  final data = bytes is Uint8List ? bytes : Uint8List.fromList(bytes);
  if (data.length < _headerLength + _tagLength) {
    throw const BackupException(BackupErrorCode.notABackup);
  }
  for (var i = 0; i < _magic.length; i++) {
    if (data[i] != _magic[i]) throw const BackupException(BackupErrorCode.notABackup);
  }
  if (data[8] != _version) throw const BackupException(BackupErrorCode.unsupportedVersion);
  final bd = ByteData.sublistView(data);
  final fileKdf = KdfParams(memoryKiB: bd.getUint32(9), iterations: data[13], parallelism: data[14]);
  if (fileKdf != kdf) {
    throw const BackupException(BackupErrorCode.notABackup);
  }
  final header = Uint8List.sublistView(data, 0, _headerLength);
  final salt = Uint8List.sublistView(data, 15, 31);
  final nonce = Uint8List.sublistView(data, 31, 43);
  final cipher = Uint8List.sublistView(data, _headerLength, data.length - _tagLength);
  final mac = Uint8List.sublistView(data, data.length - _tagLength);

  final key = await _deriveKey(password, salt, kdf);
  final List<int> compressed;
  try {
    compressed = await _aes.decrypt(
      SecretBox(cipher, nonce: nonce, mac: Mac(mac)),
      secretKey: SecretKey(key),
      aad: header,
    );
  } on SecretBoxAuthenticationError {
    throw const BackupException(BackupErrorCode.wrongPasswordOrCorrupt);
  } finally {
    wipe(key);
  }

  final List<SyncRow> rows;
  try {
    final text = utf8.decode(_gunzipLimited(compressed));
    final json = jsonDecode(text);
    if (json is! Map || json['v'] != _version || json['rows'] is! List) {
      throw const BackupException(BackupErrorCode.invalidContent);
    }
    rows = [for (final r in json['rows'] as List) SyncRow.fromJson(r)];
  } on FormatException {
    throw const BackupException(BackupErrorCode.invalidContent);
  } on ArgumentError {
    throw const BackupException(BackupErrorCode.invalidContent);
  } on IOException {
    throw const BackupException(BackupErrorCode.invalidContent);
  }

  try {
    final result = await store.applyRows(rows);
    return RestoreReport(rows: rows.length, applied: result.applied);
  } on FormatException {
    throw const BackupException(BackupErrorCode.invalidContent);
  }
}

/// Descomprime sin pasar de [_maxPlainBytes] (defensa contra "bombas" gzip).
Uint8List _gunzipLimited(List<int> compressed) {
  final out = BytesBuilder(copy: false);
  var total = 0;
  final inner = _LimitedSink((chunk) {
    total += chunk.length;
    if (total > _maxPlainBytes) throw const BackupException(BackupErrorCode.invalidContent);
    out.add(chunk);
  });
  final conv = gzip.decoder.startChunkedConversion(inner);
  // Se alimenta de a 64 KiB para cortar pronto si se pasa.
  for (var i = 0; i < compressed.length; i += 65536) {
    conv.add(compressed.sublist(i, min(i + 65536, compressed.length)));
  }
  conv.close();
  return out.takeBytes();
}

class _LimitedSink implements Sink<List<int>> {
  _LimitedSink(this._onData);
  final void Function(List<int>) _onData;
  @override
  void add(List<int> data) => _onData(data);
  @override
  void close() {}
}

