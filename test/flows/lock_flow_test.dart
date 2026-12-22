// Fase 1, de punta a punta con RemiApp: primera vez, bloquear y desbloquear,
// PIN incorrecto con espera creciente y recuperación con el código.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/biometrics.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/security_service.dart';
import 'package:remi/security/testing.dart';
import 'package:remi/ui/remi_home.dart';

import 'flow_harness.dart';

void main() {
  setUpAll(initTimeZones);

  group('primera vez', () {
    testWidgets('crear PIN, repetirlo, ver y confirmar el código y entrar a Hoy', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);

      final code = await firstRunThroughUi(tester);

      // Entra a Hoy (PC: tres paneles) con la base abierta una vez.
      expect(find.byType(RemiHome), findsOneWidget);
      expect(find.text('† | Hoy'), findsOneWidget);
      expect(find.text('Nada por aquí. Todo al día.'), findsOneWidget);
      expect(h.vault.keysUsed, hasLength(1));
      final key = h.vault.keysUsed.single;
      expect(key, hasLength(32));
      expect(key.toSet().length, greaterThan(8), reason: 'clave al azar, no constante');

      // Nada en claro: ni el PIN, ni el código, ni la clave de la base.
      final saved = [...h.secureStore.values.values, h.backup.value ?? ''].join('\n');
      expect(saved, isNot(contains(testPin)));
      expect(saved, isNot(contains(code)));
      expect(saved, isNot(contains(code.replaceAll('-', ''))));
      expect(saved, isNot(contains(base64Encode(key))));
      final hexKey = key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      expect(saved.toLowerCase(), isNot(contains(hexKey)));
      expect(h.backup.value, isNotNull, reason: 'el respaldo con el código existe');
    });

    testWidgets('un PIN fácil o que parece una fecha no se acepta; se recomiendan 8 dígitos', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);
      expect(find.text('Mejor 8 dígitos o más'), findsOneWidget);
      for (final (pin, why) in [
        ('123456', 'Ese PIN es muy fácil de adivinar. Prueba otro.'),
        ('150890', 'Ese PIN parece una fecha. Prueba otro.'),
        ('19900815', 'Ese PIN parece una fecha. Prueba otro.'),
      ]) {
        await typePin(tester, pin); // "Siguiente" vacía lo escrito
        await tapText(tester, 'Siguiente');
        expect(find.text(why), findsOneWidget, reason: pin);
        expect(find.text('Crea tu PIN'), findsOneWidget, reason: 'sigue en el primer paso');
      }
      expect(h.secureStore.values, isEmpty);
      expect(h.vault.sessions, isEmpty);
    });

    testWidgets('si el PIN repetido no coincide, vuelve a empezar y no abre nada', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);
      await typePin(tester, testPin);
      await tapText(tester, 'Siguiente');
      await typePin(tester, otherPin);
      await tapText(tester, 'Siguiente');
      expect(find.text('Crea tu PIN'), findsOneWidget);
      expect(find.text('Los PIN no coinciden. Vuelve a crearlo.'), findsOneWidget);
      expect(h.vault.keysUsed, isEmpty);
      expect(h.secureStore.values, isEmpty);
    });

    testWidgets('un código mal confirmado no guarda la llave ni abre la base', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);
      await typePin(tester, testPin);
      await tapText(tester, 'Siguiente');
      await typePin(tester, testPin);
      await tapText(tester, 'Siguiente');
      await tapText(tester, 'Ya lo anoté');
      await tester.enterText(find.byKey(const ValueKey('codigo')), '0000-0000-0000-0000-0000-0000');
      await tapText(tester, 'Confirmar');
      expect(find.text('El código no coincide. Revisa lo que anotaste.'), findsOneWidget);
      expect(h.vault.keysUsed, isEmpty);
      expect(h.secureStore.values, isEmpty);
      expect(h.backup.value, isNull);
    });
  });

  group('bloquear y desbloquear', () {
    testWidgets('el candado bloquea, cierra la base y el PIN la vuelve a abrir con la misma clave',
        (tester) async {
      final h = Harness(initial: [
        item('luz', 'Factura de la luz', due: day(0), type: ReminderType.factura, allDay: true, amountCents: 450000),
      ]);
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      expect(find.text('Factura de la luz'), findsWidgets);
      final first = h.vault.openSession!;

      await lockWithButton(tester);
      // Al bloquear: nada de los datos en pantalla, base cerrada y nadie escuchándola.
      expect(find.text('Factura de la luz'), findsNothing);
      expect(allVisibleText(tester), isNot(contains('luz')));
      expect(first.closed, isTrue);
      expect(first.activeListeners, 0, reason: 'al bloquear no queda nadie leyendo la base');
      expect(h.vault.isOpen, isFalse);
      expect(h.vault.keysGiven.single.every((b) => b == 0), isTrue,
          reason: 'al bloquear, la clave que recibió la app queda en ceros');

      await unlockWithPin(tester);
      expect(find.text('Factura de la luz'), findsWidgets);
      expect(h.vault.keysUsed, hasLength(2));
      expect(h.vault.keysUsed[1], h.vault.keysUsed[0]);
      expect(h.vault.sessions, hasLength(2));
    });

    testWidgets('"Bloquear" del menú de la bandeja bloquea (LockController)', (tester) async {
      final h = Harness();
      final shell = h.makeShell();
      await pumpApp(tester, h, withShell: true);
      await shell.init(const []);
      expect(h.tray!.menu.map((e) => e.label), ['Abrir', 'Bloquear', null, 'Salir']);

      // Bloqueado (configurando): no hace nada ni falla.
      h.tray!.select('Bloquear');
      await settle(tester);
      expect(find.text('Crea tu PIN'), findsOneWidget);

      await firstRunThroughUi(tester);
      expect(isUnlocked, isTrue);
      h.tray!.select('Bloquear');
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);

      await unlockWithPin(tester);
      expect(isUnlocked, isTrue);
      await shell.dispose();
    });

    testWidgets('se bloquea solo tras 5 minutos sin uso', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tester.pump(const Duration(minutes: 4));
      expect(isUnlocked, isTrue);
      await tester.pump(const Duration(minutes: 1, seconds: 1));
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);
    });

    testWidgets('se bloquea al minimizar', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final h = Harness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      moveLifecycle(tester, AppLifecycleState.hidden);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);
    });

    testWidgets('PIN incorrecto: avisa, espera creciente que sobrevive a cerrar Remi', (tester) async {
      final h = Harness(initial: [item('t', 'Llamar al banco', due: day(0, 23, 30))]);
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await lockWithButton(tester);

      await typePin(tester, wrongPin);
      await tapText(tester, 'Entrar');
      expect(find.text('PIN incorrecto. Te quedan 4 intentos antes de tener que esperar.'), findsOneWidget);
      for (var i = 0; i < 3; i++) {
        await typePin(tester, wrongPin);
        await tapText(tester, 'Entrar');
      }
      expect(find.text('PIN incorrecto. Te queda 1 intento antes de tener que esperar.'), findsOneWidget);
      await typePin(tester, wrongPin);
      await tapText(tester, 'Entrar');
      expect(find.text('PIN incorrecto.'), findsOneWidget);
      expect(find.text('Espera 0:30 para volver a intentar.'), findsOneWidget);
      final entrar = find.widgetWithText(FilledButton, 'Entrar');
      expect(tester.widget<FilledButton>(entrar).onPressed, isNull);
      expect(h.vault.isOpen, isFalse);

      // Cerrar y volver a abrir Remi no borra la espera.
      await closeApp(tester);
      h.security = h.newSecurity();
      await pumpApp(tester, h);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(find.text('Demasiados intentos.'), findsOneWidget);
      expect(find.text('Espera 0:30 para volver a intentar.'), findsOneWidget);

      // Pasa la espera: otro fallo pide esperar más (1 minuto).
      h.securityClock.advance(const Duration(seconds: 30));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Espera'), findsNothing);
      await typePin(tester, wrongPin);
      await tapText(tester, 'Entrar');
      expect(find.text('Espera 1:00 para volver a intentar.'), findsOneWidget);

      // Con el PIN correcto después de esperar, entra a los mismos datos.
      h.securityClock.advance(const Duration(minutes: 1));
      await tester.pump(const Duration(seconds: 1));
      await unlockWithPin(tester);
      expect(find.text('Llamar al banco'), findsWidgets);
    });
  });

  group('al bloquear no queda nada a la vista encima del bloqueo', () {
    List<Reminder> samples() => [
          item('marcos', 'Pagarle a Marcos Ruiz', due: day(1), type: ReminderType.debo, allDay: true,
              amountCents: 1234500, list: 'Dinero', notes: 'Nota privada del préstamo'),
        ];
    const secrets = ['Marcos', 'Ruiz', '12.345', '12345', 'Nota privada'];

    void expectLockedAndClean(WidgetTester tester) {
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      expect(find.text('Deshacer'), findsNothing);
      final text = allVisibleText(tester);
      for (final s in secrets) {
        expect(text, isNot(contains(s)), reason: 'después de bloquear no debe verse "$s"');
      }
    }

    testWidgets('PC: editor abierto (y el selector de fecha encima) + "Bloquear" de la bandeja (LockController)',
        (tester) async {
      final h = Harness(initial: samples());
      final shell = h.makeShell();
      await pumpApp(tester, h, withShell: true);
      await shell.init(const []);
      await firstRunThroughUi(tester);

      await tapText(tester, 'Editar');
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('12345'), findsOneWidget, reason: 'el monto está en el campo');
      await tester.tap(find.text('Fecha').last); // la fila "Fecha" (no el tipo)
      await settle(tester);
      expect(find.text('Elige la fecha'), findsOneWidget);

      h.tray!.select('Bloquear');
      await settle(tester);
      expectLockedAndClean(tester);
      expect(find.text('Elige la fecha'), findsNothing);
      expect(h.vault.isOpen, isFalse);

      // Al volver a entrar, la app funciona y no quedó ninguna ruta vieja.
      await unlockWithPin(tester);
      expect(find.byType(Dialog), findsNothing);
      await tapText(tester, 'Editar');
      expect(find.byType(Dialog), findsOneWidget);
      await shell.dispose();
    });

    testWidgets('PC: "Deshacer" a la vista + candado de la app: el SnackBar se va', (tester) async {
      final h = Harness(initial: samples());
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapCheckButton(tester, 'Pagarle a Marcos Ruiz');
      await waitSnack(tester);
      expect(find.text('Deshacer'), findsOneWidget);

      await lockWithButton(tester);
      expectLockedAndClean(tester);
      // Lo que se marcó sigue marcado (no se deshizo solo).
      expect((await h.vault.read('marcos'))!.status, ReminderStatus.hecho);
    });

    testWidgets('PC: diálogo "Posponer" abierto y bloqueo por 5 minutos sin uso', (tester) async {
      final h = Harness(initial: samples());
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Posponer');
      expect(find.text('Mañana'), findsOneWidget);
      await tester.pump(const Duration(minutes: 5, seconds: 1));
      await settle(tester);
      expectLockedAndClean(tester);
      expect(find.text('Mañana'), findsNothing);
      expect((await h.vault.read('marcos'))!.due, day(1), reason: 'no se pospuso nada');
    });

    testWidgets('celular: detalle abierto + "Bloquear" de la bandeja (LockController)', (tester) async {
      final h = Harness(initial: samples());
      final shell = h.makeShell();
      await pumpApp(tester, h, size: phoneSize, withShell: true);
      await shell.init(const []);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Pagarle a Marcos Ruiz');
      expect(find.text('Nota privada del préstamo'), findsOneWidget, reason: 'el detalle está abierto');
      expect(find.text(r'$ 12.345'), findsOneWidget);

      h.tray!.select('Bloquear');
      await settle(tester);
      expectLockedAndClean(tester);
      await shell.dispose();
    });

    testWidgets('celular: editor a pantalla completa abierto y se minimiza la app', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final h = Harness(initial: samples());
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Pagarle a Marcos Ruiz');
      await tapText(tester, 'Editar');
      expect(find.text('† | Editar'), findsOneWidget);

      moveLifecycle(tester, AppLifecycleState.hidden);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expectLockedAndClean(tester);
      expect(find.text('† | Editar'), findsNothing);

      await unlockWithPin(tester);
      expect(find.text('† | Hoy'), findsOneWidget, reason: 'vuelve a la raíz, sin el editor ni el detalle');
    });
  });

  group('Android (celular)', () {
    testWidgets('huella o PIN: la huella abre la misma base; "Bloquear ahora" en Ajustes', (tester) async {
      final bio = FakeBiometrics(nextOutcome: BiometricOutcome.canceled);
      final h = Harness(
        platform: SecurityPlatform.android,
        biometrics: bio,
        initial: [item('ibu', 'Ibuprofeno', due: day(0, 23, 0), type: ReminderType.medicina)],
      );
      await pumpApp(tester, h, size: phoneSize);
      expect(find.textContaining('con tu huella o tu rostro'), findsOneWidget);
      await firstRunThroughUi(tester);
      expect(find.text('Ibuprofeno'), findsWidgets);
      // En Android la clave queda en el Keystore para la huella (lo pide el plan).
      expect(h.secureStore.values.containsKey(SecurityService.dbKeyKey), isTrue);

      // "Bloquear ahora" en la pestaña Ajustes.
      await tapText(tester, 'Ajustes');
      await tapText(tester, 'Bloquear ahora');
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(find.text('Usa tu huella o escribe tu PIN'), findsOneWidget);
      expect(bio.calls, 0, reason: '"Bloquear ahora" no lanza la huella sola (decisión de la fase 4)');
      expect(h.vault.isOpen, isFalse);

      // Se toca el botón: cancelar no abre nada.
      await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
      await settle(tester);
      expect(bio.calls, 1);
      expect(h.vault.isOpen, isFalse, reason: 'cancelar la huella no abre nada');

      bio.nextOutcome = BiometricOutcome.success;
      await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
      await settle(tester);
      expect(isUnlocked, isTrue);
      expect(h.vault.keysUsed.last, h.vault.keysUsed.first);

      // Con el candado de arriba tampoco salta sola, y el PIN también abre.
      bio.nextOutcome = BiometricOutcome.failed;
      await lockWithButton(tester);
      expect(bio.calls, 2);
      await tester.tap(find.bySemanticsLabel('Usar huella o rostro'));
      await settle(tester);
      expect(find.text('No te reconoció. Usa tu PIN.'), findsOneWidget);
      await unlockWithPin(tester);
      expect(find.text('Ibuprofeno'), findsWidgets);
    });

    testWidgets('el bloqueo automático y abrir Remi siguen ofreciendo la huella solos', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final bio = FakeBiometrics(nextOutcome: BiometricOutcome.canceled);
      final h = Harness(platform: SecurityPlatform.android, biometrics: bio);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      moveLifecycle(tester, AppLifecycleState.paused);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(bio.calls, 1, reason: 'al minimizar, la huella se ofrece sola');

      await closeApp(tester);
      h.security = h.newSecurity();
      await pumpApp(tester, h, size: phoneSize);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(bio.calls, 2, reason: 'al abrir la app, también');
    });
  });

  group('recuperación', () {
    testWidgets('con el código se pone un PIN nuevo y se entra a los mismos datos', (tester) async {
      final h = Harness(initial: [
        item('alq', 'Alquiler de diciembre', due: day(2), type: ReminderType.factura, allDay: true, amountCents: 3000000),
      ]);
      await pumpApp(tester, h);
      final code = await firstRunThroughUi(tester);
      await lockWithButton(tester);

      await tapText(tester, '¿Olvidaste tu PIN?');
      expect(find.text('Recupera tu acceso'), findsOneWidget);

      // Código equivocado: no abre nada.
      await tester.enterText(find.byKey(const ValueKey('rec-codigo')), '0000-0000-0000-0000-0000-0000');
      await tester.enterText(find.byKey(const ValueKey('rec-pin')), otherPin);
      await tester.enterText(find.byKey(const ValueKey('rec-pin2')), otherPin);
      await tapText(tester, 'Guardar PIN nuevo');
      expect(find.text('El código no es correcto. Revisa lo que anotaste.'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);

      // Código correcto (en minúsculas y sin guiones también vale) y PIN nuevo.
      await tester.enterText(find.byKey(const ValueKey('rec-codigo')), code.toLowerCase().replaceAll('-', ' '));
      await tester.enterText(find.byKey(const ValueKey('rec-pin')), otherPin);
      await tester.enterText(find.byKey(const ValueKey('rec-pin2')), otherPin);
      await tapText(tester, 'Guardar PIN nuevo');
      expect(isUnlocked, isTrue);
      expect(find.text('Alquiler de diciembre'), findsWidgets);
      expect(h.vault.keysUsed.last, h.vault.keysUsed.first, reason: 'la misma clave de la base');

      // El PIN viejo ya no sirve; el nuevo sí.
      await lockWithButton(tester);
      await typePin(tester, testPin);
      await tapText(tester, 'Entrar');
      expect(find.textContaining('PIN incorrecto'), findsOneWidget);
      await unlockWithPin(tester, pin: otherPin);
      expect(find.text('Alquiler de diciembre'), findsWidgets);
    });

    testWidgets('si se perdió el almacenamiento seguro, el código recupera la llave', (tester) async {
      final h = Harness(initial: [item('doc', 'Renovar el pasaporte', due: day(3), type: ReminderType.documento, allDay: true)]);
      await pumpApp(tester, h);
      final code = await firstRunThroughUi(tester);
      await closeApp(tester);

      // Se borró el almacenamiento seguro (por ejemplo, otro usuario de Windows).
      h.secureStore.values.clear();
      h.security = h.newSecurity();
      await pumpApp(tester, h);
      expect(find.textContaining('No encontramos la llave de Remi'), findsOneWidget);
      expect(find.text('Volver'), findsNothing);
      await tester.enterText(find.byKey(const ValueKey('rec-codigo')), code);
      await tester.enterText(find.byKey(const ValueKey('rec-pin')), otherPin);
      await tester.enterText(find.byKey(const ValueKey('rec-pin2')), otherPin);
      await tapText(tester, 'Guardar PIN nuevo');
      expect(find.text('Renovar el pasaporte'), findsWidgets);
      expect(h.vault.keysUsed.last, h.vault.keysUsed.first);
    });
  });
}
