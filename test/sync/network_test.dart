import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
// ignore: implementation_imports
import 'package:multicast_dns/src/packet.dart' show decodeMDnsResponse, encodeMDnsQuery;
import 'package:multicast_dns/multicast_dns.dart';
import 'package:remi/sync/network.dart';
import 'package:remi/sync/sync_errors.dart';

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));

void main() {
  group('SocketTransport (127.0.0.1)', () {
    late ServerSocket listener;
    late SocketTransport client;
    late SocketTransport server;
    late Socket rawClient;

    setUp(() async {
      listener = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final accepted = listener.first;
      rawClient = await Socket.connect(InternetAddress.loopbackIPv4, listener.port);
      client = SocketTransport(rawClient);
      server = SocketTransport(await accepted);
    });

    tearDown(() async {
      await client.close();
      await server.close();
      await listener.close();
    });

    test('manda y recibe mensajes con su largo, también varios juntos', () async {
      await client.writeFrame(Uint8List.fromList([1, 2, 3]));
      await client.writeFrame(Uint8List.fromList(List.filled(100000, 9)));
      await client.writeFrame(Uint8List(0));
      expect(await server.readFrame(maxLength: 10, timeout: const Duration(seconds: 2)), [1, 2, 3]);
      final big = await server.readFrame(maxLength: 200000, timeout: const Duration(seconds: 2));
      expect(big.length, 100000);
      expect(await server.readFrame(maxLength: 10, timeout: const Duration(seconds: 2)), isEmpty);
    });

    test('un largo declarado mayor al máximo se rechaza sin leer el resto', () async {
      rawClient.add([0x7f, 0xff, 0xff, 0xff]);
      await rawClient.flush();
      await expectLater(
        server.readFrame(maxLength: 1000, timeout: const Duration(seconds: 2)),
        hasCode(SyncErrorCode.tooLarge),
      );
    });

    test('sin datos: tiempo de espera', () async {
      await expectLater(
        server.readFrame(maxLength: 10, timeout: const Duration(milliseconds: 100)),
        hasCode(SyncErrorCode.timeout),
      );
    });

    test('el otro lado cierra: connectionClosed', () async {
      await client.close();
      await expectLater(
        server.readFrame(maxLength: 10, timeout: const Duration(seconds: 2)),
        hasCode(SyncErrorCode.connectionClosed),
      );
    });

    test('mensaje a medias y cierre: connectionClosed, no se queda colgado', () async {
      rawClient.add([0, 0, 0, 10, 1, 2]);
      await rawClient.flush();
      rawClient.destroy();
      await expectLater(
        server.readFrame(maxLength: 100, timeout: const Duration(seconds: 2)),
        hasCode(SyncErrorCode.connectionClosed),
      );
    });
  });

  group('SyncServer', () {
    test('rechaza conexiones que no son de red privada (el bucle local sin permiso)', () async {
      var calls = 0;
      final server = SyncServer(onConnection: (t, r) async => calls++, preferredPort: 0);
      await server.start(address: InternetAddress.loopbackIPv4);
      final s = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
      final closed = Completer<void>();
      s.listen((_) {}, onDone: closed.complete, onError: (Object _) => closed.complete());
      await closed.future.timeout(const Duration(seconds: 2));
      expect(calls, 0);
      await server.stop();
    });

    test('con el bucle local permitido atiende de a una conexión', () async {
      final gate = Completer<void>();
      var calls = 0;
      final server = SyncServer(
        allowLoopback: true,
        preferredPort: 0,
        onConnection: (t, r) async {
          calls++;
          await gate.future;
        },
      );
      await server.start(address: InternetAddress.loopbackIPv4);
      final a = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final b = await Socket.connect(InternetAddress.loopbackIPv4, server.port);
      final bClosed = Completer<void>();
      b.listen((_) {}, onDone: bClosed.complete, onError: (Object _) => bClosed.complete());
      await bClosed.future.timeout(const Duration(seconds: 6));
      expect(calls, 1, reason: 'la segunda se cierra mientras la primera sigue');
      gate.complete();
      a.destroy();
      await server.stop();
    });

    test('un error dentro del handler se informa sin datos y no tumba el servidor', () async {
      final codes = <SyncErrorCode>[];
      final server = SyncServer(
        allowLoopback: true,
        preferredPort: 0,
        onConnection: (t, r) async => throw StateError('contenido sensible'),
        onSessionError: codes.add,
      );
      await server.start(address: InternetAddress.loopbackIPv4);
      (await Socket.connect(InternetAddress.loopbackIPv4, server.port)).destroy();
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(codes, [SyncErrorCode.failed]);
      expect(server.isRunning, isTrue);
      await server.stop();
    });
  });

  group('mDNS', () {
    final addrs = [InternetAddress('192.168.1.20'), InternetAddress('10.0.0.7')];

    test('el anuncio lo entiende el cliente de multicast_dns (PTR, SRV, TXT, A)', () {
      final packet = buildMdnsAnnouncement(tag: 'abc123', port: 47821, addresses: addrs);
      final records = decodeMDnsResponse(packet)!;
      final ptr = records.whereType<PtrResourceRecord>().single;
      expect(ptr.name, kServiceType);
      expect(ptr.domainName, 'abc123.$kServiceType');
      final srv = records.whereType<SrvResourceRecord>().single;
      expect(srv.name, 'abc123.$kServiceType');
      expect(srv.port, 47821);
      expect(srv.target, 'remi-abc123.local');
      final ips = records.whereType<IPAddressResourceRecord>().map((r) => r.address.address).toList();
      expect(ips, ['192.168.1.20', '10.0.0.7']);
      expect(records.whereType<TxtResourceRecord>(), hasLength(1));
    });

    test('el anuncio no lleva nombres ni datos personales', () {
      final text = String.fromCharCodes(buildMdnsAnnouncement(tag: 'abc123', port: 1, addresses: addrs));
      expect(text, isNot(contains('PC')));
    });

    test('lee las preguntas de una consulta del cliente', () {
      final q = Uint8List.fromList(encodeMDnsQuery(kServiceType, type: 12));
      final qs = parseDnsQuestions(q);
      expect(qs.single.name, kServiceType);
      expect(qs.single.type, 12);
    });

    test('ignora respuestas y paquetes dañados sin fallar', () {
      final resp = buildMdnsAnnouncement(tag: 'abc123', port: 1, addresses: addrs);
      expect(parseDnsQuestions(resp), isEmpty);
      expect(parseDnsQuestions(Uint8List(3)), isEmpty);
      // Puntero de compresión que se apunta a sí mismo.
      final loop = Uint8List.fromList([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0xc0, 12, 0, 12, 0, 1]);
      expect(parseDnsQuestions(loop), isEmpty);
    });
  });
}


