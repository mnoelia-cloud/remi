import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/security/auto_lock.dart';
import 'package:remi/security/testing.dart';

import 'lifecycle_helper.dart';

void main() {
  late int locks;

  Future<void> pumpAutoLock(
    WidgetTester tester, {
    Duration? timeout = const Duration(minutes: 5),
    bool lockOnBackground = true,
    DateTime Function()? clock,
  }) async {
    locks = 0;
    resetLifecycleAfter(tester);
    await tester.pumpWidget(MaterialApp(
      home: AutoLock(
        timeout: timeout,
        lockOnBackground: lockOnBackground,
        clock: clock,
        onLock: () => locks++,
        child: const Scaffold(body: Center(child: Text('contenido'))),
      ),
    ));
  }

  testWidgets('se bloquea a los 5 minutos sin uso', (tester) async {
    await pumpAutoLock(tester);
    await tester.pump(const Duration(minutes: 4, seconds: 59));
    expect(locks, 0);
    await tester.pump(const Duration(seconds: 1));
    expect(locks, 1);
  });

  testWidgets('tocar la pantalla reinicia la cuenta', (tester) async {
    await pumpAutoLock(tester);
    await tester.pump(const Duration(minutes: 4));
    await tester.tap(find.text('contenido'));
    await tester.pump(const Duration(minutes: 4));
    expect(locks, 0);
    await tester.pump(const Duration(minutes: 1));
    expect(locks, 1);
  });

  group('actividad encima de la ruta raíz (diálogos, editor, selectores)', () {
    Future<void> pumpWithDialog(WidgetTester tester) async {
      locks = 0;
      resetLifecycleAfter(tester);
      await tester.pumpWidget(MaterialApp(
        home: AutoLock(
          onLock: () => locks++,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: TextButton(
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (_) => AlertDialog(
                      content: const Text('dentro del diálogo'),
                      actions: [
                        TextButton(onPressed: () {}, child: const Text('tocar')),
                      ],
                    ),
                  ),
                  child: const Text('abrir'),
                ),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('abrir'));
      await tester.pumpAndSettle();
      expect(find.text('dentro del diálogo'), findsOneWidget);
    }

    testWidgets('tocar un diálogo encima durante más de 5 min no bloquea',
        (tester) async {
      await pumpWithDialog(tester);
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(minutes: 2));
        await tester.tap(find.text('tocar'));
      }
      // 12 minutos con el diálogo abierto y tocándolo cada 2.
      await tester.pump(const Duration(minutes: 4));
      expect(locks, 0);
    });

    testWidgets('con el diálogo abierto y sin toques, sí bloquea',
        (tester) async {
      await pumpWithDialog(tester);
      await tester.pump(const Duration(minutes: 4, seconds: 59));
      expect(locks, 0);
      await tester.pump(const Duration(seconds: 1));
      expect(locks, 1);
    });

    testWidgets('arrastrar dentro de una página empujada encima cuenta',
        (tester) async {
      locks = 0;
      resetLifecycleAfter(tester);
      final navigator = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(
        navigatorKey: navigator,
        home: AutoLock(
          onLock: () => locks++,
          child: const Scaffold(body: Text('raíz')),
        ),
      ));
      navigator.currentState!.push(MaterialPageRoute<void>(
        builder: (_) => const Scaffold(body: Center(child: Text('editor'))),
      ));
      await tester.pumpAndSettle();
      await tester.pump(const Duration(minutes: 4));
      await tester.drag(find.text('editor'), const Offset(0, 40));
      await tester.pump(const Duration(minutes: 4));
      expect(locks, 0);
      await tester.pump(const Duration(minutes: 1));
      expect(locks, 1);
    });
  });

  testWidgets('ya no escucha punteros después de quitarse', (tester) async {
    await pumpAutoLock(tester);
    await tester.pumpWidget(const SizedBox());
    // Tocar después de quitar AutoLock no debe fallar ni bloquear.
    await tester.tapAt(const Offset(10, 10));
    await tester.pump(const Duration(minutes: 10));
    expect(locks, 0);
  });

  testWidgets('el teclado también cuenta como uso', (tester) async {
    await pumpAutoLock(tester);
    await tester.pump(const Duration(minutes: 4));
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    await tester.pump(const Duration(minutes: 4));
    expect(locks, 0);
  });

  testWidgets('el tiempo es configurable y se puede desactivar', (tester) async {
    await pumpAutoLock(tester, timeout: const Duration(minutes: 1));
    await tester.pump(const Duration(minutes: 1));
    expect(locks, 1);

    await pumpAutoLock(tester, timeout: null);
    await tester.pump(const Duration(hours: 3));
    expect(locks, 0);
  });

  testWidgets('se bloquea al minimizar o pasar a segundo plano', (tester) async {
    await pumpAutoLock(tester);
    moveLifecycle(tester, AppLifecycleState.inactive);
    await tester.pump();
    expect(locks, 0, reason: 'inactive (huella, permisos, foco) no bloquea');
    moveLifecycle(tester, AppLifecycleState.hidden);
    await tester.pump();
    expect(locks, greaterThanOrEqualTo(1));
  });

  testWidgets('pasar a paused (segundo plano en Android) bloquea', (tester) async {
    await pumpAutoLock(tester);
    moveLifecycle(tester, AppLifecycleState.paused);
    await tester.pump();
    expect(locks, greaterThanOrEqualTo(1));
  });

  testWidgets('con lockOnBackground: false no bloquea al minimizar',
      (tester) async {
    await pumpAutoLock(tester, lockOnBackground: false);
    moveLifecycle(tester, AppLifecycleState.hidden);
    await tester.pump();
    expect(locks, 0);
  });

  testWidgets('al volver, bloquea si el tiempo se cumplió en segundo plano',
      (tester) async {
    final clock = FakeClock();
    await pumpAutoLock(tester, lockOnBackground: false, clock: clock.call);
    moveLifecycle(tester, AppLifecycleState.hidden);
    await tester.pump();
    clock.advance(const Duration(minutes: 6));
    moveLifecycle(tester, AppLifecycleState.resumed);
    await tester.pump();
    expect(locks, greaterThanOrEqualTo(1));
  });
}
