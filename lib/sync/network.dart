// Red local: solo direcciones privadas, servidor y cliente TCP, y mDNS.
//
// Nada sale a internet: toda conexión (entrante o saliente) se rechaza si la
// dirección no es de una red privada (`isPrivateAddress`). El anuncio mDNS no
// lleva datos personales: solo un nombre aleatorio que rota.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:multicast_dns/multicast_dns.dart';

import '../security/key_crypto.dart' show randomBytes;
import 'private_address.dart';
import 'protocol.dart';
import 'sync_errors.dart';

export 'private_address.dart' show isPrivateAddress;

/// Puerto preferido del servidor; si está ocupado se usa otro libre.
const int kDefaultSyncPort = 47821;

/// Tiempo máximo de toda una sesión en el servidor (incluye emparejar, donde
/// la persona confirma el código).
const Duration kServerSessionTimeout = Duration(minutes: 3);

/// Tipo de servicio mDNS.
const String kServiceType = '_remi-sync._tcp.local';

/// Direcciones IPv4 privadas de este equipo (para el QR y el anuncio mDNS).
Future<List<InternetAddress>> localPrivateAddresses() async {
  final out = <InternetAddress>[];
  try {
    for (final nic in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
      for (final a in nic.addresses) {
        if (isPrivateAddress(a)) out.add(a);
      }
    }
  } on SocketException {
    // Sin interfaces utilizables: lista vacía.
  }
  return out;
}

// ---------------------------------------------------------------------------
// Transporte sobre un socket

/// [FrameTransport] sobre un [Socket]: cada mensaje va con un largo de 4 bytes
/// (big-endian) delante. El largo se valida contra el máximo antes de leer.
class SocketTransport implements FrameTransport {
  SocketTransport(this._socket) {
    _sub = _socket.listen(
      (data) {
        _buffer.add(data);
        // Contrapresión: si nadie está leyendo, no se acumula la sesión entera
        // (con fotos) en memoria. Con este tope ya hay un mensaje completo.
        if (_buffer.length >= _maxBuffered && !_sub.isPaused) _sub.pause();
        _wake();
      },
      onError: (Object _) {
        _closed = true;
        _wake();
      },
      onDone: () {
        _closed = true;
        _wake();
      },
      cancelOnError: true,
    );
  }

  final Socket _socket;
  late final StreamSubscription<Uint8List> _sub;
  final BytesBuilder _buffer = BytesBuilder(copy: false);
  Completer<void>? _waiting;
  bool _closed = false;

  static const int _maxBuffered = 2 * kMaxMessageBytes;

  /// Largo del mensaje que se está esperando (evita rearmar el búfer en cada trozo).
  int? _expected;

  void _wake() {
    final w = _waiting;
    _waiting = null;
    if (w != null && !w.isCompleted) w.complete();
  }

  Uint8List? _tryExtract(int maxLength) {
    if (_buffer.length < 4) return null;
    final expected = _expected;
    if (expected != null && expected <= maxLength && _buffer.length < 4 + expected) return null;
    final all = _buffer.takeBytes();
    final len = ByteData.sublistView(all).getUint32(0);
    if (len > maxLength) throw const SyncException(SyncErrorCode.tooLarge);
    if (all.length < 4 + len) {
      _buffer.add(all);
      _expected = len;
      return null;
    }
    _expected = null;
    if (all.length > 4 + len) _buffer.add(Uint8List.sublistView(all, 4 + len));
    return Uint8List.fromList(Uint8List.sublistView(all, 4, 4 + len));
  }

  @override
  Future<Uint8List> readFrame({required int maxLength, required Duration timeout}) async {
    final clock = Stopwatch()..start();
    while (true) {
      final frame = _tryExtract(maxLength);
      if (frame != null) return frame;
      if (_sub.isPaused) _sub.resume();
      if (_closed) throw const SyncException(SyncErrorCode.connectionClosed);
      final left = timeout - clock.elapsed;
      if (left <= Duration.zero) throw const SyncException(SyncErrorCode.timeout);
      final w = _waiting = Completer<void>();
      try {
        await w.future.timeout(left);
      } on TimeoutException {
        throw const SyncException(SyncErrorCode.timeout);
      }
    }
  }

