import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/secure_store.dart';
import 'package:remi/sync/address_store.dart';
import 'package:remi/sync/pairing.dart';
import 'package:remi/sync/sync_errors.dart';

Matcher hasCode(SyncErrorCode c) => throwsA(isA<SyncException>().having((e) => e.code, 'code', c));

final wk = List<int>.generate(32, (i) => i);

void main() {
  group('DeviceKeys', () {
    test('se crea una vez y se vuelve a leer igual', () async {
      final store = MemorySecureStore();
      final a = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      final b = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      expect(a.publicKey, b.publicKey);
      expect(a.publicKey.length, 32);
    });

    test('dos dispositivos tienen claves distintas', () async {
      final a = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
      final b = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
      expect(a.publicKey, isNot(b.publicKey));
    });


    test('lo guardado dañado se reemplaza por una clave nueva', () async {
      final store = MemorySecureStore({DeviceKeys.storageKey: 'no es base64 ##'});
      final k = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      expect(k.publicKey.length, 32);
      expect(base64Decode(store.values[DeviceKeys.storageKey]!).length, 60);
    });

    test('el secreto compartido es el mismo en los dos lados', () async {
      final a = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
      final b = await DeviceKeys.loadOrCreate(MemorySecureStore(), wrapKey: wk);
      expect(await a.dh(b.publicKey), await b.dh(a.publicKey));
    });
  });

  group('DeviceKeys envuelta con la clave de la base', () {
    test('la semilla no se guarda en claro ni con el formato viejo', () async {
      final store = MemorySecureStore();
      final k = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      final raw = base64Decode(store.values[DeviceKeys.storageKey]!);
      expect(raw.length, 12 + 32 + 16);
      final again = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      expect(again.publicKey, k.publicKey);
    });

    test('con otra clave de base no se puede abrir: se crea un par nuevo sin lanzar', () async {
      final store = MemorySecureStore();
      final k = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      final other = await DeviceKeys.loadOrCreate(store, wrapKey: List.filled(32, 9));
      expect(other.publicKey, isNot(k.publicKey));
    });

    test('formato viejo (semilla sin envolver): se reemplaza sin lanzar', () async {
      final seed = List<int>.filled(32, 5);
      final store = MemorySecureStore({DeviceKeys.storageKey: base64Encode(seed)});
      final old = await DeviceKeys.fromSeed(seed);
      final k = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      expect(k.publicKey, isNot(old.publicKey));
      expect(base64Decode(store.values[DeviceKeys.storageKey]!).length, 60);
    });

    test('valor alterado: se reemplaza sin lanzar', () async {
      final store = MemorySecureStore();
      final k = await DeviceKeys.loadOrCreate(store, wrapKey: wk);
      final raw = base64Decode(store.values[DeviceKeys.storageKey]!)..[20] ^= 1;
      store.values[DeviceKeys.storageKey] = base64Encode(raw);
      expect((await DeviceKeys.loadOrCreate(store, wrapKey: wk)).publicKey, isNot(k.publicKey));
    });
  });

  group('AddressStore', () {
    test('en memoria: solo cuenta escrituras que cambian algo', () async {
      final s = MemoryAddressStore();
      await s.write('a', '10.0.0.1|1');
      await s.write('a', '10.0.0.1|1');
      expect(s.writes, 1);
      await s.delete('a');
      expect(await s.read('a'), isNull);
    });

    test('archivo: escribe en temporal + renombrado, solo si cambió, y sobrevive al reinicio', () async {
      final dir = await Directory.systemTemp.createTemp('remi_addr');
      final path = '${dir.path}/addr.json';
      final s = FileAddressStore(() async => path);
      await s.write('pc', '192.168.1.5|47821');
      final stamp = File(path).lastModifiedSync();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.write('pc', '192.168.1.5|47821');
      expect(File(path).lastModifiedSync(), stamp, reason: 'igual: no se reescribe');
      expect(File('$path.tmp').existsSync(), isFalse);
      expect(await FileAddressStore(() async => path).read('pc'), '192.168.1.5|47821');
      await s.delete('pc');
      expect(await FileAddressStore(() async => path).read('pc'), isNull);
      File(path).writeAsStringSync('{{ dañado');
      expect(await FileAddressStore(() async => path).read('pc'), isNull);
      await dir.delete(recursive: true);
    });
  });

  group('PairingOffer', () {
    final now = DateTime.utc(2026, 12, 21, 12);
    PairingOffer make({List<String>? addresses, DateTime? at}) => PairingOffer.create(
          identity: const DeviceIdentity(id: 'pc-1', name: 'Mi PC', platform: 'windows'),
          publicKey: List.filled(32, 7),
          addresses: addresses ?? ['192.168.1.20'],
          port: 47821,
          now: at ?? now,
        );

    test('ida y vuelta por la cadena del QR', () {
      final o = make();
      final r = PairingOffer.fromQrString(o.toQrString(), now: now);
      expect(r.deviceId, 'pc-1');
      expect(r.deviceName, 'Mi PC');
      expect(r.publicKey, o.publicKey);
      expect(r.secret, o.secret);
      expect(r.addresses, ['192.168.1.20']);
      expect(r.port, 47821);
      expect(r.expiresAt, o.expiresAt);
    });

    test('el secreto es aleatorio y de 16 bytes', () {
      expect(make().secret.length, 16);
      expect(make().secret, isNot(make().secret));
    });

    test('vence a los 2 minutos', () {
      final o = make();
      expect(o.isExpired(now.add(const Duration(minutes: 1, seconds: 59))), isFalse);
      expect(o.isExpired(now.add(const Duration(minutes: 2))), isTrue);
    });

    test('QR vencido: error offerExpired', () {
      final qr = make().toQrString();
      expect(
        () => PairingOffer.fromQrString(qr, now: now.add(const Duration(minutes: 3))),
        throwsA(isA<SyncException>().having((e) => e.code, 'code', SyncErrorCode.offerExpired)),
      );
    });

    test('descarta direcciones públicas y falla si no queda ninguna', () {
      final mixed = make(addresses: ['8.8.8.8', '10.0.0.5']);
      expect(PairingOffer.fromQrString(mixed.toQrString(), now: now).addresses, ['10.0.0.5']);
      final pub = make(addresses: ['8.8.8.8', '1.2.3.4']);
      expect(() => PairingOffer.fromQrString(pub.toQrString(), now: now), hasCode(SyncErrorCode.offerInvalid));
    });

    test('contenido mal formado o fuera de rango: offerInvalid', () {
      Map<String, Object?> base() => jsonDecode(make().toQrString()) as Map<String, Object?>;
      final cases = <String>[
        'no json',
        '[]',
        jsonEncode(base()..['v'] = 2),
        jsonEncode(base()..['p'] = 0),
        jsonEncode(base()..['p'] = 70000),
        jsonEncode(base()..['pub'] = base64Encode(List.filled(5, 1))),
        jsonEncode(base()..['sec'] = base64Encode(List.filled(15, 1))),
        jsonEncode(base()..['a'] = <String>[]),
        jsonEncode(base()..['a'] = [1, 2]),
        jsonEncode(base()..['id'] = ''),
        jsonEncode(base()..['exp'] = 'x'),
        'x' * (PairingOffer.maxQrLength + 1),
      ];
      for (final c in cases) {
        expect(() => PairingOffer.fromQrString(c, now: now), hasCode(SyncErrorCode.offerInvalid), reason: c.length > 40 ? 'largo' : c);
      }
    });

    test('toString no muestra el secreto ni la clave', () {
      final o = make();
      expect(o.toString(), isNot(contains(base64Encode(o.secret))));
    });

    test('el bucle local solo se acepta si se permite', () {
      final o = make(addresses: ['127.0.0.1']);
      expect(() => PairingOffer.fromQrString(o.toQrString(), now: now), hasCode(SyncErrorCode.offerInvalid));
      expect(PairingOffer.fromQrString(o.toQrString(), now: now, allowLoopback: true).addresses, ['127.0.0.1']);
      expect(InternetAddress.loopbackIPv4.address, '127.0.0.1');
    });
  });

  group('PairingSession', () {
    PairingOffer offer() => PairingOffer.create(
          identity: const DeviceIdentity(id: 'a', name: 'n', platform: 'windows'),
          publicKey: List.filled(32, 1),
          addresses: ['10.0.0.2'],
          port: 1,
        );

    test('un solo uso', () {
      final s = PairingSession(offer());
      expect(s.secretIfActive(), isNotNull);
      s.consume();
      expect(s.secretIfActive(), isNull);
    });

    test('se apaga tras demasiados intentos fallidos', () {
      final s = PairingSession(offer());
      for (var i = 0; i < PairingSession.maxFailedAttempts; i++) {
        expect(s.isActive(), isTrue);
        s.recordFailure();
      }
      expect(s.isActive(), isFalse);
    });

    test('cancelar y vencer la apagan', () {
      final a = PairingSession(offer())..cancel();
      expect(a.isActive(), isFalse);
      final b = PairingSession(offer());
      expect(b.isActive(DateTime.now().add(const Duration(minutes: 3))), isFalse);
    });
  });
}




