// Ayudas de las pruebas de sincronización.
import 'dart:async';
import 'dart:typed_data';

import 'package:remi/sync/network.dart';
import 'package:remi/sync/protocol.dart';
import 'package:remi/sync/sync_errors.dart';

/// Transporte en memoria: dos extremos conectados. `onWrite` deja alterar o
/// duplicar lo que se manda; `sent` guarda lo escrito.
class MemoryTransport implements FrameTransport {
  MemoryTransport._(this._inbox, this._outbox);

  final _Queue _inbox;
  final _Queue _outbox;
  final List<Uint8List> sent = [];

  /// Si no es nulo, decide qué se entrega (puede devolver 0, 1 o más mensajes).
  List<Uint8List> Function(Uint8List frame)? onWrite;

  static (MemoryTransport, MemoryTransport) pair() {
    final a = _Queue(), b = _Queue();
    return (MemoryTransport._(a, b), MemoryTransport._(b, a));
  }

  @override
  Future<Uint8List> readFrame({required int maxLength, required Duration timeout}) async {
    final f = await _inbox.next(timeout);
    if (f.length > maxLength) throw const SyncException(SyncErrorCode.tooLarge);
    return f;
  }

  @override
  Future<void> writeFrame(Uint8List data) async {
    sent.add(Uint8List.fromList(data));
    final deliver = onWrite == null ? [data] : onWrite!(Uint8List.fromList(data));
    for (final f in deliver) {
      _outbox.add(f);
    }
  }

  @override
  Future<void> close() async {
    _outbox.closed = true;
    _outbox.wake();
  }

  /// Entrega un mensaje cualquiera al otro lado (para repeticiones).
  void inject(Uint8List frame) => _outbox.add(frame);
}

class _Queue {
  final List<Uint8List> items = [];
  Completer<void>? _waiter;
  bool closed = false;

  void add(Uint8List f) {
    items.add(f);
    wake();
  }

  void wake() {
    final w = _waiter;
    _waiter = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  Future<Uint8List> next(Duration timeout) async {
    final clock = Stopwatch()..start();
    while (items.isEmpty) {
      if (closed) throw const SyncException(SyncErrorCode.connectionClosed);
      final left = timeout - clock.elapsed;
      if (left <= Duration.zero) throw const SyncException(SyncErrorCode.timeout);
      final w = _waiter = Completer<void>();
      try {
        await w.future.timeout(left);
      } on TimeoutException {
        throw const SyncException(SyncErrorCode.timeout);
      }
    }
    return items.removeAt(0);
  }
}

/// Descubrimiento falso: no toca la red.
class FakeDiscovery implements SyncDiscovery {
  FakeDiscovery([this.peers = const []]);

  List<PeerAddress> peers;
  int? announcedPort;
  int rotations = 0;

  @override
  Future<void> announce(int port) async => announcedPort = port;

  @override
  Future<void> stopAnnouncing() async => announcedPort = null;

  @override
  Future<void> rotate() async => rotations++;

  @override
  Stream<PeerAddress> discover({Duration timeout = const Duration(seconds: 3)}) =>
      Stream.fromIterable(peers);
}
