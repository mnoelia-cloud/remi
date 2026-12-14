import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/security/biometrics.dart';
import 'package:remi/security/lock_gate.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/security_service.dart';
import 'package:remi/security/testing.dart';
import 'package:remi/security/ui/fingerprint.dart';
import 'package:remi/security/ui/pin_entry.dart';

import 'lifecycle_helper.dart';

/// Lo que la app mostraría al abrir: la clave (en base64) y un botón Bloquear.
class _Home extends StatelessWidget {
  const _Home(this.dbKey, this.lockNow);

  final List<int> dbKey;
  final VoidCallback lockNow;

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Column(children: [
          Text('abierto ${base64Encode(dbKey)}'),
          TextButton(onPressed: lockNow, child: const Text('Bloquear')),
        ]),
      );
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

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Future<void> pumpGate(
    WidgetTester tester,
    SecurityService s, {
    LockController? controller,
  }) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: LockGate(
        service: s,
        controller: controller,
        builder: (context, key, lockNow) => _Home(key, lockNow),
      ),
    ));
    await settle(tester);
  }

  Future<void> typePin(WidgetTester tester, String pin) async {
    for (final d in pin.split('')) {
      await tester.tap(find.widgetWithText(PadKey, d));
      await tester.pump();
    }
  }

  Future<void> tapText(WidgetTester tester, String text) async {
    await tester.ensureVisible(find.text(text));
    await tester.tap(find.text(text));
    await settle(tester);
  }

  /// Lee el código de recuperación de la pantalla (grupos de 4).
  String shownCode(WidgetTester tester) => tester
      .widgetList<Text>(find.byType(Text))
      .map((t) => t.data ?? '')
      .where((s) => RegExp(r'^[0-9A-Z]{4}$').hasMatch(s))
      .join('-');

  /// Configura con la interfaz y devuelve el texto que muestra la app.
  Future<String> setUpThroughUi(WidgetTester tester, String pin) async {
    expect(find.text('Crea tu PIN'), findsOneWidget);
    await typePin(tester, pin);
    await tapText(tester, 'Siguiente');
    expect(find.text('Repite tu PIN'), findsOneWidget);
    await typePin(tester, pin);
    await tapText(tester, 'Siguiente');
    expect(find.text('Tu código de recuperación'), findsOneWidget);
    final code = shownCode(tester);
    expect(code.length, 29);
    await tapText(tester, 'Ya lo anoté');
    await tester.enterText(find.byKey(const ValueKey('codigo')), code);
    await tapText(tester, 'Confirmar');
    final home = find.textContaining('abierto ');
    expect(home, findsOneWidget);
    return tester.widget<Text>(home).data!;
  }

  testWidgets('primera vez: crear PIN, ver y confirmar el código, abrir',
      (tester) async {
    await pumpGate(tester, service());
    final opened = await setUpThroughUi(tester, '482913');
    final key = base64Decode(opened.substring('abierto '.length));
    expect(key, hasLength(32));
    expect(store.values.containsKey(SecurityService.vaultKey), isTrue);
  });

  testWidgets('los PIN que no coinciden vuelven a empezar', (tester) async {
    await pumpGate(tester, service());
    await typePin(tester, '482913');
    await tapText(tester, 'Siguiente');
    await typePin(tester, '482914');
    await tapText(tester, 'Siguiente');
    expect(find.text('Crea tu PIN'), findsOneWidget);
    expect(find.text('Los PIN no coinciden. Vuelve a crearlo.'), findsOneWidget);
  });

  testWidgets('PIN demasiado fácil se rechaza', (tester) async {
    await pumpGate(tester, service());
    await typePin(tester, '123456');
    await tapText(tester, 'Siguiente');
    expect(find.text('Ese PIN es muy fácil de adivinar. Prueba otro.'),
        findsOneWidget);
  });

  testWidgets('código mal confirmado: no se guarda nada', (tester) async {
    await pumpGate(tester, service());
    await typePin(tester, '482913');
    await tapText(tester, 'Siguiente');
    await typePin(tester, '482913');
    await tapText(tester, 'Siguiente');
    await tapText(tester, 'Ya lo anoté');
    await tester.enterText(
        find.byKey(const ValueKey('codigo')), '0000-0000-0000-0000-0000-0000');
    await tapText(tester, 'Confirmar');
    expect(find.text('El código no coincide. Revisa lo que anotaste.'),
        findsOneWidget);
    expect(store.values, isEmpty);
  });

  testWidgets('bloquear y volver a abrir con el PIN da la misma clave',
      (tester) async {
    await pumpGate(tester, service());
    final opened = await setUpThroughUi(tester, '482913');
    await tapText(tester, 'Bloquear');
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(find.textContaining('abierto '), findsNothing,
        reason: 'el contenido se quita al bloquear');
    await typePin(tester, '482913');
    await tapText(tester, 'Entrar');
    expect(find.text(opened), findsOneWidget);
  });

  testWidgets('al bloquear, la clave entregada queda en ceros (antes de onLocked)',
      (tester) async {
    final s = service();
    final original = await s.commitSetup(await s.prepareSetup('482913'));
    List<int>? given;
    bool? zerosWhenLocked;
    var lockedCalls = 0;
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: LockGate(
        service: s,
        onLocked: () {
          lockedCalls++;
          zerosWhenLocked = given!.every((b) => b == 0);
        },
        builder: (context, key, lockNow) {
          given = key;
          return _Home(key, lockNow);
        },
      ),
    ));
    await settle(tester);
    await typePin(tester, '482913');
    await tapText(tester, 'Entrar');
    expect(given, equals(original));

    await tapText(tester, 'Bloquear');
    expect(lockedCalls, 1);
    expect(zerosWhenLocked, isTrue);
    expect(given!.every((b) => b == 0), isTrue);
    expect(original.every((b) => b == 0), isFalse,
        reason: 'la copia de la prueba es otra');
    expect(find.text('Remi está bloqueado'), findsOneWidget);
  });

  testWidgets('crear PIN recomienda 8 dígitos o más', (tester) async {
    await pumpGate(tester, service());
    expect(find.text('Crea tu PIN'), findsOneWidget);
    expect(find.text('Mejor 8 dígitos o más'), findsOneWidget);
  });

  testWidgets('PIN incorrecto avisa los intentos que quedan', (tester) async {
    final s = service();
    await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    await typePin(tester, '111112');
    await tapText(tester, 'Entrar');
    expect(
        find.text('PIN incorrecto. Te quedan 4 intentos antes de tener que '
            'esperar.'),
        findsOneWidget);
  });

  testWidgets('teclado físico: números, Retroceso y Enter', (tester) async {
    final s = service();
    await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    for (final k in [
      LogicalKeyboardKey.digit4,
      LogicalKeyboardKey.digit8,
      LogicalKeyboardKey.digit9,
      LogicalKeyboardKey.backspace,
      LogicalKeyboardKey.digit2,
      LogicalKeyboardKey.numpad9,
      LogicalKeyboardKey.digit1,
      LogicalKeyboardKey.digit3,
      LogicalKeyboardKey.enter,
    ]) {
      await tester.sendKeyEvent(k);
      await tester.pump();
    }
    await settle(tester);
    expect(find.textContaining('abierto '), findsOneWidget);
  });

  testWidgets('espera tras fallos, con cuenta regresiva, aun al reabrir',
      (tester) async {
    final s = service();
    await s.commitSetup(await s.prepareSetup('482913'));
    for (var i = 0; i < 5; i++) {
      await s.unlockWithPin('111112');
    }
    // "Reabrir" la app: servicio nuevo, mismo almacenamiento.
    await pumpGate(tester, service());
    expect(find.text('Demasiados intentos.'), findsOneWidget);
    expect(find.text('Espera 0:30 para volver a intentar.'), findsOneWidget);
    final entrar = tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Entrar'));
    expect(entrar.onPressed, isNull);

    clock.advance(const Duration(seconds: 10));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Espera 0:20 para volver a intentar.'), findsOneWidget);

    clock.advance(const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('Espera'), findsNothing);
    await typePin(tester, '482913');
    await tapText(tester, 'Entrar');
    expect(find.textContaining('abierto '), findsOneWidget);
  });

  testWidgets('olvidé mi PIN: el código pone uno nuevo', (tester) async {
    final s = service();
    final pending = await s.prepareSetup('482913');
    final code = pending.recoveryCode;
    final key = await s.commitSetup(pending);
    await pumpGate(tester, s);
    await tapText(tester, '¿Olvidaste tu PIN?');
    expect(find.text('Recupera tu acceso'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('rec-codigo')), code);
    await tester.enterText(find.byKey(const ValueKey('rec-pin')), '739164');
    await tester.enterText(find.byKey(const ValueKey('rec-pin2')), '739164');
    await tapText(tester, 'Guardar PIN nuevo');
    expect(find.text('abierto ${base64Encode(key)}'), findsOneWidget);
    expect(await s.unlockWithPin('739164'), isA<Unlocked>());
  });

  testWidgets('olvidé mi PIN: código equivocado y Volver', (tester) async {
    final s = service();
    await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    await tapText(tester, '¿Olvidaste tu PIN?');
    await tester.enterText(
        find.byKey(const ValueKey('rec-codigo')), '0000-0000-0000-0000-0000-0000');
    await tester.enterText(find.byKey(const ValueKey('rec-pin')), '739164');
    await tester.enterText(find.byKey(const ValueKey('rec-pin2')), '739164');
    await tapText(tester, 'Guardar PIN nuevo');
    expect(find.text('El código no es correcto. Revisa lo que anotaste.'),
        findsOneWidget);
    await tapText(tester, 'Volver');
    expect(find.text('Remi está bloqueado'), findsOneWidget);
  });

  testWidgets('sin la llave pero con respaldo: pide el código', (tester) async {
    final s = service();
    await s.commitSetup(await s.prepareSetup('482913'));
    store.values.clear();
    await pumpGate(tester, s);
    expect(find.textContaining('No encontramos la llave de Remi'), findsOneWidget);
    expect(find.text('Volver'), findsNothing);
  });

  testWidgets('se bloquea solo a los 5 minutos sin uso', (tester) async {
    await pumpGate(tester, service());
    await setUpThroughUi(tester, '482913');
    await tester.pump(const Duration(minutes: 5));
    await settle(tester);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
  });

  testWidgets('se bloquea al minimizar', (tester) async {
    resetLifecycleAfter(tester);
    final controller = LockController();
    await pumpGate(tester, service(), controller: controller);
    await setUpThroughUi(tester, '482913');
    moveLifecycle(tester, AppLifecycleState.hidden);
    // Minimizada no se dibujan cuadros, pero ya quedó bloqueada.
    expect(controller.isLocked, isTrue);
    moveLifecycle(tester, AppLifecycleState.resumed);
    await settle(tester);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(find.textContaining('abierto '), findsNothing);
  });

  testWidgets('LockController bloquea desde fuera (menú de la bandeja)',
      (tester) async {
    final controller = LockController();
    var locked = 0;
    controller.addListener(() => locked++);
    await pumpGate(tester, service(), controller: controller);
    expect(controller.isLocked, isTrue);
    await setUpThroughUi(tester, '482913');
    expect(controller.isLocked, isFalse);
    controller.lock();
    await settle(tester);
    expect(controller.isLocked, isTrue);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(locked, 2);
  });

  testWidgets('PC: no hay botón de huella', (tester) async {
    final bio = FakeBiometrics();
    final s = service(bio: bio);
    await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    expect(find.bySemanticsLabel('Usar huella o rostro'), findsNothing);
    expect(find.text('Escribe tu PIN'), findsOneWidget);
    expect(bio.calls, 0);
  });

  testWidgets('Android: la huella se ofrece sola y abre', (tester) async {
    final bio = FakeBiometrics();
    final s = service(platform: SecurityPlatform.android, bio: bio);
    final key = await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    expect(bio.calls, 1);
    expect(find.text('abierto ${base64Encode(key)}'), findsOneWidget);
  });

  testWidgets('Android: huella no reconocida, queda el PIN', (tester) async {
    final bio = FakeBiometrics(nextOutcome: BiometricOutcome.failed);
    final s = service(platform: SecurityPlatform.android, bio: bio);
    final Uint8List key = await s.commitSetup(await s.prepareSetup('482913'));
    await pumpGate(tester, s);
    expect(find.text('No te reconoció. Usa tu PIN.'), findsOneWidget);
    expect(find.bySemanticsLabel('Usar huella o rostro'), findsOneWidget);
    expect(find.byType(FingerprintGlyph), findsOneWidget,
        reason: 'la huella es un dibujo propio');
    expect(find.byIcon(Icons.fingerprint), findsNothing);

    bio.nextOutcome = BiometricOutcome.success;
    await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
    await settle(tester);
    expect(bio.calls, 2);
    expect(find.text('abierto ${base64Encode(key)}'), findsOneWidget);
  });
}
