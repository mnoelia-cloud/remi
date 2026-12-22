// Pausa acotada del bloqueo al abrir la cámara o la galería, y "Bloquear ahora"
// sin huella automática.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/security/lock_gate.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/testing.dart';
import 'package:remi/security/ui/pin_entry.dart';

import 'lifecycle_helper.dart';

const _pin = '482913';

void main() {
  late FakeClock clock;
  late LockController controller;
  late FakeBiometrics bio;
  late List<int> givenKey;
  late VoidCallback lockNow;

  setUp(() {
    clock = FakeClock();
    controller = LockController();
    bio = FakeBiometrics();
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  /// Abre la puerta ya desbloqueada (PC: con PIN; Android: con la huella).
  Future<void> pumpOpen(
    WidgetTester tester, {
    SecurityPlatform platform = SecurityPlatform.windows,
    Duration? autoLockAfter = const Duration(minutes: 5),
  }) async {
    resetLifecycleAfter(tester);
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final s = testSecurityService(
        platform: platform, biometrics: bio, clock: clock.call);
    await s.commitSetup(await s.prepareSetup(_pin));
    await tester.pumpWidget(MaterialApp(
      home: LockGate(
        service: s,
        controller: controller,
        autoLockAfter: autoLockAfter,
        builder: (context, key, lock) {
          givenKey = key;
          lockNow = lock;
          return const Scaffold(body: Text('abierto'));
        },
      ),
    ));
    await settle(tester);
    if (platform == SecurityPlatform.windows) {
      for (final d in _pin.split('')) {
        await tester.tap(find.widgetWithText(PadKey, d));
        await tester.pump();
      }
      await tester.tap(find.text('Entrar'));
      await settle(tester);
    }
    expect(controller.isLocked, isFalse);
  }

  /// El reloj y los temporizadores avanzan juntos.
  Future<void> elapse(WidgetTester tester, Duration d) async {
    clock.advance(d);
    await tester.pump(d);
  }

  void expectLocked() {
    expect(controller.isLocked, isTrue);
    expect(givenKey.every((b) => b == 0), isTrue, reason: 'clave borrada');
  }

  void expectOpen() {
    expect(controller.isLocked, isFalse);
    expect(givenKey.any((b) => b != 0), isTrue);
  }

  /// Empieza una pausa que termina cuando se completa el [Completer].
  (Completer<String>, Future<String>) start({Duration? max}) {
    final c = Completer<String>();
    final f = max == null
        ? controller.pauseBackgroundLock(() => c.future)
        : controller.pauseBackgroundLock(() => c.future, max: max);
    return (c, f);
  }

  group('pausa del bloqueo en segundo plano', () {
    testWidgets('ir y volver del selector no bloquea; el resultado llega',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      await elapse(tester, const Duration(seconds: 90));
      expectOpen();
      moveLifecycle(tester, AppLifecycleState.resumed);
      c.complete('foto');
      expect(await f, 'foto');
      expectOpen();
    });

    testWidgets('el resultado llega antes del resumed (Android): no bloquea',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      c.complete('foto');
      expect(await f, 'foto');
      expectOpen();
      await elapse(tester, const Duration(seconds: 1));
      moveLifecycle(tester, AppLifecycleState.resumed);
      await elapse(tester, const Duration(minutes: 3));
      expectOpen();
    });

    testWidgets('al terminar, si sigue en segundo plano, se bloquea',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      c.complete('x');
      await f;
      await elapse(tester, const Duration(seconds: 2));
      expectLocked();
    });

    testWidgets('margen vencido con el temporizador congelado: al volver',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      c.complete('x');
      await f;
      clock.advance(const Duration(seconds: 30)); // sin pump: nada se dispara
      moveLifecycle(tester, AppLifecycleState.resumed);
      expectLocked();
    });

    testWidgets('vence el plazo estando fuera: se bloquea ahí mismo',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      await elapse(tester, const Duration(seconds: 119));
      expectOpen();
      await elapse(tester, const Duration(seconds: 1));
      expectLocked();
      c.complete('tarde');
      expect(await f, 'tarde');
      expectLocked();
    });

    testWidgets('plazo por reloj con el temporizador congelado', (tester) async {
      await pumpOpen(tester);
      start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 2));
      moveLifecycle(tester, AppLifecycleState.resumed);
      expectLocked();
    });

    testWidgets('atrasar el reloj no alarga la pausa', (tester) async {
      await pumpOpen(tester);
      start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(hours: -1));
      moveLifecycle(tester, AppLifecycleState.resumed);
      expectLocked();
    });

    testWidgets('max configurable', (tester) async {
      await pumpOpen(tester);
      start(max: const Duration(seconds: 10));
      moveLifecycle(tester, AppLifecycleState.paused);
      await elapse(tester, const Duration(seconds: 10));
      expectLocked();
    });

    testWidgets('largo en primer plano no bloquea; minimizar después, sí',
        (tester) async {
      await pumpOpen(tester);
      start();
      await elapse(tester, const Duration(minutes: 3));
      expectOpen();
      moveLifecycle(tester, AppLifecycleState.hidden);
      expectLocked();
    });

    testWidgets('si la acción falla, la pausa se levanta', (tester) async {
      await pumpOpen(tester);
      await expectLater(
          controller.pauseBackgroundLock<void>(() async => throw StateError('x')),
          throwsStateError);
      await expectLater(
          controller.pauseBackgroundLock<void>(() => throw StateError('sync')),
          throwsStateError);
      moveLifecycle(tester, AppLifecycleState.hidden);
      expectLocked();
    });

    testWidgets('después de volver y terminar, minimizar bloquea',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      moveLifecycle(tester, AppLifecycleState.resumed);
      c.complete('x');
      await f;
      moveLifecycle(tester, AppLifecycleState.hidden);
      expectLocked();
    });

    testWidgets('llamadas solapadas estando fuera no alargan el plazo',
        (tester) async {
      await pumpOpen(tester);
      start();
      moveLifecycle(tester, AppLifecycleState.paused);
      for (var i = 0; i < 3; i++) {
        await elapse(tester, const Duration(seconds: 30));
        start(max: const Duration(minutes: 10));
      }
      expectOpen();
      await elapse(tester, const Duration(seconds: 30));
      expectLocked();
    });

    testWidgets('llamadas seguidas estando fuera no alargan el plazo',
        (tester) async {
      await pumpOpen(tester);
      moveLifecycle(tester, AppLifecycleState.inactive);
      var (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      for (var i = 0; i < 119; i++) {
        final (next, nextFuture) = start();
        c.complete('x');
        await f;
        (c, f) = (next, nextFuture);
        await elapse(tester, const Duration(seconds: 1));
      }
      expectOpen();
      c.complete('x');
      await f;
      start(); // dentro del margen: sigue el mismo plazo
      await elapse(tester, const Duration(seconds: 1));
      expectLocked();
    });

    testWidgets('anidada: la de adentro no levanta la de afuera',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      await controller.pauseBackgroundLock(() async {});
      moveLifecycle(tester, AppLifecycleState.paused);
      expectOpen();
      moveLifecycle(tester, AppLifecycleState.resumed);
      c.complete('x');
      await f;
    });

    testWidgets('el bloqueo por inactividad sigue', (tester) async {
      await pumpOpen(tester, autoLockAfter: const Duration(minutes: 1));
      start();
      moveLifecycle(tester, AppLifecycleState.paused);
      await elapse(tester, const Duration(minutes: 1));
      expectLocked();
    });

    testWidgets('"Bloquear ahora" y la bandeja siguen durante la pausa',
        (tester) async {
      await pumpOpen(tester);
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      controller.lock();
      expectLocked();
      c.complete('x');
      expect(await f, 'x');
      await elapse(tester, const Duration(minutes: 3));
      expectLocked();
    });

    testWidgets('detached (se destruye la pantalla) bloquea igual',
        (tester) async {
      await pumpOpen(tester);
      start();
      moveLifecycle(tester, AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.detached);
      expectLocked();
      // De detached solo se puede volver a resumed.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    });

    testWidgets('bloqueado, solo ejecuta la acción', (tester) async {
      await pumpOpen(tester);
      controller.lock();
      await settle(tester);
      expect(await controller.pauseBackgroundLock(() async => 7), 7);
      expectLocked();
    });

    test('sin LockGate, solo ejecuta la acción', () async {
      expect(await LockController().pauseBackgroundLock(() async => 7), 7);
    });
  });

  group('huella según quién bloquea (Android)', () {
    Future<void> pumpAndroid(WidgetTester tester) async {
      await pumpOpen(tester, platform: SecurityPlatform.android);
      expect(bio.calls, 1, reason: 'al abrir se ofrece sola');
    }

    testWidgets('"Bloquear ahora" no la lanza; el botón sí', (tester) async {
      await pumpAndroid(tester);
      lockNow();
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(bio.calls, 1);
      await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
      await settle(tester);
      expect(bio.calls, 2);
      expectOpen();
    });

    testWidgets('LockController.lock tampoco; al volver de segundo plano sí',
        (tester) async {
      await pumpAndroid(tester);
      controller.lock();
      await settle(tester);
      expect(bio.calls, 1);
      moveLifecycle(tester, AppLifecycleState.paused);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(bio.calls, 2);
    });

    testWidgets('el bloqueo automático la sigue lanzando, aun después de uno '
        'manual', (tester) async {
      await pumpAndroid(tester);
      lockNow();
      await settle(tester);
      await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
      await settle(tester);
      expect(bio.calls, 2);
      await elapse(tester, const Duration(minutes: 5));
      await settle(tester);
      expect(bio.calls, 3);
    });
  });
}
