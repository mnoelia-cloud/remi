// El bloqueo vale al momento, sin ningún cuadro de por medio: en segundo plano
// Flutter no dibuja. Ninguna prueba hace `pump` entre el vencimiento y la
// comprobación.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/security/lock_gate.dart';
import 'package:remi/security/lock_session.dart';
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
  late List<String> events;
  var builds = 0;

  setUp(() {
    clock = FakeClock();
    controller = LockController();
    bio = FakeBiometrics();
    events = [];
    builds = 0;
  });

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> typePin(WidgetTester tester) async {
    for (final d in _pin.split('')) {
      await tester.tap(find.widgetWithText(PadKey, d));
      await tester.pump();
    }
    await tester.tap(find.text('Entrar'));
    await settle(tester);
  }

  Future<void> pumpOpen(
    WidgetTester tester, {
    SecurityPlatform platform = SecurityPlatform.windows,
    Duration? autoLockAfter = const Duration(minutes: 5),
    VoidCallback? onLocked,
    void Function()? duringBuild,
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
        onLocked: () {
          events.add('onLocked');
          onLocked?.call();
        },
        builder: (context, key, lock) {
          givenKey = key;
          lockNow = lock;
          builds++;
          duringBuild?.call();
          return const Scaffold(body: Text('abierto'));
        },
      ),
    ));
    await settle(tester);
    if (platform == SecurityPlatform.windows) await typePin(tester);
    expect(controller.isLocked, isFalse);
  }

  (Completer<String>, Future<String>) start({Duration? max}) {
    final c = Completer<String>();
    final f = max == null
        ? controller.pauseBackgroundLock(() => c.future)
        : controller.pauseBackgroundLock(() => c.future, max: max);
    return (c, f);
  }

  testWidgets('avisa dentro de lock(), en orden y antes de redibujar',
      (tester) async {
    await pumpOpen(tester);
    final session = controller.session!;
    session.addLockListener(() {
      expect(session.isLocked, isTrue);
      expect(givenKey.every((b) => b == 0), isTrue);
      events.add('sesión');
    });
    controller.addListener(() => events.add('controller'));
    final before = builds;

    controller.lock();

    expect(events, ['sesión', 'onLocked', 'controller']);
    expect(session.isLocked, isTrue);
    expect(controller.session, isNull);
    expect(builds, before);
    expect(tester.binding.hasScheduledFrame, isTrue);

    controller.lock();
    expect(events.length, 3, reason: 'una sola vez');
    await settle(tester);
    expect(find.text('abierto'), findsNothing);
  });

  testWidgets('en segundo plano se fuerza un cuadro', (tester) async {
    await pumpOpen(tester);
    moveLifecycle(tester, AppLifecycleState.paused);
    expect(controller.isLocked, isTrue);
    expect(tester.binding.framesEnabled, isFalse);
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  testWidgets('la sesión vieja sigue bloqueada tras desbloquear de nuevo',
      (tester) async {
    await pumpOpen(tester);
    final old = controller.session!;
    controller.lock();
    await settle(tester);
    await typePin(tester);

    final fresh = controller.session!;
    expect(fresh, isNot(same(old)));
    expect(fresh.isLocked, isFalse);
    expect(old.isLocked, isTrue);
    var calls = 0;
    old.addLockListener(() => calls++);
    expect(calls, 1, reason: 'ya bloqueada: avisa enseguida');
  });

  testWidgets('un aviso quitado no se llama; uno que falla no corta el resto',
      (tester) async {
    await pumpOpen(tester);
    final session = controller.session!;
    final remove = session.addLockListener(() => events.add('quitado'));
    session.addLockListener(() => throw StateError('falla'));
    session.addLockListener(() => events.add('otro'));
    remove();

    controller.lock();

    expect(tester.takeException(), isStateError);
    expect(events, ['otro', 'onLocked']);
  });

  testWidgets('pedido durante el dibujo: marca al momento y avisa al terminar',
      (tester) async {
    var lockOnBuild = false;
    bool? lockedInside;
    LockSession? session;
    await pumpOpen(tester, duringBuild: () {
      if (!lockOnBuild) return;
      lockOnBuild = false;
      lockNow();
      lockedInside = session!.isLocked;
      events.add('fin del build');
    });
    session = controller.session;
    lockOnBuild = true;
    // El Builder más cercano es el de LockGate: al redibujarlo llama a builder.
    tester
        .element(find
            .ancestor(
                of: find.byType(Scaffold), matching: find.byType(Builder))
            .first)
        .markNeedsBuild();
    await tester.pump();

    expect(lockedInside, isTrue);
    expect(events, ['fin del build', 'onLocked']);
    await settle(tester);
    expect(find.text('abierto'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('pauseBackgroundLock bloquea antes de entregar el resultado', () {
    Future<void> expectLockedOnDelivery(
      WidgetTester tester,
      Completer<String> c,
      Future<String> f,
      LockSession session,
    ) async {
      bool? seen;
      final done = f.then((_) => seen = session.isLocked);
      c.complete('foto');
      await done;
      expect(seen, isTrue);
      expect(events, ['onLocked']);
    }

    testWidgets('temporizador vencido', (tester) async {
      await pumpOpen(tester);
      final session = controller.session!;
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 2));
      await tester.pump(const Duration(minutes: 2));
      expect(session.isLocked, isTrue);
      await expectLockedOnDelivery(tester, c, f, session);
    });

    testWidgets('temporizador congelado y todavía fuera', (tester) async {
      await pumpOpen(tester);
      final session = controller.session!;
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 3));
      expect(session.isLocked, isFalse);
      await expectLockedOnDelivery(tester, c, f, session);
    });

    testWidgets('con otra acción todavía en curso', (tester) async {
      await pumpOpen(tester);
      final session = controller.session!;
      start();
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(minutes: 3));
      await expectLockedOnDelivery(tester, c, f, session);
    });

    testWidgets('inactividad cumplida antes que el plazo de la pausa',
        (tester) async {
      await pumpOpen(tester, autoLockAfter: const Duration(minutes: 1));
      final session = controller.session!;
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(seconds: 90));
      await expectLockedOnDelivery(tester, c, f, session);
    });

    testWidgets('una acción nueva no borra un margen ya vencido',
        (tester) async {
      await pumpOpen(tester);
      final session = controller.session!;
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      c.complete('x');
      await f;
      clock.advance(const Duration(seconds: 30));
      expect(session.isLocked, isFalse);
      start();
      expect(session.isLocked, isTrue);
    });

    testWidgets('dentro del plazo la sesión sigue abierta', (tester) async {
      await pumpOpen(tester);
      final session = controller.session!;
      final (c, f) = start();
      moveLifecycle(tester, AppLifecycleState.paused);
      clock.advance(const Duration(seconds: 90));
      c.complete('foto');
      await f;
      expect(session.isLocked, isFalse);
    });
  });

  testWidgets('Android: bloqueado y dibujado en segundo plano, la huella se '
      'ofrece recién al volver', (tester) async {
    await pumpOpen(tester, platform: SecurityPlatform.android);
    expect(bio.calls, 1);
    moveLifecycle(tester, AppLifecycleState.paused);
    await settle(tester);
    // El cuadro forzado: la pantalla de bloqueo se crea estando fuera.
    tester.binding.scheduleForcedFrame();
    await settle(tester);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(bio.calls, 1);
    moveLifecycle(tester, AppLifecycleState.resumed);
    await settle(tester);
    expect(bio.calls, 2);
  });
}
