import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/key_crypto.dart';
import 'package:remi/security/key_vault.dart';

void main() {
  final wrapper = KeyWrapper();
  const kdf = KdfParams.testOnly;

  test('la clave de la base tiene 32 bytes y cambia cada vez', () {
    final a = newDatabaseKey();
    final b = newDatabaseKey();
    expect(a, hasLength(32));
    expect(b, hasLength(32));
    expect(a, isNot(equals(b)));
  });

  test('envolver y desenvolver con el mismo PIN devuelve la clave', () async {
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    expect(w.cipherText, isNot(equals(key)), reason: 'no se guarda en claro');
    expect(await wrapper.unwrap(wrapped: w, secret: '482913'), equals(key));
  });

  test('PIN incorrecto: devuelve null', () async {
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    expect(await wrapper.unwrap(wrapped: w, secret: '482914'), isNull);
    expect(await wrapper.unwrap(wrapped: w, secret: ''), isNull);
  });

  test('datos alterados: la etiqueta GCM lo detecta', () async {
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    final ct = w.cipherText.toList()..[0] ^= 1;
    final tampered = WrappedKey.fromJson({...w.toJson(), 'ct': base64Encode(ct)});
    expect(await wrapper.unwrap(wrapped: tampered, secret: '482913'), isNull);
  });

  test('una copia del PIN no se abre si dice ser de recuperación', () async {
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    final swapped =
        WrappedKey.fromJson({...w.toJson(), 'kind': WrapKind.recovery.name});
    expect(await wrapper.unwrap(wrapped: swapped, secret: '482913'), isNull);
  });

  test('cada envoltura usa sal y nonce nuevos', () async {
    final key = newDatabaseKey();
    final a = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    final b = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    expect(a.salt, hasLength(16));
    expect(a.nonce, hasLength(12));
    expect(a.salt, isNot(equals(b.salt)));
    expect(a.nonce, isNot(equals(b.nonce)));
    expect(a.cipherText, isNot(equals(b.cipherText)));
  });

  test('el JSON de la llave no contiene la clave ni el PIN', () async {
    final key = newDatabaseKey();
    final pin = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
    final rec = await wrapper.wrap(
        key: key,
        secret: 'ABCDEFGHJKMNPQRSTVWXYZ01',
        kind: WrapKind.recovery,
        kdf: kdf);
    final text = KeyVault(pin: pin, recovery: rec).encode();
    expect(text.contains('482913'), isFalse);
    expect(text.contains('ABCDEFGHJKMNPQRSTVWXYZ01'), isFalse);
    expect(text.contains(base64Encode(key)), isFalse);

    final back = KeyVault.decode(text);
    expect(await wrapper.unwrap(wrapped: back.pin, secret: '482913'),
        equals(key));
    expect(
        await wrapper.unwrap(
            wrapped: back.recovery, secret: 'ABCDEFGHJKMNPQRSTVWXYZ01'),
        equals(key));
  });

  test('se rechazan parámetros absurdos leídos del disco', () async {
    final w = await wrapper.wrap(
        key: newDatabaseKey(), secret: '482913', kind: WrapKind.pin, kdf: kdf);
    expect(() => WrappedKey.fromJson({...w.toJson(), 'm': 1 << 30}),
        throwsFormatException);
    expect(() => WrappedKey.fromJson({...w.toJson(), 't': 0}),
        throwsFormatException);
    expect(() => WrappedKey.fromJson({...w.toJson(), 'salt': 'AAAA'}),
        throwsFormatException);
    expect(() => KeyVault.decode('{"v":1}'), throwsA(anything));
  });

  test('sameSecret compara bien', () {
    expect(sameSecret('123456', '123456'), isTrue);
    expect(sameSecret('123456', '123457'), isFalse);
    expect(sameSecret('123456', '1234567'), isFalse);
  });

  test('los parámetros estándar cumplen el RFC 9106 (64 MiB, t=3, p=4)', () {
    expect(KdfParams.standard.memoryKiB, 65536);
    expect(KdfParams.standard.iterations, 3);
    expect(KdfParams.standard.parallelism, 4);
    expect(KdfParams.standard.isSane, isTrue);
  });
}
