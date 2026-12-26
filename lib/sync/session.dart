// Intercambio de cambios dentro de un canal cifrado ya establecido (versión 2).
//
//   cliente: vector (pv:2) ->         <- servidor: vector (pv:2)
//   cliente: ids de fotos ->          <- servidor: ids de fotos
//   cliente: filas (lotes) ->         <- servidor: filas (lotes)
//   cliente aplica lo recibido, manda ack; el servidor aplica lo del cliente y
//   responde done. Cada lado aplica una sola vez, en una transacción
//   (`SyncStore.applyRows`), solo después de recibir todo: si algo falla a
//   mitad, ese lado no guarda nada.
//
// Las fotos son inmutables y pesadas: cada lado dice cuáles tiene y el otro
// manda solo las que faltan, de a una por mensaje y como máximo
// [kMaxPhotosPerSession] por vez. Las que no entran van en la siguiente
// sincronización ([SessionResult.pendingPhotos]); así la memoria tiene tope y
// nunca queda una sincronización imposible de terminar.
//
// La versión 1 no manda `pv`: se corta antes de mandar o guardar nada.
//
// Aplicar es idempotente, así que si se corta justo entre los dos "aplicar", la
// próxima sincronización lo termina de unir.
library;

import 'dart:convert';

import '../data/sync_store.dart';
import 'protocol.dart';
import 'sync_errors.dart';

/// Versión del intercambio. Los dos equipos deben tener la misma.
const int kSyncProtocolVersion = 2;

/// Lotes de filas de este tamaño aproximado (caracteres de JSON).
const int kRowBatchBytes = 256 * 1024;
const int kMaxRowsPerMessage = 2000;
const int kMaxRowsPerSession = 200000;
const int kMaxVectorEntries = 1000;

/// Fotos que viajan como máximo en una sincronización, por dirección (unos 86 MB
/// en base64 en el peor caso, dentro de `kMaxSessionBytes`).
const int kMaxPhotosPerSession = 90;

/// Ids de fotos que se aceptan del otro lado.
const int kMaxPhotoIds = 20000;
const int kMaxPhotoIdsPerMessage = 2000;
const int _maxIdLength = 128;

/// Espera mientras el otro lado guarda lo recibido (con fotos tarda más).
const Duration kApplyTimeout = Duration(seconds: 90);

/// Cuántos cambios cambiaron algo en cada lado.
class SessionResult {
  const SessionResult({required this.sent, required this.received, this.pendingPhotos = 0});

  /// Filas que el otro dispositivo aplicó (cambios que le mandamos).
  final int sent;

  /// Filas que se aplicaron aquí (cambios que recibimos).
  final int received;

  /// Fotos (en las dos direcciones) que quedaron para la próxima vez.
  final int pendingPhotos;
}

const SyncException _badMessage = SyncException(SyncErrorCode.protocolError);

/// Primer mensaje de cada lado. El vector ya no se usa (se mandan todas las
/// filas), así que viaja vacío: calcularlo leería todas las fotos.
SyncMessage _greeting() =>
    const SyncMessage(MessageType.vector, {'v': <String, Object?>{}, 'pv': kSyncProtocolVersion});

void _checkGreeting(SyncMessage m) {
  if (m.body['pv'] != kSyncProtocolVersion) {
    throw const SyncException(SyncErrorCode.updateRequired);
  }
  final v = m.body['v'];
  if (v is! Map || v.length > kMaxVectorEntries) throw _badMessage;
}

Future<void> _sendPhotoIds(SecureChannel ch, List<String> ids) async {
  if (ids.length > kMaxPhotoIds) throw const SyncException(SyncErrorCode.tooLarge);
  var start = 0;
  do {
    final end = start + kMaxPhotoIdsPerMessage < ids.length ? start + kMaxPhotoIdsPerMessage : ids.length;
    await ch.send(SyncMessage(MessageType.photos, {'ids': ids.sublist(start, end), 'last': end >= ids.length}));
    start = end;
  } while (start < ids.length);
}

Future<Set<String>> _receivePhotoIds(SecureChannel ch) async {
  final ids = <String>{};
  var count = 0;
  while (true) {
    final m = await _expect(ch, MessageType.photos);
    final list = m.body['ids'];
    final last = m.body['last'];
    if (list is! List || last is! bool || list.length > kMaxPhotoIdsPerMessage) throw _badMessage;
    // Un mensaje vacío que no sea el último no tiene sentido (y no terminaría).
    if (list.isEmpty && !last) throw _badMessage;
    count += list.length;
    if (count > kMaxPhotoIds) throw const SyncException(SyncErrorCode.tooLarge);
    for (final id in list) {
      if (id is! String || id.isEmpty || id.length > _maxIdLength) throw _badMessage;
      ids.add(id);
    }
    if (last) return ids;
  }
}

/// Junta filas en lotes y los manda.
class _RowSender {
  _RowSender(this._ch);
  final SecureChannel _ch;
  var _batch = <Object?>[];
  var _size = 0;

  Future<void> add(SyncRow r) async {
    final json = r.toJson();
    // Una foto no se codifica dos veces solo para medirla.
    final data = r.kind == SyncKind.attachment ? r.fields['data'] : null;
    final len = data is String ? data.length + 1024 : jsonEncode(json).length;
    if (_batch.isNotEmpty && (_size + len > kRowBatchBytes || _batch.length >= kMaxRowsPerMessage)) {
      await _flush(false);
    }
    _batch.add(json);
    _size += len;
  }

