import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/sync/network.dart';

void main() {
  bool priv(String a, {bool loop = false}) => isPrivateAddress(InternetAddress(a), allowLoopback: loop);

  group('isPrivateAddress', () {
    test('acepta las redes privadas IPv4', () {
      for (final a in ['10.0.0.1', '10.255.255.255', '172.16.0.1', '172.31.255.255', '192.168.1.20', '169.254.3.4']) {
        expect(priv(a), isTrue, reason: a);
      }
    });

    test('rechaza lo público y los bordes', () {
      for (final a in [
        '8.8.8.8', '1.1.1.1', '172.15.255.255', '172.32.0.1', '192.167.1.1', '192.169.0.1',
        '11.0.0.1', '169.253.0.1', '100.64.0.1', '0.0.0.0', '224.0.0.251', '255.255.255.255',
      ]) {
        expect(priv(a), isFalse, reason: a);
      }
    });

    test('IPv6: fc00::/7 y fe80::/10 sí; global no', () {
      for (final a in ['fc00::1', 'fd12:3456::1', 'fe80::1', 'febf::1']) {
        expect(priv(a), isTrue, reason: a);
      }
      for (final a in ['2001:4860:4860::8888', 'fec0::1', 'fe00::1', 'ff02::1', '::']) {
        expect(priv(a), isFalse, reason: a);
      }
    });

    test('IPv4 escrita como IPv6 se evalúa como IPv4', () {
      expect(priv('::ffff:192.168.1.5'), isTrue);
      expect(priv('::ffff:8.8.8.8'), isFalse);
    });

    test('el bucle local solo se acepta si se permite', () {
      expect(priv('127.0.0.1'), isFalse);
      expect(priv('::1'), isFalse);
      expect(priv('127.0.0.1', loop: true), isTrue);
      expect(priv('::1', loop: true), isTrue);
    });
  });

  test('el cliente se niega a conectar a una dirección pública (sin tocar la red)', () async {
    await expectLater(
      const SyncClient().connect(InternetAddress('8.8.8.8'), 47821),
      throwsA(isA<Exception>()),
    );
  });
}
