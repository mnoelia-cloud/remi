import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/pin_throttle.dart';
import 'package:remi/security/testing.dart';

void main() {
  const policy = ThrottlePolicy();

  test('5 intentos libres y luego 30 s, 1 min, 5 min, 15 min, 30 min, 1 h…', () {
    for (var f = 0; f < 5; f++) {
      expect(policy.delayAfter(f), Duration.zero);
    }
    expect(policy.delayAfter(5), const Duration(seconds: 30));
    expect(policy.delayAfter(6), const Duration(minutes: 1));
    expect(policy.delayAfter(7), const Duration(minutes: 5));
    expect(policy.delayAfter(8), const Duration(minutes: 15));
    expect(policy.delayAfter(9), const Duration(minutes: 30));
    expect(policy.delayAfter(10), const Duration(hours: 1));
    expect(policy.delayAfter(50), const Duration(hours: 1));
    expect(policy.attemptsBeforeWait(3), 2);
    expect(policy.attemptsBeforeWait(7), 0);
  });

  test('la espera se cumple con el reloj', () async {
    final clock = FakeClock();
    final t = PinThrottle(store: MemorySecureStore(), clock: clock.call);
    for (var i = 0; i < 5; i++) {
      await t.recordAttempt();
    }
    expect(await t.remaining(), const Duration(seconds: 30));
    clock.advance(const Duration(seconds: 20));
    expect(await t.remaining(), const Duration(seconds: 10));
    clock.advance(const Duration(seconds: 10));
    expect(await t.remaining(), Duration.zero);
  });

  test('sobrevive a cerrar la app (otro objeto, mismo almacenamiento)', () async {
    final clock = FakeClock();
    final store = MemorySecureStore();
    final a = PinThrottle(store: store, clock: clock.call);
    for (var i = 0; i < 6; i++) {
      await a.recordAttempt();
    }
    final b = PinThrottle(store: store, clock: clock.call);
    expect(await b.failures(), 6);
    expect(await b.remaining(), const Duration(minutes: 1));
  });

  test('atrasar el reloj no acorta la espera', () async {
    final clock = FakeClock();
    final t = PinThrottle(store: MemorySecureStore(), clock: clock.call);
    for (var i = 0; i < 7; i++) {
      await t.recordAttempt();
    }
    clock.advance(const Duration(hours: -3));
    expect(await t.remaining(), const Duration(minutes: 5));
    clock.advance(const Duration(minutes: 4));
    expect(await t.remaining(), const Duration(minutes: 1));
  });

  test('reset borra los fallos', () async {
    final t = PinThrottle(store: MemorySecureStore(), clock: FakeClock().call);
    for (var i = 0; i < 8; i++) {
      await t.recordAttempt();
    }
    await t.reset();
    expect(await t.failures(), 0);
    expect(await t.remaining(), Duration.zero);
  });

  test('sin fallos guardados, reset y las consultas no escriben', () async {
    final store = _CountingStore();
    final t = PinThrottle(store: store, clock: FakeClock().call);
    await t.reset();
    await t.reset();
    expect(await t.failures(), 0);
    expect(await t.remaining(), Duration.zero);
    expect(store.changes, 0);

    await t.recordAttempt();
    await t.reset();
    expect(store.changes, 2, reason: 'anotar el fallo y borrarlo');
  });

  test('un registro dañado obliga a la primera espera, pero no para siempre',
      () async {
    final clock = FakeClock();
    final store = MemorySecureStore({PinThrottle.storageKey: 'basura'});
    final t = PinThrottle(store: store, clock: clock.call);
    expect(await t.remaining(), const Duration(seconds: 30));
    clock.advance(const Duration(seconds: 31));
    expect(await t.remaining(), Duration.zero);
  });
}

/// Cuenta escrituras y borrados (en la PC, cada uno reescribe el archivo DPAPI).
class _CountingStore extends MemorySecureStore {
  int changes = 0;

  @override
  Future<void> write(String key, String value) {
    changes++;
    return super.write(key, value);
  }

  @override
  Future<void> delete(String key) {
    changes++;
    return super.delete(key);
  }
}