  Future<void> finish() => _flush(true);

  Future<void> _flush(bool last) async {
    await _ch.send(SyncMessage(MessageType.rows, {'rows': _batch, 'last': last}));
    _batch = <Object?>[];
    _size = 0;
  }
}

/// Las fotos de [mine] que el otro lado ([theirs]) no tiene, hasta el tope.
List<String> _photosToSend(List<String> mine, Set<String> theirs) {
  final missing = [for (final id in mine) if (!theirs.contains(id)) id];
  return missing.length > kMaxPhotosPerSession ? missing.sublist(0, kMaxPhotosPerSession) : missing;
}

/// Cuántas quedan sin mandar en las dos direcciones.
int _pending(List<String> mine, Set<String> theirs) {
  final mineSet = mine.toSet();
  var out = 0, into = 0;
  for (final id in mine) {
    if (!theirs.contains(id)) out++;
  }
  for (final id in theirs) {
    if (!mineSet.contains(id)) into++;
  }
  int over(int n) => n > kMaxPhotosPerSession ? n - kMaxPhotosPerSession : 0;
  return over(out) + over(into);
}

Future<void> _sendRows(SecureChannel ch, SyncStore store, List<String> photos) async {
  final sender = _RowSender(ch);
  for (final r in await store.rowsWithoutPhotos()) {
    await sender.add(r);
  }
  // De a una: nunca están todas las fotos en memoria.
  for (final id in photos) {
    for (final r in await store.photoRows([id])) {
      await sender.add(r);
    }
  }
  await sender.finish();
}

Future<List<SyncRow>> _receiveRows(SecureChannel ch) async {
  final rows = <SyncRow>[];
  var photos = 0;
  while (true) {
    final m = await _expect(ch, MessageType.rows);
    final list = m.body['rows'];
    final last = m.body['last'];
    if (list is! List || last is! bool || list.length > kMaxRowsPerMessage) {
      throw _badMessage;
    }
    if (rows.length + list.length > kMaxRowsPerSession) {
      throw const SyncException(SyncErrorCode.tooLarge);
    }
    try {
      for (final item in list) {
        final row = SyncRow.fromJson(item);
        final data = row.kind == SyncKind.attachment ? row.fields['data'] : null;
        if (data is String && data.isNotEmpty && ++photos > kMaxPhotosPerSession) {
          throw const SyncException(SyncErrorCode.tooLarge);
        }
        rows.add(row);
      }
    } on FormatException {
      throw _badMessage;
    }
    if (last) return rows;
  }
}

Future<SyncMessage> _expect(SecureChannel ch, String type, {Duration timeout = kMessageTimeout}) async {
  final m = await ch.receive(timeout: timeout);
  if (m.type == MessageType.error) {
    throw SyncException(
        m.body['code'] == 'version' ? SyncErrorCode.updateRequired : SyncErrorCode.failed);
  }
  if (m.type != type) throw _badMessage;
  return m;
}

int _count(SyncMessage m) {
  final n = m.body['applied'];
  if (n is! int || n < 0) throw _badMessage;
  return n;
}

/// Sincroniza como quien se conectó.
Future<SessionResult> runSyncAsClient(SecureChannel ch, SyncStore store) async {
  await ch.send(_greeting());
  _checkGreeting(await _expect(ch, MessageType.vector));
  final mine = await store.photoIds();
  await _sendPhotoIds(ch, mine);
  final theirs = await _receivePhotoIds(ch);
  await _sendRows(ch, store, _photosToSend(mine, theirs));
  final incoming = await _receiveRows(ch);
  final applied = await store.applyRows(incoming);
  await ch.send(SyncMessage(MessageType.ack, {'applied': applied.applied}));
  final done = await _expect(ch, MessageType.done, timeout: kApplyTimeout);
  return SessionResult(
      sent: _count(done), received: applied.applied, pendingPhotos: _pending(mine, theirs));
}

/// Sincroniza como quien recibió la conexión.
Future<SessionResult> runSyncAsServer(SecureChannel ch, SyncStore store) async {
  final hello = await _expect(ch, MessageType.vector);
  try {
    _checkGreeting(hello);
  } on SyncException catch (e) {
    if (e.code == SyncErrorCode.updateRequired) {
      // Para que el otro lado corte enseguida (una versión 1 muestra un error general).
      await ch.send(const SyncMessage(MessageType.error, {'code': 'version'}));
    }
    rethrow;
  }
  await ch.send(_greeting());
  final theirs = await _receivePhotoIds(ch);
  final mine = await store.photoIds();
  await _sendPhotoIds(ch, mine);
  final incoming = await _receiveRows(ch);
  await _sendRows(ch, store, _photosToSend(mine, theirs));
  final ack = await _expect(ch, MessageType.ack, timeout: kApplyTimeout);
  final clientApplied = _count(ack);
  final applied = await store.applyRows(incoming);
  await ch.send(SyncMessage(MessageType.done, {'applied': applied.applied}));
  return SessionResult(
      sent: clientApplied, received: applied.applied, pendingPhotos: _pending(mine, theirs));
}