  @override
  Future<void> writeFrame(Uint8List data) async {
    if (_closed) throw const SyncException(SyncErrorCode.connectionClosed);
    final header = Uint8List(4);
    ByteData.sublistView(header).setUint32(0, data.length);
    try {
      _socket.add(header);
      _socket.add(data);
      await _socket.flush().timeout(kMessageTimeout);
    } on TimeoutException {
      throw const SyncException(SyncErrorCode.timeout);
    } on SocketException {
      throw const SyncException(SyncErrorCode.connectionClosed);
    } on StateError {
      throw const SyncException(SyncErrorCode.connectionClosed);
    }
  }

  @override
  Future<void> close() async {
    _closed = true;
    _wake();
    await _sub.cancel();
    _socket.destroy();
  }
}

// ---------------------------------------------------------------------------
// Servidor y cliente

typedef ConnectionHandler = Future<void> Function(FrameTransport transport, InternetAddress remote);

/// Recibe conexiones TCP de la red privada, de a una por vez. Lo que hace cada
/// conexión lo decide [onConnection]; el servidor la corta si tarda más de
/// [kServerSessionTimeout] o si el handler falla.
class SyncServer {
  SyncServer({
    required this.onConnection,
    this.onSessionError,
    this.allowLoopback = false,
    this.preferredPort = kDefaultSyncPort,
  });

  final ConnectionHandler onConnection;

  /// Se llama con el código de un fallo de sesión (sin datos).
  final void Function(SyncErrorCode code)? onSessionError;

  /// Solo para pruebas (127.0.0.1).
  final bool allowLoopback;
  final int preferredPort;

  static const Duration _queueWait = Duration(seconds: 2);

  ServerSocket? _server;
  bool _busy = false;
  bool _waiting = false;
  final Set<SocketTransport> _transports = {};
  final Set<Future<void>> _sessions = {};

  bool get isRunning => _server != null;
  int get port => _server!.port;

  Future<void> start({InternetAddress? address}) async {
    if (_server != null) return;
    final host = address ?? InternetAddress.anyIPv4;
    ServerSocket server;
    try {
      server = await ServerSocket.bind(host, preferredPort);
    } on SocketException {
      server = await ServerSocket.bind(host, 0);
    }
    _server = server;
    server.listen(_accept, onError: (Object _) {}, cancelOnError: false);
  }

  void _accept(Socket socket) {
    final remote = socket.remoteAddress;
    if (!isPrivateAddress(remote, allowLoopback: allowLoopback) || _waiting) {
      socket.destroy();
      return;
    }
    socket.setOption(SocketOption.tcpNoDelay, true);
    final transport = SocketTransport(socket);
    _transports.add(transport);
    final session = (() async {
      // Una sesión a la vez: una segunda conexión espera un momento a que la
      // anterior termine (el cliente puede volver a conectar enseguida).
      if (_busy) {
        _waiting = true;
        final deadline = Stopwatch()..start();
        while (_busy && _server != null && deadline.elapsed < _queueWait) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
        _waiting = false;
        if (_busy || _server == null) {
          await transport.close();
          return;
        }
      }
      _busy = true;
      try {
        await onConnection(transport, remote).timeout(kServerSessionTimeout);
      } on SyncException catch (e) {
        onSessionError?.call(e.code);
      } on TimeoutException {
        onSessionError?.call(SyncErrorCode.timeout);
      } catch (_) {
        onSessionError?.call(SyncErrorCode.failed);
      } finally {
        await transport.close();
        _busy = false;
      }
    })();
    _sessions.add(session);
    unawaited(session.whenComplete(() {
      _sessions.remove(session);
      _transports.remove(transport);
    }));
  }

  /// Cierra el servidor y también las conexiones ya aceptadas; espera a que las
  /// sesiones terminen (con un tope).
  Future<void> stop() async {
    final s = _server;
    _server = null;
    await s?.close();
    for (final t in _transports.toList()) {
      await t.close();
    }
    if (_sessions.isNotEmpty) {
      await Future.wait(_sessions.toList()).timeout(const Duration(seconds: 3), onTimeout: () => const []);
    }
  }
}

class SyncClient {
  const SyncClient({this.allowLoopback = false});

  final bool allowLoopback;

  /// Conecta a [host]:[port]. Rechaza direcciones que no son de red privada.
  Future<FrameTransport> connect(
    InternetAddress host,
    int port, {
    Duration timeout = const Duration(seconds: 3),
  }) async {
    if (!isPrivateAddress(host, allowLoopback: allowLoopback)) {
      throw const SyncException(SyncErrorCode.networkNotPrivate);
    }
    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      socket.setOption(SocketOption.tcpNoDelay, true);
      return SocketTransport(socket);
    } on SocketException {
      throw const SyncException(SyncErrorCode.peerNotFound);
    } on TimeoutException {
      throw const SyncException(SyncErrorCode.peerNotFound);
    }
  }
}

