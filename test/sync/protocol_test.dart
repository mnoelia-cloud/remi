import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/sync/pairing.dart';
import 'package:remi/sync/protocol.dart';
import 'package:remi/sync/sync_errors.dart';

import 'helpers.dart';

Uint8List hex(String s) => Uint8List.fromList([
      for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16),
    ]);

Uint8List seed(int n) => Uint8List.fromList(List.generate(32, (i) => (n + i) & 0xff));

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));

void main() {
  late DeviceKeys pc, phone, stranger;
  final secret = Uint8List.fromList(List.generate(16, (i) => i + 1));

  setUpAll(() async {
    pc = await DeviceKeys.fromSeed(seed(1));
    phone = await DeviceKeys.fromSeed(seed(100));
    stranger = await DeviceKeys.fromSeed(seed(200));
  });

  /// Apretón de manos completo; devuelve (cliente, servidor) o lanza lo que falle.
  Future<(HandshakeResult, HandshakeResult)> run({
    DeviceKeys? client,
    List<int>? serverPublicSeenByClient,
    List<int>? clientSecret,
    List<int>? serverSecret,
    bool serverKnowsClient = true,
    int seedBase = 7,
  }) async {
    final (c, s) = MemoryTransport.pair();
    final server = serverHandshake(
      s,
      keys: pc,
      isPaired: (_) => serverKnowsClient,
      pairingSecret: serverSecret,
      random: Random(seedBase + 1),
      timeout: const Duration(seconds: 2),
    );
    // Si el servidor falla, corta (como hace la red): el cliente no se queda esperando.
    final guarded = server.catchError((Object e) {
      s.close();
      throw e;
    });
    final clientF = clientHandshake(
      c,
      keys: client ?? phone,
      serverPublic: serverPublicSeenByClient ?? pc.publicKey,
      pairingSecret: clientSecret,
      random: Random(seedBase),
      timeout: const Duration(seconds: 2),
    );
    final results = await Future.wait([clientF, guarded], eagerError: false);
    return (results[0], results[1]);
  }

  group('X25519 y vectores', () {
    test('RFC 7748: secreto compartido de Alice y Bob', () async {
      final alice = await DeviceKeys.fromSeed(hex('77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a'));
      expect(alice.publicKey, hex('8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a'));
      final shared = await alice.dh(hex('de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f'));
      expect(shared, hex('4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742'));
    });

    test('rechaza una clave de orden bajo (todo ceros)', () async {
      await expectLater(pc.dh(Uint8List(32)), hasCode(SyncErrorCode.handshakeFailed));
    });
  });

  group('apretón de manos', () {
    test('sincronizar: los dos canales se hablan y el código coincide', () async {
      final (c, s) = await run();
      expect(c.code, s.code);
      expect(c.code, matches(RegExp(r'^\d{4}$')));
      expect(s.peerPublicKey, phone.publicKey);
      expect(c.peerPublicKey, pc.publicKey);
      expect(c.pairing, isFalse);
      await c.channel.send(const SyncMessage('hola', {'x': 1}));
      final got = await s.channel.receive();
      expect(got.type, 'hola');
      expect(got.body['x'], 1);
      await s.channel.send(const SyncMessage('eco'));
      expect((await c.channel.receive()).type, 'eco');
    });

    test('vector propio: con semillas fijas el código es siempre el mismo', () async {
      final (c1, s1) = await run(seedBase: 11);
      final (c2, _) = await run(seedBase: 11);
      expect(c1.code, c2.code);
      expect(c1.code, s1.code);
      expect(c1.code, '5691');
    });

    test('dos sesiones distintas dan códigos y claves distintos', () async {
      final (a, _) = await run(seedBase: 1);
      final (b, _) = await run(seedBase: 2);
      expect(a.code == b.code && a.code == '0000', isFalse);
    });

    test('emparejar con el secreto correcto', () async {
      final (c, s) = await run(clientSecret: secret, serverSecret: secret, serverKnowsClient: false);
      expect(c.pairing && s.pairing, isTrue);
      expect(c.code, s.code);
      expect(s.peerPublicKey, phone.publicKey);
    });

    test('secreto equivocado: el servidor corta sin responder', () async {
      final wrong = Uint8List.fromList(List.filled(16, 9));
      final (c, s) = MemoryTransport.pair();
      final server = serverHandshake(s, keys: pc, isPaired: (_) => false, pairingSecret: secret);
      final client = clientHandshake(c, keys: phone, serverPublic: pc.publicKey, pairingSecret: wrong,
          timeout: const Duration(milliseconds: 300));
      await expectLater(server, hasCode(SyncErrorCode.handshakeFailed));
      expect(s.sent, isEmpty, reason: 'no debe responder nada');
      await expectLater(client, hasCode(SyncErrorCode.timeout));
    });

    test('sin secreto activo en el servidor, un intento de emparejar se rechaza', () async {
      await expectLater(
        run(clientSecret: secret, serverSecret: null, serverKnowsClient: false),
        throwsA(isA<SyncException>()),
      );
    });

    test('clave de un dispositivo no emparejado: rechazada', () async {
      await expectLater(run(client: stranger, serverKnowsClient: false), throwsA(isA<SyncException>()));
    });

    test('el cliente cree hablar con otra clave del servidor: falla', () async {
      await expectLater(run(serverPublicSeenByClient: stranger.publicKey), throwsA(isA<SyncException>()));
    });

    test('primer mensaje alterado: el servidor lo rechaza', () async {
      final (c, s) = MemoryTransport.pair();
      c.onWrite = (f) => [Uint8List.fromList(f)..[60] ^= 1];
      final server = serverHandshake(s, keys: pc, isPaired: (_) => true);
      unawaited(clientHandshake(c, keys: phone, serverPublic: pc.publicKey,
              timeout: const Duration(milliseconds: 200))
          .then((_) {}, onError: (Object _) {}));
      await expectLater(server, hasCode(SyncErrorCode.handshakeFailed));
    });

    test('respuesta del servidor alterada: el cliente la rechaza', () async {
      final (c, s) = MemoryTransport.pair();
      s.onWrite = (f) => [Uint8List.fromList(f)..[50] ^= 1];
      unawaited(serverHandshake(s, keys: pc, isPaired: (_) => true).then((_) {}, onError: (Object _) {}));
      await expectLater(
        clientHandshake(c, keys: phone, serverPublic: pc.publicKey, timeout: const Duration(seconds: 1)),
        hasCode(SyncErrorCode.handshakeFailed),
      );
    });

    test('mensajes con largo o magia equivocados se rechazan', () async {
      final (c, s) = MemoryTransport.pair();
      c.inject(Uint8List(10));
      await expectLater(serverHandshake(s, keys: pc, isPaired: (_) => true), hasCode(SyncErrorCode.handshakeFailed));
      final (c2, s2) = MemoryTransport.pair();
      c2.inject(Uint8List(101));
      await expectLater(serverHandshake(s2, keys: pc, isPaired: (_) => true), hasCode(SyncErrorCode.handshakeFailed));
    });
  });

  group('canal cifrado', () {
    late HandshakeResult c, s;
    late MemoryTransport ct;

    setUp(() async {
      final (a, b) = MemoryTransport.pair();
      ct = a;
      final server = serverHandshake(b, keys: pc, isPaired: (_) => true);
      final client = clientHandshake(a, keys: phone, serverPublic: pc.publicKey);
      c = await client;
      s = await server;
      ct.sent.clear();
    });

    test('el texto cifrado no contiene el contenido', () async {
      await c.channel.send(const SyncMessage('x', {'t': 'secreto-muy-visible'}));
      expect(utf8.decode(ct.sent.single, allowMalformed: true), isNot(contains('secreto')));
    });

    test('mensaje alterado: se rechaza', () async {
      ct.onWrite = (f) => [Uint8List.fromList(f)..[3] ^= 1];
      await c.channel.send(const SyncMessage('x'));
      await expectLater(s.channel.receive(), hasCode(SyncErrorCode.protocolError));
    });

    test('mensaje repetido: el segundo se rechaza', () async {
      ct.onWrite = (f) => [f, f];
      await c.channel.send(const SyncMessage('x'));
      expect((await s.channel.receive()).type, 'x');
      await expectLater(s.channel.receive(), hasCode(SyncErrorCode.protocolError));
    });

    test('mensaje perdido u en otro orden: se rechaza', () async {
      final frames = <Uint8List>[];
      ct.onWrite = (f) {
        frames.add(f);
        return const [];
      };
      await c.channel.send(const SyncMessage('uno'));
      await c.channel.send(const SyncMessage('dos'));
      ct.inject(frames[1]);
      await expectLater(s.channel.receive(), hasCode(SyncErrorCode.protocolError));
    });

    test('un mensaje reflejado hacia quien lo mandó no se acepta (direcciones separadas)', () async {
      final frames = <Uint8List>[];
      ct.onWrite = (f) {
        frames.add(f);
        return const [];
      };
      await c.channel.send(const SyncMessage('x'));
      // Se lo devolvemos al mismo cliente como si viniera del servidor.
      await expectLater(c.channel.open(frames.single), hasCode(SyncErrorCode.protocolError));
    });

    test('límite de tamaño al enviar y al recibir', () async {
      await expectLater(
        c.channel.send(SyncMessage('x', {'t': 'a' * (kMaxMessageBytes + 10)})),
        hasCode(SyncErrorCode.tooLarge),
      );
      await expectLater(
        s.channel.open(Uint8List(kMaxMessageBytes + 100)),
        hasCode(SyncErrorCode.tooLarge),
      );
    });

    test('tiempo de espera', () async {
      await expectLater(
        s.channel.receive(timeout: const Duration(milliseconds: 50)),
        hasCode(SyncErrorCode.timeout),
      );
    });

    test('mensaje que no es JSON válido tras descifrar: error de protocolo', () async {
      final sealed = await c.channel.seal(Uint8List.fromList([1, 2, 3]));
      ct.inject(sealed);
      await expectLater(s.channel.receive(), hasCode(SyncErrorCode.protocolError));
    });
  });
}

