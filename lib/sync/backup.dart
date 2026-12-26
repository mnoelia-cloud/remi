// Respaldo cifrado `.remibak`.
//
// Formato (todo en big-endian):
//   "REMIBAK1" (8) | versión (1) | memoria KiB (4) | pasadas (1) | carriles (1)
//   | sal Argon2id (16) | nonce AES-GCM (12) | texto cifrado + etiqueta (16)
// La cabecera completa va como dato autenticado (AAD) de AES-256-GCM: cambiar
// un parámetro la invalida. La clave sale de Argon2id(contraseña, sal). El
// contenido es JSON comprimido con gzip: recordatorios, personas, pagos, tomas y
// fotos con sus sellos; sin preferencias locales ni claves. Restaurar siempre
// FUSIONA (`applyRows`): nunca pisa lo más nuevo ni borra nada.
//
// Versión 2 (fase 5): puede traer tomas y fotos. Se siguen restaurando los de la
// versión 1; una Remi vieja avisa que no conoce la versión 2.
//
// Memoria: las fotos se leen de a una y el JSON se comprime y se lee por trozos,
// sin armar nunca el texto entero.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../data/sync_store.dart';
import '../security/key_crypto.dart' show KdfParams, randomBytes, wipe;

/// Contraseña mínima.
const int kMinBackupPasswordLength = 10;

const List<int> _magic = [0x52, 0x45, 0x4d, 0x49, 0x42, 0x41, 0x4b, 0x31]; // REMIBAK1
const int _version = 2;
const Set<int> _readableVersions = {1, 2};
const int _headerLength = 8 + 1 + 4 + 1 + 1 + 16 + 12;
const int _tagLength = 16;

/// Contenido sin comprimir que se acepta, al crear y al restaurar. Alcanza para
/// unas 170 fotos del tamaño máximo (700 KB), o varios cientos de las normales.
const int kMaxBackupPlainBytes = 160 * 1024 * 1024;

/// Tamaño máximo de un .remibak que se acepta (se revisa antes de leerlo). Deja
/// margen sobre [kMaxBackupPlainBytes]: gzip casi no agranda lo incomprimible,
/// así que todo respaldo que se pudo crear se puede restaurar.
const int kMaxBackupFileBytes = kMaxBackupPlainBytes + 1024 * 1024;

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

  /// Al crear: los datos (sobre todo fotos) no entran en un respaldo.
  tooLarge,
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
        BackupErrorCode.tooLarge =>
          'Hay demasiadas fotos para un solo respaldo. Borra fotos de documentos que ya no '
              'necesites y vuelve a intentarlo. No se creó el archivo.',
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
    final extracted = await key.extractBytes();
    final copy = Uint8List.fromList(extracted);
    wipe(extracted);
    return copy;
  } finally {
    wipe(pw);
  }
}

/// El JSON del respaldo, ya comprimido y listo para pasar al isolate que cifra.
/// Lanza `tooLarge` en cuanto se pasa de [maxPlainBytes]. Corre en el hilo
/// principal porque lee la base, pero entre foto y foto cede el turno.
Future<TransferableTypedData> _compress(SyncStore store, int createdMs, int maxPlainBytes) async {
  final out = <Uint8List>[];
  final zip = gzip.encoder.startChunkedConversion(_CallbackSink(
      (chunk) => out.add(chunk is Uint8List ? chunk : Uint8List.fromList(chunk))));
  var total = 0;
  void write(String text) {
    final bytes = utf8.encode(text);
    total += bytes.length;
    if (total > maxPlainBytes) throw const BackupException(BackupErrorCode.tooLarge);
    zip.add(bytes);
  }

  write('{"v":$_version,"created":$createdMs,"rows":[');
  var first = true;
  void writeRow(SyncRow r) {
    if (!first) write(',');
    first = false;
    write(jsonEncode(r.toJson()));
  }

  for (final r in await store.rowsWithoutPhotos()) {
    writeRow(r);
  }
  for (final id in await store.photoIds()) {
    for (final r in await store.photoRows([id])) {
      writeRow(r);
    }
  }
  write(']}');
  zip.close();
  // Une los trozos de una sola vez, sin una copia intermedia.
  return TransferableTypedData.fromList(out);
}

/// Crea el contenido del `.remibak`. [kdf] y [maxPlainBytes] solo se cambian en
/// pruebas. Si no entraría en lo que [restoreBackup] acepta, falla con
/// [BackupErrorCode.tooLarge].
Future<List<int>> createBackup(
  SyncStore store,
  String password, {
  KdfParams kdf = KdfParams.standard,
  Random? random,
  DateTime? now,
  int maxPlainBytes = kMaxBackupPlainBytes,
}) async {
  _checkPassword(password);
  final plain = await _compress(
      store, (now ?? DateTime.now()).toUtc().millisecondsSinceEpoch, maxPlainBytes);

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
  return _sealInIsolate(plain, password, kdf, header.toBytes(), salt, nonce);
}

// Lo pesado y sin base de datos corre en otro isolate para no congelar la
// pantalla. Estas funciones son de nivel superior a propósito: el cierre que
// viaja al isolate solo captura sus parámetros (nunca el `SyncStore`). La clave
// nace, se usa y se borra dentro del isolate.

Future<Uint8List> _sealInIsolate(TransferableTypedData plain, String password, KdfParams kdf,
        Uint8List header, Uint8List salt, Uint8List nonce) =>
    Isolate.run(() => _seal(plain, password, kdf, header, salt, nonce));

