// Fase 4, de punta a punta con RemiApp: plan de pagos desde una foto, pausa del
// bloqueo mientras está abierto el selector y restaurar un respaldo en Android.
//
// RemiApp no deja inyectar el lector ni el selector de archivos, así que se usan
// los reales (MlKitPhotoReader, FilePickerBackupFiles) con la plataforma falsa:
// image_picker y file_picker de mentira y el canal de ML Kit respondiendo una
// tabla INVENTADA. Los archivos temporales son reales, en una carpeta propia.
@Timeout(Duration(minutes: 4))
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart' show FlutterSecureStorage;
import 'package:flutter_test/flutter_test.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/app/remi_app.dart' show openDeviceRepository;
import 'package:remi/data/data.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/sync/backup.dart';
import 'package:remi/ui/plan/plan_review_screen.dart';

import '../domain/payment_plan_test.dart' show replace, table;
import 'flow_harness.dart';

/// PNG de 1×1: basta para que se pueda girar.
final Uint8List _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

class FakePicker extends ImagePickerPlatform {
  FakePicker(this.dir);

  final Directory dir;
  final List<ImageSource> calls = [];

  /// Con esto puesto, el selector queda "abierto" hasta completarlo.
  Completer<void>? hold;
  bool cancel = false;
  String? lastPath;

  @override
  Future<XFile?> getImageFromSource({
    required ImageSource source,
    ImagePickerOptions options = const ImagePickerOptions(),
  }) async {
    calls.add(source);
    await hold?.future;
    if (cancel) return null;
    lastPath = p.join(dir.path, 'foto${calls.length}.png');
    File(lastPath!).writeAsBytesSync(_png);
    return XFile(lastPath!);
  }
}

final class FakeFile extends PlatformFile {
  FakeFile(this.name, this.bytes);

  @override
  final String name;
  final Uint8List bytes;

  @override
  Uri get uri => Uri.parse('content://falso/$name');
  @override
  Never get xFile => throw UnimplementedError();
  @override
  int? lengthSync() => bytes.length;
  @override
  Future<int?> length() async => bytes.length;
  @override
  Future<Uint8List> readAsBytes() async => bytes;
  @override
  Stream<Uint8List> readAsByteStream() => Stream.value(bytes);
}

class FakeFilePicker extends FilePickerPlatform {
  FakeFile? file;
  Completer<void>? hold;
  int picks = 0;

  /// Guardar: el selector queda "abierto" hasta completar [holdSave].
  Completer<void>? holdSave;
  int saves = 0;
  Uint8List? saved;

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    saves++;
    await holdSave?.future;
    saved = bytes;
    return Uri.parse('content://falso/$fileName');
  }

  @override
  Future<PlatformFile?> pickFile({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    picks++;
    await hold?.future;
    return file;
  }
}

const _mlKit = MethodChannel('google_mlkit_text_recognizer');

/// Responde al canal de ML Kit con las palabras de [words].
void fakeMlKit(WidgetTester tester, List<dynamic> words, List<String> read) {
  Map<String, double> rect(dynamic w) => {'left': w.left, 'top': w.top, 'right': w.right, 'bottom': w.bottom};
  Map<String, Object?> base(dynamic w) =>
      {'text': w.text, 'rect': rect(w), 'recognizedLanguages': <String>[], 'points': <Object>[]};
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_mlKit, (call) async {
    if (call.method != 'vision#startTextRecognizer') return null;
    read.add((call.arguments as Map)['imageData']['path'] as String);
    return <String, Object?>{
      'text': '',
      'blocks': [
        for (final w in words)
          {
            ...base(w),
            'lines': [
              {
                ...base(w),
                'elements': [
                  {...base(w), 'symbols': <Object>[]},
                ],
              },
            ],
          },
      ],
    };
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(_mlKit, null));
}

Finder get review => find.byType(PlanReviewScreen);

