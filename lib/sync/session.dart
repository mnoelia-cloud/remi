// Intercambio de cambios dentro de un canal cifrado ya establecido.
//
//   cliente: vector ->            <- servidor: vector
//   cliente: filas (lotes) ->     <- servidor: filas (lotes)
//   cliente aplica lo recibido, manda ack; el servidor aplica lo del cliente y
//   responde done. Cada lado aplica una sola vez, en una transacción
//   (`SyncStore.applyRows`), solo después de recibir todo: si algo falla a
//   mitad, ese lado no guarda nada.
//
// Aplicar es idempotente, así que si se corta justo entre los dos "aplicar", la
// próxima sincronización lo termina de unir.
library;

import 'dart:convert';

import '../data/sync_store.dart';
import 'protocol.dart';
import 'sync_errors.dart';

/// Lotes de filas de este tamaño aproximado (bytes de JSON).
const int kRowBatchBytes = 256 * 1024;
const int kMaxRowsPerMessage = 2000;
const int kMaxRowsPerSession = 200000;
const int kMaxVectorEntries = 1000;

/// Cuántos cambios cambiaron algo en cada lado.
class SessionResult {
  const SessionResult({required this.sent, required this.received});

  /// Filas que el otro dispositivo aplicó (cambios que le mandamos).
  final int sent;

  /// Filas que se aplicaron aquí (cambios que recibimos).
  final int received;
}

Map<String, int> _readVector(SyncMessage m) {
  if (m.type != MessageType.vector) throw const SyncException(SyncErrorCode.protocolError);
  final v = m.body['v'];
  if (v is! Map || v.length > kMaxVectorEntries) throw const SyncException(SyncErrorCode.protocolError);
  final out = <String, int>{};
  for (final e in v.entries) {
    final k = e.key, s = e.value;
    if (k is! String || k.length > 128 || s is! int || s < 0) {
      throw const SyncException(SyncErrorCode.protocolError);
    }
    out[k] = s;
  }
  return out;
}

Future<void> _sendRows(SecureChannel ch, List<SyncRow> rows) async {
  var batch = <Object?>[];
  var size = 0;
  Future<void> flush(bool last) async {
    await ch.send(SyncMessage(MessageType.rows, {'rows': batch, 'last': last}));
    batch = <Object?>[];
    size = 0;
  }

  for (final r in rows) {
    final json = r.toJson();
    final len = jsonEncode(json).length;
    if (batch.isNotEmpty && (size + len > kRowBatchBytes || batch.length >= kMaxRowsPerMessage)) {
      await flush(false);
    }
    batch.add(json);
    size += len;
  }
  await flush(true);
}

Future<List<SyncRow>> _receiveRows(SecureChannel ch) async {
  final rows = <SyncRow>[];
  while (true) {
    final m = await _expect(ch, MessageType.rows);
    final list = m.body['rows'];
    final last = m.body['last'];
    if (list is! List || last is! bool || list.length > kMaxRowsPerMessage) {
      throw const SyncException(SyncErrorCode.protocolError);
    }
    if (rows.length + list.length > kMaxRowsPerSession) {
      throw const SyncException(SyncErrorCode.tooLarge);
    }
    try {
      for (final item in list) {
        rows.add(SyncRow.fromJson(item));
      }
    } on FormatException {
      throw const SyncException(SyncErrorCode.protocolError);
    }
    if (last) return rows;
  }
}

Future<SyncMessage> _expect(SecureChannel ch, String type) async {
  final m = await ch.receive();
  if (m.type == MessageType.error) throw const SyncException(SyncErrorCode.failed);
  if (m.type != type) throw const SyncException(SyncErrorCode.protocolError);
  return m;
}

int _count(SyncMessage m) {
  final n = m.body['applied'];
  if (n is! int || n < 0) throw const SyncException(SyncErrorCode.protocolError);
  return n;
}

/// Sincroniza como quien se conectó.
Future<SessionResult> runSyncAsClient(SecureChannel ch, SyncStore store) async {
  await ch.send(SyncMessage(MessageType.vector, {'v': await store.versionVector()}));
  final peerVector = _readVector(await _expect(ch, MessageType.vector));
  await _sendRows(ch, await store.rowsNewerThan(peerVector));
  final incoming = await _receiveRows(ch);
  final applied = await store.applyRows(incoming);
  await ch.send(SyncMessage(MessageType.ack, {'applied': applied.applied}));
  final done = await _expect(ch, MessageType.done);
  return SessionResult(sent: _count(done), received: applied.applied);
}

/// Sincroniza como quien recibió la conexión.
Future<SessionResult> runSyncAsServer(SecureChannel ch, SyncStore store) async {
  final clientVector = _readVector(await _expect(ch, MessageType.vector));
  await ch.send(SyncMessage(MessageType.vector, {'v': await store.versionVector()}));
  final incoming = await _receiveRows(ch);
  await _sendRows(ch, await store.rowsNewerThan(clientVector));
  final ack = await _expect(ch, MessageType.ack);
  final clientApplied = _count(ack);
  final applied = await store.applyRows(incoming);
  await ch.send(SyncMessage(MessageType.done, {'applied': applied.applied}));
  return SessionResult(sent: clientApplied, received: applied.applied);
}