Future<List<SyncRow>> _openInIsolate(TransferableTypedData file, String password, KdfParams kdf,
        int version, int maxPlainBytes) =>
    Isolate.run(() => _open(file, password, kdf, version, maxPlainBytes));

/// El archivo completo: cabecera, texto cifrado y etiqueta.
Future<Uint8List> _seal(TransferableTypedData plain, String password, KdfParams kdf,
    Uint8List header, Uint8List salt, Uint8List nonce) async {
  final key = await _deriveKey(password, salt, kdf);
  try {
    final box = await AesGcm.with256bits().encrypt(plain.materialize().asUint8List(),
        secretKey: SecretKey(key), nonce: nonce, aad: header);
    // Sin listas intermedias: el archivo puede pesar más de 100 MB.
    final end = _headerLength + box.cipherText.length;
    return Uint8List(end + _tagLength)
      ..setRange(0, _headerLength, header)
      ..setRange(_headerLength, end, box.cipherText)
      ..setRange(end, end + _tagLength, box.mac.bytes);
  } finally {
    wipe(key);
  }
}

/// Descifra, descomprime y valida las filas. La cabecera ya se revisó.
Future<List<SyncRow>> _open(TransferableTypedData file, String password, KdfParams kdf,
    int version, int maxPlainBytes) async {
  final data = file.materialize().asUint8List();
  final header = Uint8List.sublistView(data, 0, _headerLength);
  final salt = Uint8List.sublistView(data, 15, 31);
  final nonce = Uint8List.sublistView(data, 31, 43);
  final cipher = Uint8List.sublistView(data, _headerLength, data.length - _tagLength);
  final mac = Uint8List.sublistView(data, data.length - _tagLength);

  final key = await _deriveKey(password, salt, kdf);
  final List<int> compressed;
  try {
    compressed = await AesGcm.with256bits().decrypt(
      SecretBox(cipher, nonce: nonce, mac: Mac(mac)),
      secretKey: SecretKey(key),
      aad: header,
    );
  } on SecretBoxAuthenticationError {
    throw const BackupException(BackupErrorCode.wrongPasswordOrCorrupt);
  } finally {
    wipe(key);
  }

  try {
    final json = _readJson(compressed, maxPlainBytes);
    if (json is! Map || json['v'] != version || json['rows'] is! List) {
      throw const BackupException(BackupErrorCode.invalidContent);
    }
    return [for (final r in json['rows'] as List) SyncRow.fromJson(r)];
  } on FormatException {
    throw const BackupException(BackupErrorCode.invalidContent);
  } on ArgumentError {
    throw const BackupException(BackupErrorCode.invalidContent);
  } on IOException {
    throw const BackupException(BackupErrorCode.invalidContent);
  }
}

/// Abre el respaldo y lo FUSIONA con lo que hay. Si la contraseña es mala o el
/// archivo está alterado, lanza [BackupException] y no se toca nada.
/// Solo se aceptan archivos con exactamente los parámetros [kdf] (por defecto
/// KdfParams.standard); [kdf] y [maxPlainBytes] se cambian solo en pruebas.
Future<RestoreReport> restoreBackup(
  SyncStore store,
  List<int> bytes,
  String password, {
  KdfParams kdf = KdfParams.standard,
  int maxPlainBytes = kMaxBackupPlainBytes,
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
  final version = data[8];
  if (!_readableVersions.contains(version)) {
    throw const BackupException(BackupErrorCode.unsupportedVersion);
  }
  final bd = ByteData.sublistView(data);
  final fileKdf = KdfParams(memoryKiB: bd.getUint32(9), iterations: data[13], parallelism: data[14]);
  if (fileKdf != kdf) {
    throw const BackupException(BackupErrorCode.notABackup);
  }
  final rows = await _openInIsolate(
      TransferableTypedData.fromList([data]), password, kdf, version, maxPlainBytes);

  try {
    final result = await store.applyRows(rows);
    return RestoreReport(rows: rows.length, applied: result.applied);
  } on FormatException {
    throw const BackupException(BackupErrorCode.invalidContent);
  }
}

/// Descomprime y lee el JSON por trozos, sin pasar de [maxPlainBytes] (defensa
/// contra "bombas" gzip).
Object? _readJson(List<int> compressed, int maxPlainBytes) {
  Object? result;
  final parser = const Utf8Decoder().fuse(const JsonDecoder()).startChunkedConversion(
        ChunkedConversionSink<Object?>.withCallback((values) => result = values.single),
      );
  var total = 0;
  final unzip = gzip.decoder.startChunkedConversion(_CallbackSink((chunk) {
    total += chunk.length;
    if (total > maxPlainBytes) throw const BackupException(BackupErrorCode.invalidContent);
    parser.add(chunk);
  }));
  // Se alimenta de a 64 KiB para cortar pronto si se pasa.
  for (var i = 0; i < compressed.length; i += 65536) {
    unzip.add(compressed.sublist(i, min(i + 65536, compressed.length)));
  }
  unzip.close();
  parser.close();
  return result;
}

class _CallbackSink implements Sink<List<int>> {
  _CallbackSink(this._onData);
  final void Function(List<int>) _onData;
  @override
  void add(List<int> data) => _onData(data);
  @override
  void close() {}
}
