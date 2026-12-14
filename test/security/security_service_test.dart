import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/biometrics.dart';
import 'package:remi/security/key_vault.dart';
import 'package:remi/security/pin_policy.dart';
import 'package:remi/security/pin_throttle.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/security_service.dart';
import 'package:remi/security/testing.dart';

/// Configura Remi con [pin] y devuelve la clave y el código mostrado.
Future<(Uint8List, String)> setUpWith(SecurityService s, String pin) async {
  final pending = await s.prepareSetup(pin);
  final code = pending.recoveryCode;
  expect(pending.matchesRecoveryCode(code.toLowerCase()), isTrue);
  final key = await s.commitSetup(pending);
  return (key, code);
}

String hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Anota cada escritura y borrado (en la PC, cada uno reescribe el archivo
/// DPAPI entero). Del contador de fallos guarda solo `f=n`.
class _LoggingStore extends MemorySecureStore {
  final ops = <String>[];

  @override
  Future<void> write(String key, String value) {
    final shown = key == PinThrottle.storageKey
        ? 'f=${(jsonDecode(value) as Map)['f']}'
        : null;
    ops.add(shown == null ? 'w $key' : 'w $key $shown');
    return super.write(key, value);
  }

  @override
  Future<void> delete(String key) {
    ops.add('d $key');
    return super.delete(key);
  }
}

class _CountingBackup extends MemoryBackupStore {
  int writes = 0;

  @override
  Future<void> write(String v) {
    writes++;
    return super.write(v);
  }
}

void main() {
  late MemorySecureStore store;
  late MemoryBackupStore backup;
  late FakeClock clock;

  setUp(() {
    store = MemorySecureStore();
    backup = MemoryBackupStore();
    clock = FakeClock();
  });

  SecurityService service({
    SecurityPlatform platform = SecurityPlatform.windows,
    FakeBiometrics? bio,
  }) =>
      testSecurityService(
        platform: platform,
        store: store,
        backup: backup,
        biometrics: bio,
        clock: clock.call,
      );

  test('primera vez: sin configurar; después: bloqueado', () async {
    final s = service();
    expect(await s.status(), SecurityStatus.notSetUp);
    final (key, _) = await setUpWith(s, '482913');
    expect(key, hasLength(32));
    expect(await s.status(), SecurityStatus.locked);
  });

  test('nada se guarda hasta confirmar el código', () async {
    final s = service();
    await s.prepareSetup('482913');
    expect(store.values, isEmpty);
    expect(backup.value, isNull);
    expect(await s.status(), SecurityStatus.notSetUp);
  });

  test('un PIN débil o corto se rechaza al configurar', () async {
    final s = service();
    await expectLater(() => s.prepareSetup('123456'), throwsA(isA<PinRejectedException>()));
    await expectLater(() => s.prepareSetup('4829'), throwsA(isA<PinRejectedException>()));
  });

  test('no se puede configurar dos veces', () async {
    final s = service();
    await setUpWith(s, '482913');
    final again = await s.prepareSetup('739164');
    await expectLater(() => s.commitSetup(again), throwsStateError);
  });

  test('PIN correcto entrega la misma clave', () async {
    final s = service();
    final (key, _) = await setUpWith(s, '482913');
    final r = await s.unlockWithPin('482913');
    expect(r, isA<Unlocked>());
    expect((r as Unlocked).key, equals(key));
  });

  test('PIN incorrecto: avisa cuántos intentos quedan', () async {
    final s = service();
    await setUpWith(s, '482913');
    final r = await s.unlockWithPin('000001');
    expect(r, isA<WrongPin>());
    r as WrongPin;
    expect(r.failures, 1);
    expect(r.attemptsBeforeWait, 4);
    expect(r.wait, Duration.zero);
  });

  test('espera creciente: tras 5 fallos ni el PIN correcto entra', () async {
    final s = service();
    final (key, _) = await setUpWith(s, '482913');
    for (var i = 0; i < 4; i++) {
      expect(await s.unlockWithPin('111112'), isA<WrongPin>());
    }
    final fifth = await s.unlockWithPin('111112') as WrongPin;
    expect(fifth.wait, const Duration(seconds: 30));

    final blocked = await s.unlockWithPin('482913');
    expect(blocked, isA<LockedOut>());
    expect((blocked as LockedOut).remaining, const Duration(seconds: 30));

    clock.advance(const Duration(seconds: 30));
    final sixth = await s.unlockWithPin('111112') as WrongPin;
    expect(sixth.wait, const Duration(minutes: 1));

    clock.advance(const Duration(minutes: 1));
    final ok = await s.unlockWithPin('482913');
    expect((ok as Unlocked).key, equals(key));
    expect(await s.lockoutRemaining(), Duration.zero);
    expect(await s.throttle.failures(), 0);
  });

  test('la espera sobrevive a cerrar y abrir la app', () async {
    final first = service();
    await setUpWith(first, '482913');
    for (var i = 0; i < 7; i++) {
      await first.unlockWithPin('111112');
      clock.advance(const Duration(hours: 2));
    }
    // 7 fallos: la última espera fue de 5 min. Se "cierra" justo después.
    clock.advance(const Duration(hours: -2));
    final reopened = service();
    expect(await reopened.lockoutRemaining(), const Duration(minutes: 5));
    expect(await reopened.unlockWithPin('482913'), isA<LockedOut>());
  });

  test('un intento interrumpido cuenta como fallo', () async {
    final s = service();
    await setUpWith(s, '482913');
    // Simula que la app se cerró después de anotar el intento.
    await s.throttle.recordAttempt();
    expect(await service().throttle.failures(), 1);
  });

  test('recuperación: el código pone un PIN nuevo y el viejo deja de servir',
      () async {
    final s = service();
    final (key, code) = await setUpWith(s, '482913');
    for (var i = 0; i < 6; i++) {
      await s.unlockWithPin('111112');
    }
    final recovered = await s.recover(code, '739164');
    expect(recovered, equals(key));
    expect(await s.lockoutRemaining(), Duration.zero);
    expect(await s.unlockWithPin('482913'), isA<WrongPin>());
    final r = await s.unlockWithPin('739164');
    expect((r as Unlocked).key, equals(key));
  });

  test('recuperación con código equivocado: null y nada cambia', () async {
    final s = service();
    await setUpWith(s, '482913');
    final before = store.values[SecurityService.vaultKey];
    expect(await s.recover('0000-0000-0000-0000-0000-0000', '739164'), isNull);
    expect(await s.recover('no es un código', '739164'), isNull);
    expect(store.values[SecurityService.vaultKey], before);
  });

  test('recuperación con PIN nuevo débil: se rechaza', () async {
    final s = service();
    final (_, code) = await setUpWith(s, '482913');
    await expectLater(() => s.recover(code, '111111'), throwsA(isA<PinRejectedException>()));
  });

  test('si se pierde el almacenamiento seguro, el respaldo y el código salvan',
      () async {
    final s = service();
    final (key, code) = await setUpWith(s, '482913');
    store.values.clear(); // p. ej. se borró o dañó el archivo de DPAPI
    expect(await s.status(), SecurityStatus.needsRecovery);
    expect(await s.recover(code, '739164'), equals(key));
    expect(await s.status(), SecurityStatus.locked);
    expect((await s.unlockWithPin('739164') as Unlocked).key, equals(key));
  });

  test('llave dañada sin respaldo: error claro', () async {
    final s = service();
    store.values[SecurityService.vaultKey] = '{dañado';
    await expectLater(s.status(), throwsA(isA<VaultDamagedException>()));
  });

  test('llave dañada con respaldo: pide el código', () async {
    final s = service();
    final (key, code) = await setUpWith(s, '482913');
    store.values[SecurityService.vaultKey] = '{dañado';
    expect(await s.status(), SecurityStatus.needsRecovery);
    expect(await s.recover(code, '739164'), equals(key));
  });

  test('el respaldo solo tiene la copia de recuperación', () async {
    final s = service();
    await setUpWith(s, '482913');
    final json = jsonDecode(backup.value!) as Map;
    expect(json.keys, unorderedEquals(['v', 'rec']));
    expect(RecoveryBackup.decode(backup.value!).recovery.kind.name, 'recovery');
  });

  test('cambiar el PIN con el actual', () async {
    final s = service();
    final (key, _) = await setUpWith(s, '482913');
    expect(await s.changePin('111112', '739164'), isA<WrongPin>());
    final r = await s.changePin('482913', '739164');
    expect((r as Unlocked).key, equals(key));
    expect(await s.unlockWithPin('482913'), isA<WrongPin>());
    expect(await s.unlockWithPin('739164'), isA<Unlocked>());
  });

  group('PC (Windows)', () {
    test('la clave de la base nunca se guarda sin envolver', () async {
      final s = service();
      final (key, _) = await setUpWith(s, '482913');
      await s.unlockWithPin('482913');
      final everything = [...store.values.values, backup.value!].join('\n');
      expect(everything.contains(base64Encode(key)), isFalse);
      expect(everything.toLowerCase().contains(hex(key)), isFalse);
      expect(everything.contains('482913'), isFalse);
      expect(store.values.containsKey(SecurityService.dbKeyKey), isFalse);
    });

    test('no hay huella: nunca se llama a la biometría (sin Windows Hello)',
        () async {
      final bio = FakeBiometrics();
      final s = service(bio: bio);
      await setUpWith(s, '482913');
      expect(await s.biometricsReady(), isFalse);
      final r = await s.unlockWithBiometrics();
      expect(r, isA<BiometricNotPassed>());
      expect(bio.calls, 0);
    });
  });

  group('Android', () {
    test('la clave queda en el Keystore y se abre con huella', () async {
      final bio = FakeBiometrics();
      final s = service(platform: SecurityPlatform.android, bio: bio);
      final (key, _) = await setUpWith(s, '482913');
      expect(store.values.containsKey(SecurityService.dbKeyKey), isTrue);
      expect(await s.biometricsReady(), isTrue);
      final r = await s.unlockWithBiometrics();
      expect((r as Unlocked).key, equals(key));
      expect(bio.calls, 1);
    });

    test('huella rechazada o cancelada: no abre', () async {
      final bio = FakeBiometrics(nextOutcome: BiometricOutcome.failed);
      final s = service(platform: SecurityPlatform.android, bio: bio);
      await setUpWith(s, '482913');
      final r = await s.unlockWithBiometrics();
      expect((r as BiometricNotPassed).outcome, BiometricOutcome.failed);
      bio.nextOutcome = BiometricOutcome.canceled;
      expect(await s.unlockWithBiometrics(), isA<BiometricNotPassed>());
    });

    test('sin huella registrada: solo PIN', () async {
      final bio = FakeBiometrics(available: false);
      final s = service(platform: SecurityPlatform.android, bio: bio);
      final (key, _) = await setUpWith(s, '482913');
      expect(await s.biometricsReady(), isFalse);
      expect((await s.unlockWithPin('482913') as Unlocked).key, equals(key));
    });

    test('la huella abre aunque haya espera por PIN, y la reinicia', () async {
      final bio = FakeBiometrics();
      final s = service(platform: SecurityPlatform.android, bio: bio);
      await setUpWith(s, '482913');
      for (var i = 0; i < 5; i++) {
        await s.unlockWithPin('111112');
      }
      expect(await s.lockoutRemaining(), greaterThan(Duration.zero));
      expect(await s.unlockWithBiometrics(), isA<Unlocked>());
      expect(await s.lockoutRemaining(), Duration.zero);
    });

    test('si falta la copia del Keystore, el PIN la repone', () async {
      final s = service(
          platform: SecurityPlatform.android, bio: FakeBiometrics());
      await setUpWith(s, '482913');
      store.values.remove(SecurityService.dbKeyKey);
      expect(await s.biometricsReady(), isFalse);
      await s.unlockWithPin('482913');
      expect(await s.biometricsReady(), isTrue);
    });
  });

  group('pocas escrituras (en la PC todo es un solo archivo DPAPI)', () {
    late _LoggingStore log;

    setUp(() {
      store = log = _LoggingStore();
    });

    test('abrir con el PIN correcto y sin fallos no escribe nada', () async {
      final s = service();
      await setUpWith(s, '482913');
      log.ops.clear();
      expect(await s.status(), SecurityStatus.locked);
      expect(await s.lockoutRemaining(), Duration.zero);
      expect(await s.unlockWithPin('482913'), isA<Unlocked>());
      expect(await s.unlockWithPin('482913'), isA<Unlocked>());
      expect(log.ops, isEmpty);
    });

    test('un fallo se anota al saberse; con fallos, antes de comprobar',
        () async {
      final s = service();
      await setUpWith(s, '482913');
      log.ops.clear();
      expect(await s.unlockWithPin('111112'), isA<WrongPin>());
      expect(log.ops, ['w ${PinThrottle.storageKey} f=1']);
      log.ops.clear();
      // Ya hay un fallo: el intento se anota primero y se borra al acertar.
      expect(await s.unlockWithPin('482913'), isA<Unlocked>());
      expect(log.ops,
          ['w ${PinThrottle.storageKey} f=2', 'd ${PinThrottle.storageKey}']);
      log.ops.clear();
      expect(await s.unlockWithPin('482913'), isA<Unlocked>());
      expect(log.ops, isEmpty);
    });

    test('configurar escribe solo la llave', () async {
      final s = service();
      await setUpWith(s, '482913');
      expect(log.ops, ['w ${SecurityService.vaultKey}']);
    });

    test('huella sin fallos: no escribe (Android)', () async {
      final s = service(
          platform: SecurityPlatform.android, bio: FakeBiometrics());
      await setUpWith(s, '482913');
      log.ops.clear();
      expect(await s.unlockWithBiometrics(), isA<Unlocked>());
      expect(await s.unlockWithPin('482913'), isA<Unlocked>());
      expect(log.ops, isEmpty);
    });

    test('recuperar no reescribe un respaldo igual', () async {
      final countingBackup = _CountingBackup();
      backup = countingBackup;
      final s = service();
      final (_, code) = await setUpWith(s, '482913');
      expect(countingBackup.writes, 1);
      expect(await s.recover(code, '739164'), isNotNull);
      expect(countingBackup.writes, 1, reason: 'el respaldo no cambió');

      countingBackup.value = null; // se perdió el respaldo
      expect(await s.recover(code, '482913'), isNotNull);
      expect(countingBackup.writes, 2);
      expect(countingBackup.value, isNotNull);
    });
  });

  test('una configuración abandonada se borra de la memoria', () async {
    final s = service();
    final pending = await s.prepareSetup('482913');
    pending.discard();
    await expectLater(s.commitSetup(pending), throwsStateError);
    expect(store.values, isEmpty);
    expect(await s.status(), SecurityStatus.notSetUp);
  });

  test('ThrottlePolicy por defecto empieza en 30 s', () {
    expect(const ThrottlePolicy().delayAfter(5), const Duration(seconds: 30));
  });
}