void main() {
  late Directory dir;
  late FakePicker picker;

  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('remi_foto_');
    picker = FakePicker(dir);
    ImagePickerPlatform.instance = picker;
  });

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

  // La tabla inventada tiene fechas fijas (20/12/2026 en adelante): el reloj de
  // la app y de los avisos también es fijo, para no depender del día en que se
  // corre.
  Harness android({DateTime? now}) =>
      Harness(platform: SecurityPlatform.android, people: [person('carla', 'Carla')])
        ..clock.jumpTo(now ?? DateTime(2026, 12, 1, 10));

  Future<void> openMoneyPlan(WidgetTester tester, Harness h) async {
    addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
    await pumpApp(tester, h, size: phoneSize, appClock: h.clock.call);
    await firstRunThroughUi(tester);
    await phoneTab(tester, 'Dinero');
    await tapFinder(tester, find.text('Plan de pagos desde una foto'));
  }

  Future<List<Reminder>> cuotas(Harness h) async =>
      [for (final r in await h.vault.all()) if (r.title.contains('(cuota') && !r.deleted) r]
        ..sort((a, b) => a.due.compareTo(b.due));

  Future<void> waitRead(WidgetTester tester) async {
    await pumpUntilFound(tester, find.text('Cuotas (toca una para corregirla)'));
    await settle(tester);
  }

  group('plan de pagos desde una foto', () {
    testWidgets('tabla buena: crea una "Debo" por cuota, borra la foto y Deshacer quita todas', (tester) async {
      final h = android();
      final read = <String>[];
      fakeMlKit(tester, table(3), read);
      await openMoneyPlan(tester, h);
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      await waitRead(tester);

      expect(picker.calls, [ImageSource.camera]);
      expect(read, hasLength(1), reason: 'si cuadra derecha no hace falta girar');
      expect(File(picker.lastPath!).existsSync(), isFalse, reason: 'la foto de la cámara se borra');
      expect(await cuotas(h), isEmpty, reason: 'nada se guarda sin revisar');

      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Carla'));
      await tapFinder(tester, find.text('Crear 3 cuotas'));
      final list = await cuotas(h);
      expect(list.map((r) => r.due), [DateTime(2026, 12, 20), DateTime(2027, 1, 20), DateTime(2027, 2, 20)]);
      expect(list.map((r) => r.amountCents), [3270000, 3180000, 3090000]);
      expect(list.every((r) => r.type == ReminderType.debo && r.currency == 'ARS' && r.personId == 'carla'), isTrue);
      expect(list.first.title, 'Préstamo (cuota 1/3)');
      expect(h.scheduledFor(list.last.id), isNotEmpty);

      expect(find.text('Se crearon 3 cuotas'), findsOneWidget);
      await waitSnack(tester);
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect(await cuotas(h), isEmpty);
      for (final r in list) {
        expect(h.scheduledFor(r.id), isEmpty, reason: 'sin avisos de lo deshecho');
      }
    });

    testWidgets('una fila mala: se marca, se pide confirmar y las copias giradas se borran', (tester) async {
      final h = android();
      final read = <String>[];
      fakeMlKit(tester, replace(table(3), '31.800,00', '37.800,00'), read);
      await openMoneyPlan(tester, h);
      await tapFinder(tester, find.text('Elegir de la galería'), real: true);
      await waitRead(tester);

      expect(picker.calls, [ImageSource.gallery]);
      expect(read.length, greaterThan(1), reason: 'con problemas prueba girada');
      expect(dir.listSync(), isEmpty, reason: 'no quedan temporales');
      expect(find.text('Capital más interés no da la cuota'), findsOneWidget);
      expect(find.text('La suma de las cuotas no coincide con el total'), findsOneWidget);

      await tapFinder(tester, find.text('Crear 3 cuotas'));
      expect(find.text('Hay cosas que no cuadran'), findsOneWidget);
      await tapFinder(tester, find.text('Seguir revisando'));
      expect(await cuotas(h), isEmpty);
      await tapFinder(tester, find.text('Crear 3 cuotas'));
      await tapFinder(tester, find.text('Crear igual'));
      expect((await cuotas(h)).map((r) => r.amountCents), [3270000, 3780000, 3090000]);
    });

    Future<Harness> reviewAt(WidgetTester tester, DateTime now) async {
      final h = android(now: now);
      fakeMlKit(tester, table(3), []);
      await openMoneyPlan(tester, h);
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      await waitRead(tester);
      await tapFinder(tester, find.text('Crear 3 cuotas'));
      // Meses después, la fecha del préstamo ya se ve rara y antes pregunta eso.
      if (find.text('Hay cosas que no cuadran').evaluate().isNotEmpty) {
        await tapFinder(tester, find.text('Crear igual'));
      }
      expect(find.text('Cuotas ya vencidas'), findsOneWidget);
      expect(await cuotas(h), isEmpty, reason: 'primero pregunta');
      return h;
    }

    testWidgets('cuotas vencidas: "Seguir revisando" no guarda; "Omitir vencidas" crea solo las futuras',
        (tester) async {
      final h = await reviewAt(tester, DateTime(2027, 1, 25, 10));
      expect(find.textContaining('2 cuotas ya vencieron (antes de hoy)'), findsOneWidget);

      await tapFinder(tester, find.text('Seguir revisando'));
      expect(review, findsOneWidget);
      expect(await cuotas(h), isEmpty);

      await tapFinder(tester, find.text('Crear 3 cuotas'));
      await tapFinder(tester, find.text('Omitir vencidas'));
      final list = await cuotas(h);
      expect(list.map((r) => r.due), [DateTime(2027, 2, 20)]);
      expect(list.single.title, 'Préstamo (cuota 3/3)');
      expect(find.text('Se creó 1 cuota'), findsOneWidget);
      expect(h.scheduledFor(list.single.id), isNotEmpty);
    });

    testWidgets('cuotas vencidas: "Crear todas" crea las tres', (tester) async {
      final h = await reviewAt(tester, DateTime(2027, 1, 25, 10));
      await tapFinder(tester, find.text('Crear todas'));
      expect((await cuotas(h)).map((r) => r.due),
          [DateTime(2026, 12, 20), DateTime(2027, 1, 20), DateTime(2027, 2, 20)]);
      expect(find.text('Se crearon 3 cuotas'), findsOneWidget);
    });

    testWidgets('todas vencidas: no ofrece omitir', (tester) async {
      final h = await reviewAt(tester, DateTime(2027, 6, 1, 10));
      expect(find.textContaining('3 cuotas ya vencieron'), findsOneWidget);
      expect(find.text('Omitir vencidas'), findsNothing);
      await tapFinder(tester, find.text('Crear todas'));
      expect(await cuotas(h), hasLength(3));
    });

    testWidgets('bloquear durante la revisión no guarda nada', (tester) async {
      final h = android();
      fakeMlKit(tester, table(3), []);
      await openMoneyPlan(tester, h);
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      await waitRead(tester);
      moveLifecycle(tester, AppLifecycleState.paused);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(review, findsNothing);
      expect(await cuotas(h), isEmpty);
    });

    testWidgets('en Windows no aparece el botón', (tester) async {
      final h = android();
      await pumpApp(tester, h, size: pcSize);
      await firstRunThroughUi(tester);
      await tapFinder(tester, find.text('Deudas'));
      expect(find.text('Plan de pagos desde una foto'), findsNothing);
    }, variant: TargetPlatformVariant.only(TargetPlatform.windows));
  });

  group('pausa del bloqueo con el selector abierto', () {
    Future<Harness> openPicker(WidgetTester tester) async {
      final h = android();
      fakeMlKit(tester, table(3), []);
      await openMoneyPlan(tester, h);
      picker.hold = Completer<void>();
      await tapFinder(tester, find.text('Sacar una foto'), real: true);
      expect(picker.calls, hasLength(1));
      moveLifecycle(tester, AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 1));
      return h;
    }

    testWidgets('volver antes del plazo no bloquea; después, minimizar sí', (tester) async {
      final h = await openPicker(tester);
      h.securityClock.advance(const Duration(seconds: 90));
      moveLifecycle(tester, AppLifecycleState.resumed);
      picker.hold!.complete();
      await waitRead(tester);
      expect(find.text('Remi está bloqueado'), findsNothing);
      expect(review, findsOneWidget);
      expect(h.vault.isOpen, isTrue);

      moveLifecycle(tester, AppLifecycleState.paused);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget, reason: 'la pausa se levantó');
    });

    testWidgets('el resultado llega antes que "resumed": tampoco bloquea', (tester) async {
      final h = await openPicker(tester);
      picker.hold!.complete();
      await pumpRealIo(tester, rounds: 2);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await waitRead(tester);
      expect(review, findsOneWidget);
      expect(h.vault.isOpen, isTrue);
    });

    testWidgets('pasado el plazo (al volver) se bloquea y la foto se borra igual', (tester) async {
      final h = await openPicker(tester);
      h.securityClock.advance(const Duration(minutes: 2, seconds: 1));
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);
      picker.hold!.complete();
      await pumpRealIo(tester, rounds: 10);
      expect(File(picker.lastPath!).existsSync(), isFalse, reason: 'la foto no queda en disco');
      expect(review, findsNothing);
      expect(await cuotas(h), isEmpty);
    });

    testWidgets('pasado el plazo sin volver, se bloquea solo', (tester) async {
      final h = await openPicker(tester);
      await tester.pump(const Duration(minutes: 2, seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(h.vault.isOpen, isFalse);
      picker.hold!.complete();
      await pumpRealIo(tester);
    });
  });

  testWidgets('restaurar un respaldo en Android: el selector de archivos no bloquea y los datos llegan', (tester) async {
    addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
    FlutterSecureStorage.setMockInitialValues({});
    final files = FakeFilePicker();
    final before = FilePickerPlatform.instance;
    FilePickerPlatform.instance = files;
    addTearDown(() => FilePickerPlatform.instance = before);

    const password = 'clave-inventada-1';
    final bytes = await tester.runAsync(() async {
      final old = InMemoryReminderRepository(deviceId: 'viejo', initial: [
        item('r1', 'Turno inventado', due: day(2, 10)),
      ]);
      return createBackup(old, password);
    });
    files.file = FakeFile('remi-inventado.remibak', Uint8List.fromList(bytes!));

    // Base cifrada real en la carpeta temporal (el respaldo pide Drift).
    final dbPath = p.join(dir.path, 'remi.db');
    Object? opened;
    Future<RemiStore> open(List<int> key) async {
      final repo = await openDeviceRepository(key, path: dbPath);
      opened = repo;
      return repo;
    }

    final h = Harness(platform: SecurityPlatform.android);
    await pumpApp(tester, h, size: phoneSize, openRepository: open);
    await firstRunThroughUi(tester, real: true);
    await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));
    await phoneTab(tester, 'Ajustes', real: true);
    await pumpUntilFound(tester, find.text('Restaurar'));
    await tapFinder(tester, find.text('Restaurar'), real: true);

    files.hold = Completer<void>();
    await tapFinder(tester, find.text('Elegir archivo .remibak'), real: true);
    expect(files.picks, 1);
    // El selector manda Remi a segundo plano; la persona tarda un minuto.
    moveLifecycle(tester, AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 1));
    h.securityClock.advance(const Duration(minutes: 1));
    moveLifecycle(tester, AppLifecycleState.resumed);
    files.hold!.complete();
    await pumpUntilFound(tester, find.text('Archivo: remi-inventado.remibak'));
    expect(find.text('Remi está bloqueado'), findsNothing);

    await tester.enterText(field('Contraseña del respaldo'), password);
    await settle(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Restaurar'));
    await pumpUntilFound(tester, find.text('Respaldo restaurado'), maxRounds: 2000);
    await tapFinder(tester, find.text('Listo'), real: true);
    await phoneTab(tester, 'Hoy', real: true);
    await pumpUntilFound(tester, find.text('Turno inventado'));
    await pumpUntil(tester, () => h.scheduledFor('r1').isNotEmpty, what: 'los avisos de lo restaurado');
    expect(opened, isNotNull);

    await closeApp(tester);
    await pumpRealIo(tester, rounds: 10);
  });
}