// ---------------------------------------------------------------------------
// Descubrimiento mDNS

class PeerAddress {
  const PeerAddress(this.address, this.port);
  final InternetAddress address;
  final int port;

  @override
  String toString() => '${address.address}:$port';
}

abstract interface class SyncDiscovery {
  /// Anuncia el servicio en [port] hasta [stopAnnouncing].
  Future<void> announce(int port);
  Future<void> stopAnnouncing();

  /// Cambia el nombre aleatorio del anuncio.
  Future<void> rotate();

  /// Busca dispositivos que anuncian el servicio; entrega solo direcciones privadas.
  Stream<PeerAddress> discover({Duration timeout});
}

/// Descubrimiento real: busca con `multicast_dns` y anuncia con un respondedor
/// mínimo propio (el paquete solo hace consultas).
class MdnsSyncDiscovery implements SyncDiscovery {
  MdnsSyncDiscovery([this._random]);

  final Random? _random;
  MdnsResponder? _responder;
  int? _port;

  @override
  Future<void> announce(int port) async {
    await stopAnnouncing();
    _port = port;
    final r = MdnsResponder(tag: _newTag(), port: port);
    _responder = r;
    await r.start();
  }

  @override
  Future<void> rotate() async {
    final p = _port;
    if (_responder != null && p != null) await announce(p);
  }

  @override
  Future<void> stopAnnouncing() async {
    final r = _responder;
    _responder = null;
    await r?.stop();
  }

  String _newTag() => randomBytes(6, _random).map((b) => b.toRadixString(16).padLeft(2, '0')).join();

  @override
  Stream<PeerAddress> discover({Duration timeout = const Duration(seconds: 3)}) async* {
    final client = MDnsClient();
    try {
      await client.start();
    } on SocketException {
      return;
    }
    try {
      await for (final ptr in client.lookup<PtrResourceRecord>(
        ResourceRecordQuery.serverPointer(kServiceType),
        timeout: timeout,
      )) {
        await for (final srv in client.lookup<SrvResourceRecord>(
          ResourceRecordQuery.service(ptr.domainName),
          timeout: timeout,
        )) {
          await for (final ip in client.lookup<IPAddressResourceRecord>(
            ResourceRecordQuery.addressIPv4(srv.target),
            timeout: timeout,
          )) {
            if (isPrivateAddress(ip.address) && srv.port > 0 && srv.port < 65536) {
              yield PeerAddress(ip.address, srv.port);
            }
          }
        }
      }
    } finally {
      client.stop();
    }
  }
}

// ---------------------------------------------------------------------------
// Respondedor mDNS mínimo

const int _typeA = 1, _typePtr = 12, _typeTxt = 16, _typeSrv = 33, _typeAny = 255;

/// Nombres DNS en minúsculas separados por puntos.
List<int> encodeDnsName(String name) {
  final out = BytesBuilder();
  for (final label in name.split('.')) {
    final b = utf8.encode(label);
    if (b.isEmpty || b.length > 63) throw ArgumentError('Nombre DNS inválido.');
    out
      ..addByte(b.length)
      ..add(b);
  }
  out.addByte(0);
  return out.toBytes();
}

/// Lee las preguntas de un paquete mDNS (con punteros de compresión). Devuelve
/// una lista vacía si el paquete es una respuesta o no es válido.
List<({String name, int type})> parseDnsQuestions(Uint8List p) {
  if (p.length < 12) return const [];
  final bd = ByteData.sublistView(p);
  if (bd.getUint16(2) & 0x8000 != 0) return const []; // es una respuesta
  final count = bd.getUint16(4);
  if (count > 16) return const [];
  var off = 12;
  final out = <({String name, int type})>[];
  try {
    for (var i = 0; i < count; i++) {
      final (name, next) = _readName(p, off);
      off = next;
      if (off + 4 > p.length) return out;
      out.add((name: name, type: bd.getUint16(off)));
      off += 4;
    }
  } on RangeError {
    return const [];
  }
  return out;
}

