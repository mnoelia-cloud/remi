// Fase 4, correcciones de la revisión: lo que pasa con Remi en segundo plano.
//
// En el celular, en segundo plano no se dibujan cuadros. Por eso aquí los
// resultados (selector, widget, aviso) se entregan SIN `pump`: solo
// `tester.idle()` (microtareas) y, para archivos reales, `runAsync`. Recién
// después llega `resumed` y se dibuja.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart' show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/app/remi_app.dart' show openDeviceRepository;
import 'package:remi/data/data.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/widget_port.dart' show kWidgetNewUri;
import 'package:remi/security/platform.dart';
import 'package:remi/sync/backup.dart';
import 'package:remi/ui/plan/plan_review_screen.dart';
import 'package:remi/ui/review/review_screen.dart';
import 'package:remi/ui/widgets/quick_add_field.dart';

import '../domain/payment_plan_test.dart' show table;
import 'comfort_photo_flow_test.dart' show FakeFile, FakeFilePicker, FakePicker, fakeMlKit;
import 'flow_harness.dart';

const String lockedText = 'Remi está bloqueado';
const String password = 'clave-inventada-1';

Finder get quickDialog => find.widgetWithText(AlertDialog, 'Anotar');

/// Solo la pantalla de bloqueo: ni rutas, ni diálogos, ni avisos encima (y
/// tampoco una pantalla vacía).
void expectOnlyLock(WidgetTester tester) {
  expect(tester.takeException(), isNull);
  expect(find.text(lockedText), findsOneWidget);
  expect(find.byType(Dialog), findsNothing);
  expect(find.byType(BottomSheet), findsNothing);
  expect(find.byType(SnackBar), findsNothing);
  expect(find.byType(PlanReviewScreen), findsNothing);
  expect(tester.state<NavigatorState>(find.byType(Navigator).first).canPop(), isFalse);
}

/// Entrega lo pendiente sin dibujar ningún cuadro.
Future<void> noPump(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.idle();
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
  }
  await tester.idle();
}

