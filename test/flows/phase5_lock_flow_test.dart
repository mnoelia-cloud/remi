// Fase 5 con la base cifrada real (dueño: qa-tester): bloquear con la
// sincronización creada no deja errores y el respaldo desde la pantalla sigue
// andando (ahora cifra en otro isolate). No se enciende "Aceptar
// sincronización": abriría un puerto y anunciaría en la red de esta PC.
@Timeout(Duration(minutes: 6))
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart' show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/app/remi_app.dart' show openDeviceRepository;
import 'package:remi/data/data.dart';
import 'package:remi/domain/doses.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/sync/backup.dart';

import 'comfort_photo_flow_test.dart' show FakeFile, FakeFilePicker;
import 'flow_harness.dart';

const _password = 'clave-inventada-1';
final _photo = List<int>.generate(4000, (i) => (i * 7) & 0xff);

void main() {
  late Directory dir;
  RemiStore? opened;

  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() => dir = Directory.systemTemp.createTempSync('remi_f5_'));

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

  Future<RemiStore> open(List<int> key) async =>
      opened = await openDeviceRepository(key, path: p.join(dir.path, 'remi.db'));

  /// Medicina con una toma y stock, y un documento con foto.
  Future<void> seed(WidgetTester tester) async {
    final repo = opened!;
    Future<void> io(Future<Object?> f) => pumpFuture(tester, f, realIo: true);
    await io(repo.save(Reminder(
      id: 'med',
      type: ReminderType.medicina,
      title: 'Pastilla inventada',
      due: day(1, 8),
      updatedAt: DateTime.utc(2026),
      repeat: const RepeatRule(freq: RepeatFreq.diaria),
      doseTimes: const [8 * 60, 20 * 60],
    )));
    await io(repo.addStock('med', 20));
    await io(repo.takeDose('med', at: day(1, 8)));
    await io(repo.save(item('doc', 'Carnet inventado', due: day(40), allDay: true, type: ReminderType.documento)));
    await io(repo.addAttachment(reminderId: 'doc', bytes: _photo));
  }

  Future<Harness> start(WidgetTester tester, {required bool phone}) async {
    addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
    FlutterSecureStorage.setMockInitialValues({});
    final h = Harness(platform: phone ? SecurityPlatform.android : SecurityPlatform.windows);
    await pumpApp(tester, h, size: phone ? phoneSize : pcSize, openRepository: open);
    await firstRunThroughUi(tester, real: true);
    await pumpUntilFound(tester, find.byTooltip('Bloquear Remi'));
    return h;
  }

  /// Abre "Sincronización y respaldo" y espera a que exista la sincronización.
  Future<void> openSync(WidgetTester tester, {required bool phone}) async {
    if (phone) {
      await phoneTab(tester, 'Ajustes', real: true);
    } else {
      // El botón aparece cuando la sincronización termina de crearse.
      await pumpUntilFound(tester, find.bySemanticsLabel('Sincronización y respaldo'));
      await tapFinder(tester, find.bySemanticsLabel('Sincronización y respaldo'), real: true);
    }
    await pumpUntilFound(tester, find.text('Crear respaldo'));
    await pumpUntilFound(tester, find.textContaining('Emparejar '));
  }

  Future<void> finish(WidgetTester tester) async {
    await closeApp(tester);
    await pumpRealIo(tester, rounds: 10);
    expect(tester.takeException(), isNull);
  }

  Future<void> expectCleanLock(WidgetTester tester, RemiStore repo) async {
    await pumpRealIo(tester, rounds: 20);
    expect(tester.takeException(), isNull);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect(find.byType(Dialog), findsNothing);
    await expectLater(pumpFuture(tester, repo.allIncludingDeleted(), realIo: true), throwsA(isNot(isA<TestFailure>())),
        reason: 'la base quedó cerrada');
  }

  testWidgets('celular: bloquear en segundo plano con la sincronización a la vista, 3 veces', (tester) async {
    await start(tester, phone: true);
    await seed(tester);
    for (var i = 0; i < 3; i++) {
      await openSync(tester, phone: true);
      final repo = opened!;
      moveLifecycle(tester, AppLifecycleState.paused);
      await pumpRealIo(tester, rounds: 10);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      await expectCleanLock(tester, repo);
      await unlockWithPin(tester, real: true);
      await pumpUntilFound(tester, find.byTooltip('Bloquear Remi'));
    }
    await finish(tester);
  });

  testWidgets('PC: bloquear con el candado, recién abierta y después de ver la sincronización', (tester) async {
    await start(tester, phone: false);
    for (var i = 0; i < 4; i++) {
      // Vueltas pares: se bloquea sin esperar a que termine de crearse.
      if (i.isOdd) {
        await openSync(tester, phone: false);
        await tapFinder(tester, find.byTooltip('Cerrar'), real: true);
      }
      final repo = opened!;
      await lockWithButton(tester);
      await expectCleanLock(tester, repo);
      await unlockWithPin(tester, real: true);
      await pumpUntilFound(tester, find.byTooltip('Bloquear Remi'));
    }
    await finish(tester);
  });

  group('respaldo desde la pantalla', () {
    late FakeFilePicker files;

    setUp(() {
      files = FakeFilePicker();
      final before = FilePickerPlatform.instance;
      FilePickerPlatform.instance = files;
      addTearDown(() => FilePickerPlatform.instance = before);
    });

    Future<void> fillAndCreate(WidgetTester tester) async {
      await tapFinder(tester, find.text('Crear respaldo'), real: true);
      await tester.enterText(field('Contraseña del respaldo (mínimo 10 caracteres)'), _password);
      await tester.enterText(field('Repite la contraseña'), _password);
      await settle(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Crear y guardar'));
      await tester.pump();
    }

    for (final phone in [true, false]) {
      final label = phone ? 'celular' : 'PC';
      testWidgets('$label: guarda un archivo con tomas y fotos y se restaura desde la pantalla', (tester) async {
        await start(tester, phone: phone);
        await seed(tester);
        await openSync(tester, phone: phone);

        await fillAndCreate(tester);
        await pumpUntilFound(tester, find.textContaining('Respaldo guardado'), maxRounds: 3000);
        expect(files.saves, 1);
        final bytes = files.saved!;
        expect(String.fromCharCodes(bytes), isNot(contains('inventad')), reason: 'va cifrado');

        final other = InMemoryReminderRepository(deviceId: 'otro');
        await tester.runAsync(() => restoreBackup(other, bytes, _password));
        final meds = (await tester.runAsync(() => other.watchDoses(reminderId: 'med').first))!;
        expect(stockRemaining('med', meds), 19);
        final photos = (await tester.runAsync(() => other.watchAttachments(reminderId: 'doc').first))!;
        expect(photos.single.bytes, _photo);

        // Restaurarlo sobre la misma base no cambia nada.
        files.file = FakeFile('remi-inventado.remibak', bytes);
        await tapFinder(tester, find.text('Restaurar'), real: true);
        await tapFinder(tester, find.text('Elegir archivo .remibak'), real: true);
        await tester.enterText(field('Contraseña del respaldo'), _password);
        await settle(tester);
        await tester.tap(find.widgetWithText(FilledButton, 'Restaurar').last);
        await pumpUntilFound(tester, find.text('Respaldo restaurado'), maxRounds: 3000);
        expect(find.textContaining(' 0 se agregaron o actualizaron'), findsOneWidget);
        await tapFinder(tester, find.text('Listo'), real: true);
        await finish(tester);
      });
    }

    testWidgets('bloquear mientras se prepara el respaldo: sin errores y no abre el selector', (tester) async {
      await start(tester, phone: true);
      await seed(tester);
      await openSync(tester, phone: true);
      final repo = opened!;
      await fillAndCreate(tester);
      expect(find.textContaining('Preparando el respaldo'), findsOneWidget);

      moveLifecycle(tester, AppLifecycleState.paused);
      await pumpRealIo(tester, rounds: 10);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      await expectCleanLock(tester, repo);
      // El cifrado sigue en su isolate: se le da tiempo a terminar.
      await pumpRealIo(tester, rounds: 120);
      expect(tester.takeException(), isNull);
      expect(files.saves, 0);
      await unlockWithPin(tester, real: true);
      await finish(tester);
    });
  });
}
