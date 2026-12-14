import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/pin_policy.dart';
import 'package:remi/security/recovery_code.dart';

void main() {
  group('código de recuperación', () {
    test('24 caracteres del alfabeto de Crockford (120 bits)', () {
      final code = RecoveryCode.generate();
      expect(code, hasLength(24));
      for (final c in code.split('')) {
        expect(RecoveryCode.alphabet.contains(c), isTrue);
      }
      expect(RecoveryCode.alphabet, hasLength(32));
      expect(RecoveryCode.generate(), isNot(code));
    });

    test('se muestra en 6 grupos de 4', () {
      final code = RecoveryCode.generate(Random(1));
      final shown = RecoveryCode.format(code);
      expect(shown.split('-'), hasLength(6));
      expect(shown.split('-').every((g) => g.length == 4), isTrue);
      expect(RecoveryCode.normalize(shown), code);
    });

    test('perdona minúsculas, espacios y O/I/L', () {
      const code = '0123456789ABCDEFGHJKMNPQ';
      expect(RecoveryCode.normalize('o123 4567-89ab cdef-ghjk-mnpq'), code);
      expect(RecoveryCode.normalize('0L23456789ABCDEFGHJKMNPQ'), '0123456789ABCDEFGHJKMNPQ');
      expect(RecoveryCode.matches('oi23-4567-89AB-CDEF-GHJK-MNPQ', code), isTrue);
    });

    test('rechaza códigos mal formados', () {
      expect(RecoveryCode.normalize(''), isNull);
      expect(RecoveryCode.normalize('0123456789ABCDEFGHJKMNP'), isNull);
      expect(RecoveryCode.normalize('0123456789ABCDEFGHJKMNPQR'), isNull);
      expect(RecoveryCode.normalize('0123456789ABCDEFGHJKMNPU'), isNull);
      expect(RecoveryCode.matches('nada', '0123456789ABCDEFGHJKMNPQ'), isFalse);
    });
  });

  group('PIN', () {
    test('al menos 6 dígitos, solo números', () {
      expect(PinPolicy.problem('48291'), contains('al menos 6'));
      expect(PinPolicy.problem('48a913'), contains('solo lleva números'));
      expect(PinPolicy.problem('1' * 17), contains('hasta 16'));
      expect(PinPolicy.problem('482913'), isNull);
      expect(PinPolicy.problem('48291375'), isNull);
    });

    test('rechaza PIN obvios', () {
      for (final pin in ['000000', '111111', '123456', '654321', '012345', '3456789']) {
        expect(PinPolicy.problem(pin), contains('fácil'), reason: pin);
      }
      expect(() => PinPolicy.check('123456'),
          throwsA(isA<PinRejectedException>()));
    });

    test('rechaza escaleras de otro paso y que dan la vuelta', () {
      for (final pin in ['789012', '135791', '246802', '975319', '90123456']) {
        expect(PinPolicy.problem(pin), contains('fácil'), reason: pin);
      }
    });

    test('rechaza bloques repetidos, pares y tríos', () {
      for (final pin in [
        '121212', '123123', '12341234', '520520', '1231231', '909090', //
        '112233', '111222', '998877', '11223344', '448800', '000111',
      ]) {
        expect(PinPolicy.problem(pin), contains('fácil'), reason: pin);
      }
    });

    test('rechaza bloques en progresión', () {
      for (final pin in ['102030', '010203', '101112', '302010', '100200300']) {
        expect(PinPolicy.problem(pin), contains('fácil'), reason: pin);
      }
    });

    test('rechaza líneas del teclado', () {
      for (final pin in ['147258', '159753', '789456', '123654', '963852', '147852']) {
        expect(PinPolicy.problem(pin), contains('fácil'), reason: pin);
      }
    });

    test('rechaza fechas y años (19xx, 20xx)', () {
      for (final pin in [
        '150890', '311299', '900815', '199008', '200512', '081990', //
        '15081990', '19900815', '08151990', '01012000',
      ]) {
        expect(PinPolicy.problem(pin), contains('fecha'), reason: pin);
      }
    });

    test('acepta PIN sin patrón (también los que usan las pruebas)', () {
      for (final pin in [
        '482913', '739164', '48291375', '581736', '304957', '60318472', //
        '4829137', '2849170365', '993817', '420571', '7130449',
      ]) {
        expect(PinPolicy.problem(pin), isNull, reason: pin);
      }
    });
  });
}