(String, int) _readName(Uint8List p, int start) {
  final labels = <String>[];
  var off = start;
  var end = -1;
  var hops = 0;
  while (true) {
    final len = p[off];
    if (len == 0) {
      off++;
      break;
    }
    if (len & 0xc0 == 0xc0) {
      if (++hops > 8) throw RangeError('bucle');
      end = end < 0 ? off + 2 : end;
      off = ((len & 0x3f) << 8) | p[off + 1];
      continue;
    }
    if (len > 63) throw RangeError('largo');
    labels.add(utf8.decode(p.sublist(off + 1, off + 1 + len), allowMalformed: true).toLowerCase());
    off += 1 + len;
  }
  return (labels.join('.'), end < 0 ? off : end);
}

/// Respuesta mDNS con PTR, SRV, TXT y A para el servicio `<tag>._remi-sync._tcp.local`.
Uint8List buildMdnsAnnouncement({
  required String tag,
  required int port,
  required List<InternetAddress> addresses,
}) {
  final instance = '$tag.$kServiceType';
  final host = 'remi-$tag.local';
  final records = <Uint8List>[];

  Uint8List record(String name, int type, int cls, List<int> data) {
    final b = BytesBuilder()..add(encodeDnsName(name));
    final h = ByteData(10)
      ..setUint16(0, type)
      ..setUint16(2, cls)
      ..setUint32(4, 120)
      ..setUint16(8, data.length);
    b
      ..add(h.buffer.asUint8List())
      ..add(data);
    return b.toBytes();
  }

  const flush = 0x8001;
  records.add(record(kServiceType, _typePtr, 1, encodeDnsName(instance)));
  final srv = ByteData(6)
    ..setUint16(0, 0)
    ..setUint16(2, 0)
    ..setUint16(4, port);
  records.add(record(instance, _typeSrv, flush, [...srv.buffer.asUint8List(), ...encodeDnsName(host)]));
  records.add(record(instance, _typeTxt, flush, const [0]));
  for (final a in addresses) {
    if (a.type == InternetAddressType.IPv4) records.add(record(host, _typeA, flush, a.rawAddress));
  }

  final head = ByteData(12)
    ..setUint16(2, 0x8400)
    ..setUint16(6, records.length);
  final out = BytesBuilder()..add(head.buffer.asUint8List());
  for (final r in records) {
    out.add(r);
  }
  return out.toBytes();
}

/// Anuncia el servicio por mDNS (multidifusión 224.0.0.251:5353). No lleva
/// datos personales: solo [tag] aleatorio, el puerto y las direcciones IP.
class MdnsResponder {
  MdnsResponder({required this.tag, required this.port});

  final String tag;
  final int port;
  RawDatagramSocket? _socket;
  static final InternetAddress _group = InternetAddress('224.0.0.251');

  Future<void> start() async {
    try {
      final socket = await RawDatagramSocket.bind(
        InternetAddress.anyIPv4,
        5353,
        reuseAddress: true,
        reusePort: !Platform.isWindows,
        ttl: 255,
      );
      socket.multicastHops = 255;
      try {
        for (final nic in await NetworkInterface.list(type: InternetAddressType.IPv4)) {
          if (nic.addresses.any((a) => isPrivateAddress(a))) {
            socket.joinMulticast(_group, nic);
          }
        }
      } on SocketException {
        // Sin multidifusión en alguna interfaz: se sigue con las demás.
      } on OSError {
        // Igual.
      }
      _socket = socket;
      socket.listen(_onEvent, onError: (Object _) {}, cancelOnError: false);
      await _send();
    } on SocketException {
      // Sin mDNS: el otro lado probará la última dirección guardada.
      _socket = null;
    }
  }

  Future<void> _send() async {
    final addrs = await localPrivateAddresses();
    final packet = buildMdnsAnnouncement(tag: tag, port: port, addresses: addrs);
    _socket?.send(packet, _group, 5353);
  }

  void _onEvent(RawSocketEvent e) {
    if (e != RawSocketEvent.read) return;
    final d = _socket?.receive();
    if (d == null) return;
    final mine = {kServiceType, '$tag.$kServiceType', 'remi-$tag.local'};
    final asks = parseDnsQuestions(d.data).any(
      (q) =>
          mine.contains(q.name) &&
          (q.type == _typePtr || q.type == _typeSrv || q.type == _typeTxt || q.type == _typeA || q.type == _typeAny),
    );
    if (asks) unawaited(_send());
  }

  Future<void> stop() async {
    _socket?.close();
    _socket = null;
  }
}