void main() {
  late Directory dir;

  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() => dir = Directory.systemTemp.createTempSync('remi_fondo_'));

  tearDown(() async {
    for (var i = 0; i < 40; i++) {
      try {
        dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  group('(a) selector de foto más largo que el plazo, resultado antes de "resumed"', () {
    for (final (label, button) in [('cámara', 'Sacar una foto'), ('galería', 'Elegir de la galería')]) {
      testWidgets('$label: la base se cierra en el acto y no queda nada encima del bloqueo', (tester) async {
        addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
        final picker = FakePicker(dir)..hold = Completer<void>();
        ImagePickerPlatform.instance = picker;
        fakeMlKit(tester, table(3), []);
        final h = Harness(platform: SecurityPlatform.android);
        await pumpApp(tester, h, size: phoneSize);
        await firstRunThroughUi(tester);
        await phoneTab(tester, 'Dinero');
        await tapFinder(tester, find.text('Plan de pagos desde una foto'));
        await tapFinder(tester, find.text(button), real: true);
        expect(picker.calls, hasLength(1));

        moveLifecycle(tester, AppLifecycleState.paused);
        await tester.idle();
        expect(h.vault.isOpen, isTrue, reason: 'con el selector abierto y dentro del plazo no bloquea');

        h.securityClock.advance(const Duration(minutes: 3));
        picker.hold!.complete();
        await noPump(tester);
        expect(h.vault.isOpen, isFalse, reason: 'cerrada antes de volver y de dibujar');
        expect(File(picker.lastPath!).existsSync(), isFalse, reason: 'la foto no queda en disco');

        moveLifecycle(tester, AppLifecycleState.resumed);
        await settle(tester);
        expectOnlyLock(tester);
        expect(h.vault.isOpen, isFalse);

        await unlockWithPin(tester);
        expect(h.vault.isOpen, isTrue);
        expect(find.byType(PlanReviewScreen), findsNothing);
        expect((await h.vault.all()).where((r) => !r.deleted), isEmpty);
      });
    }
  });

  group('(b) respaldo: guardar o elegir el archivo más largo que el plazo', () {
    late FakeFilePicker files;
    RemiStore? opened;

    Future<RemiStore> open(List<int> key) async => opened = await openDeviceRepository(key, path: p.join(dir.path, 'remi.db'));

    Future<Harness> start(WidgetTester tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      FlutterSecureStorage.setMockInitialValues({});
      files = FakeFilePicker();
      final before = FilePickerPlatform.instance;
      FilePickerPlatform.instance = files;
      addTearDown(() => FilePickerPlatform.instance = before);
      final h = Harness(platform: SecurityPlatform.android);
      await pumpApp(tester, h, size: phoneSize, openRepository: open);
      await firstRunThroughUi(tester, real: true);
      await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));
      await pumpFuture(tester, opened!.save(item('r1', 'Turno inventado', due: day(2, 10))), realIo: true);
      await phoneTab(tester, 'Ajustes', real: true);
      await pumpUntilFound(tester, find.text('Restaurar'));
      return h;
    }

    Future<void> startSave(WidgetTester tester) async {
      await tapFinder(tester, find.text('Crear respaldo'), real: true);
      await tester.enterText(field('Contraseña del respaldo (mínimo 10 caracteres)'), password);
      await tester.enterText(field('Repite la contraseña'), password);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
      await pumpUntil(tester, () => files.saves == 1, maxRounds: 2000, what: 'que se abra el selector');
    }

    Future<void> expectClosed(WidgetTester tester, RemiStore repo) async {
      // No vale el TestFailure de "no terminó a tiempo": tiene que fallar la base.
      await expectLater(pumpFuture(tester, repo.allIncludingDeleted(), realIo: true), throwsA(isNot(isA<TestFailure>())));
    }

    Future<void> finish(WidgetTester tester) async {
      await closeApp(tester);
      await pumpRealIo(tester, rounds: 10);
    }

    testWidgets('guardar, pasado el plazo: bloqueo limpio (sin pantalla vacía) y luego todo funciona', (tester) async {
      final h = await start(tester);
      files.holdSave = Completer<void>();
      await startSave(tester);
      final first = opened!;

      moveLifecycle(tester, AppLifecycleState.paused);
      h.securityClock.advance(const Duration(minutes: 3));
      files.holdSave!.complete();
      await noPump(tester, rounds: 10);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expectOnlyLock(tester);
      await expectClosed(tester, first);

      await unlockWithPin(tester, real: true);
      await phoneTab(tester, 'Hoy', real: true);
      await pumpUntilFound(tester, find.text('Turno inventado'));
      expect(quickDialog, findsNothing);
      await finish(tester);
    });

    testWidgets('guardar dentro del plazo, resultado antes de "resumed": no bloquea y avisa', (tester) async {
      final h = await start(tester);
      files.holdSave = Completer<void>();
      await startSave(tester);

      moveLifecycle(tester, AppLifecycleState.paused);
      h.securityClock.advance(const Duration(minutes: 1));
      files.holdSave!.complete();
      await noPump(tester);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await pumpUntilFound(tester, find.textContaining('Respaldo guardado'));
      expect(find.text(lockedText), findsNothing);
      expect(files.saved, isNotEmpty);
      await finish(tester);
    });

    testWidgets('elegir archivo para restaurar, pasado el plazo: bloqueo limpio', (tester) async {
      final h = await start(tester);
      final bytes = await tester.runAsync(() async {
        final old = InMemoryReminderRepository(deviceId: 'viejo', initial: [
          item('r2', 'Otro turno inventado', due: day(3, 10)),
        ]);
        return createBackup(old, password);
      });
      files
        ..file = FakeFile('remi-inventado.remibak', Uint8List.fromList(bytes!))
        ..hold = Completer<void>();
      await tapFinder(tester, find.text('Restaurar'), real: true);
      await tapFinder(tester, find.text('Elegir archivo .remibak'), real: true);
      expect(files.picks, 1);
      final first = opened!;

      moveLifecycle(tester, AppLifecycleState.paused);
      h.securityClock.advance(const Duration(minutes: 3));
      files.hold!.complete();
      await noPump(tester);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expectOnlyLock(tester);
      await expectClosed(tester, first);

      await unlockWithPin(tester, real: true);
      await phoneTab(tester, 'Hoy', real: true);
      await pumpUntilFound(tester, find.text('Turno inventado'));
      expect(find.text('Otro turno inventado'), findsNothing, reason: 'no se restauró nada');
      await finish(tester);
    });
  });

  group('(c) widget y aviso del domingo con Remi recién minimizado', () {
    Future<Harness> usedAndMinimized(WidgetTester tester, {FakeWidgetPort? widget, bool review = false}) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final h = Harness(
        platform: SecurityPlatform.android,
        widgetPort: widget,
        weeklyReview: review,
        initial: [item('v', 'Pagar el cable', due: day(-1), allDay: true)],
      );
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      // Usar Remi: otra pestaña y de vuelta.
      await phoneTab(tester, 'Dinero');
      await phoneTab(tester, 'Hoy');
      moveLifecycle(tester, AppLifecycleState.paused);
      return h;
    }

    for (final tapAfterResumed in [false, true]) {
      final when = tapAfterResumed ? 'justo después de "resumed"' : 'antes de "resumed"';

      testWidgets('(+) del widget $when, sin cuadros: "Anotar" se abre una sola vez', (tester) async {
        final port = FakeWidgetPort();
        final h = await usedAndMinimized(tester, widget: port);
        if (tapAfterResumed) moveLifecycle(tester, AppLifecycleState.resumed);
        port.taps.add(Uri.parse(kWidgetNewUri));
        await noPump(tester);
        if (!tapAfterResumed) moveLifecycle(tester, AppLifecycleState.resumed);
        await settle(tester);
        expectOnlyLock(tester);

        await unlockWithPin(tester);
        expect(quickDialog, findsOneWidget);
        await tapFinder(tester, inAlert(find.text('Cancelar')));
        expect(quickDialog, findsNothing, reason: 'no había otro debajo');

        await lockWithButton(tester);
        await unlockWithPin(tester);
        expect(quickDialog, findsNothing, reason: 'no se entrega de nuevo');
        expect(h.vault.isOpen, isTrue);
      });

      testWidgets('aviso del domingo $when, sin cuadros: la Revisión se abre una sola vez', (tester) async {
        final h = await usedAndMinimized(tester, review: true);
        if (tapAfterResumed) moveLifecycle(tester, AppLifecycleState.resumed);
        h.notifyPlatform.tap(const ParsedResponse(ResponseKind.revision));
        await noPump(tester);
        if (!tapAfterResumed) moveLifecycle(tester, AppLifecycleState.resumed);
        await settle(tester);
        expectOnlyLock(tester);
        expect(find.byType(ReviewScreen), findsNothing);

        await unlockWithPin(tester);
        expect(find.byType(ReviewScreen), findsOneWidget);
        await tapFinder(tester, find.byTooltip('Volver'));
        expect(find.byType(ReviewScreen), findsNothing, reason: 'no había otra debajo');

        await lockWithButton(tester);
        await unlockWithPin(tester);
        expect(find.byType(ReviewScreen), findsNothing, reason: 'no se entrega de nuevo');
      });
    }
  });

  group('(d) bloqueo en segundo plano', () {
    testWidgets('la base queda cerrada sin dibujar nada y al desbloquear todo funciona (3 veces)', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final h = Harness(platform: SecurityPlatform.android);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      for (var i = 1; i <= 3; i++) {
        final session = h.vault.openSession!;
        moveLifecycle(tester, AppLifecycleState.paused);
        await tester.idle();
        expect(session.closed, isTrue, reason: 'vuelta $i: cerrada en el acto');
        final used = session.calls.length;

        moveLifecycle(tester, AppLifecycleState.resumed);
        await settle(tester);
        expectOnlyLock(tester);
        // Las pantallas sueltan sus escuchas al desmontarse (primer cuadro).
        expect(session.activeListeners, 0, reason: 'vuelta $i: nadie sigue escuchando');
        expect(session.calls.length, used, reason: 'vuelta $i: no se toca tras cerrar');

        await unlockWithPin(tester);
        expect(h.vault.openSession, isNot(session));
        final input = find.descendant(of: find.byType(QuickAddField), matching: find.byType(TextField));
        await tester.enterText(input, 'Regar vuelta $i mañana');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await settle(tester);
        await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
        expect((await h.vault.all()).where((r) => !r.deleted), hasLength(i));
        expect(h.scheduledFor((await h.vault.all()).last.id), isNotEmpty);
      }
    });

    testWidgets('con la base cifrada real: se cierra, se vuelve a abrir y conserva lo guardado', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      FlutterSecureStorage.setMockInitialValues({});
      final repos = <RemiStore>[];
      Future<RemiStore> open(List<int> key) async {
        final repo = await openDeviceRepository(key, path: p.join(dir.path, 'remi.db'));
        repos.add(repo);
        return repo;
      }

      final h = Harness(platform: SecurityPlatform.android);
      await pumpApp(tester, h, size: phoneSize, openRepository: open);
      await firstRunThroughUi(tester, real: true);
      await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));

      for (var i = 1; i <= 3; i++) {
        final repo = repos.last;
        await pumpFuture(tester, repo.save(item('r$i', 'Dato inventado $i', due: day(1, 9))), realIo: true);
        await pumpUntilFound(tester, find.text('Dato inventado $i'));
        moveLifecycle(tester, AppLifecycleState.paused);
        await noPump(tester, rounds: 10);
        await expectLater(
            pumpFuture(tester, repo.allIncludingDeleted(), realIo: true), throwsA(isNot(isA<TestFailure>())),
            reason: 'vuelta $i: la base anterior quedó cerrada');
        moveLifecycle(tester, AppLifecycleState.resumed);
        await settle(tester);
        expectOnlyLock(tester);
        await unlockWithPin(tester, real: true);
        await pumpUntilFound(tester, find.text('Dato inventado $i'));
        expect(repos, hasLength(i + 1));
      }
      await closeApp(tester);
      await pumpRealIo(tester, rounds: 10);
    });
  });
}
