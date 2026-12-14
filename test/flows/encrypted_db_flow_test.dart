// Fase 1, de punta a punta con RemiApp y la base cifrada REAL (SQLite3
// Multiple Ciphers) en una carpeta temporal: lo creado queda cifrado en disco,
// vuelve tras bloquear y entrar, y la recuperación abre los mismos datos.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/data.dart';
import 'package:remi/domain/repository.dart';
import 'package:sqlite3/sqlite3.dart';

import 'flow_harness.dart';

const _secretTitle = 'Deuda-secreta-Zorzal';
const _secretNote = 'Nota-privada-Calandria';
const _oldTitle = 'Dato-de-la-base-vieja';

void main() {
  late Directory dir;
  late String dbPath;

  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('remi_flujo_');
    dbPath = p.join(dir.path, 'remi.db');
  });

  tearDown(() async {
    // En Windows el isolate de drift puede tardar en soltar el archivo.
    for (var i = 0; i < 40; i++) {
      try {
        dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  /// Lo mismo que `openDeviceRepository`, pero en la carpeta temporal.
  Future<ReminderRepository> openReal(List<int> key) async {
    final db = await openRemiDatabase(key: key, path: dbPath);
    try {
      final deviceId = await db.ensureThisDevice(platform: 'windows');
      return DriftReminderRepository(db, deviceId: deviceId);
    } catch (_) {
      await db.close();
      rethrow;
    }
  }

  /// Todo lo que hay en la carpeta (base, diario, WAL…), como texto.
  String everythingOnDisk() {
    final b = StringBuffer();
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      b.write(String.fromCharCodes(f.readAsBytesSync()));
    }
    return b.toString();
  }

  testWidgets('lo creado queda cifrado en disco y sigue ahí tras bloquear, entrar y recuperar', (tester) async {
    final h = Harness();
    await pumpApp(tester, h, openRepository: openReal);
    final code = await firstRunThroughUi(tester, real: true);
    await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));

    // Crear una deuda con monto y nota.
    await tester.tap(find.byTooltip('Nuevo recordatorio'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Debo'));
    await settle(tester);
    await tester.enterText(find.widgetWithText(TextField, 'Título'), _secretTitle);
    await tester.enterText(find.widgetWithText(TextField, 'Monto'), '4.321,99');
    await tester.enterText(find.widgetWithText(TextField, 'Notas'), _secretNote);
    await tester.tap(find.text('Guardar'));
    await pumpUntilFound(tester, find.textContaining('Guardado para'));
    await pumpUntilFound(tester, find.text(_secretTitle));

    // Bloquear cierra la base; en disco no hay nada legible.
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    final disk = everythingOnDisk();
    expect(File(dbPath).lengthSync(), greaterThan(0));
    expect(disk.startsWith('SQLite format 3'), isFalse, reason: 'sin cabecera de SQLite en claro');
    expect(disk, isNot(contains(_secretTitle)));
    expect(disk, isNot(contains('Zorzal')));
    expect(disk, isNot(contains(_secretNote)));
    expect(disk, isNot(contains('Calandria')));
    expect(disk, isNot(contains('432199')));
    expect(disk, isNot(contains('reminders')), reason: 'ni siquiera el esquema se ve');

    // Un SQLite sin la clave no puede leerla.
    final plain = sqlite3.open(dbPath);
    try {
      expect(() => plain.select('SELECT * FROM reminders'), throwsA(isA<SqliteException>()));
    } finally {
      plain.close();
    }

    // Volver a entrar con el PIN: sigue ahí.
    await unlockWithPin(tester, real: true);
    await pumpUntilFound(tester, find.text(_secretTitle));

    // Olvidé el PIN: con el código, PIN nuevo y los mismos datos.
    await lockWithButton(tester, real: true);
    await tapText(tester, '¿Olvidaste tu PIN?');
    await tester.enterText(find.byKey(const ValueKey('rec-codigo')), code);
    await tester.enterText(find.byKey(const ValueKey('rec-pin')), otherPin);
    await tester.enterText(find.byKey(const ValueKey('rec-pin2')), otherPin);
    await tapText(tester, 'Guardar PIN nuevo', real: true);
    await pumpUntilFound(tester, find.text(_secretTitle));

    // Cerrar la base antes de borrar la carpeta.
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
  });

  testWidgets('con otra llave (otra instalación) la base no abre; "Apartar" la guarda aparte y empieza de cero',
      (tester) async {
    // Primera instalación: crea la base con su clave y guarda algo.
    final keys = <List<int>>[];
    ReminderRepository? firstRepo;
    Future<ReminderRepository> openRecording(List<int> key) async {
      keys.add(List.of(key));
      final r = await openReal(key);
      firstRepo ??= r;
      return r;
    }

    final h = Harness();
    await pumpApp(tester, h, openRepository: openRecording);
    await firstRunThroughUi(tester, real: true);
    await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));
    await pumpFuture(tester, firstRepo!.save(item('viejo', _oldTitle, due: day(3))), realIo: true);
    await pumpUntilFound(tester, find.text(_oldTitle));
    final oldKey = keys.first;
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    await closeApp(tester);

    // Otra llave (se borró todo el almacenamiento y el respaldo): PIN nuevo,
    // clave nueva, pero la base vieja sigue en disco.
    final h2 = Harness();
    await pumpApp(
      tester,
      h2,
      openRepository: openReal,
      // El real, pero en la carpeta temporal.
      setAsideDatabase: () => setAsideRemiDatabase(path: dbPath),
    );
    await typePin(tester, otherPin);
    await tapText(tester, 'Siguiente');
    await typePin(tester, otherPin);
    await tapText(tester, 'Siguiente');
    final code = shownRecoveryCode(tester);
    await tapText(tester, 'Ya lo anoté');
    await tester.enterText(find.byKey(const ValueKey('codigo')), code);
    await tapText(tester, 'Confirmar', real: true);
    await pumpUntilFound(
      tester,
      find.text('No se pudo abrir tu base de datos con esta clave. Tus datos siguen cifrados y a salvo.'),
    );
    expect(find.text('Nada por aquí. Todo al día.'), findsNothing);
    expect(find.text(_oldTitle), findsNothing);
    expect(h2.setAsideCalls, 0);

    // "Cancelar" no toca nada.
    List<String> setAsideFiles() => [
          for (final f in dir.listSync().whereType<File>())
            if (p.basename(f.path).contains('apartada')) p.basename(f.path),
        ];
    await tapText(tester, 'Apartar la base anterior y empezar de cero');
    expect(find.text('¿Empezar de cero?'), findsOneWidget);
    await tapText(tester, 'Cancelar');
    expect(find.text('¿Empezar de cero?'), findsNothing);
    expect(File(dbPath).existsSync(), isTrue);
    expect(setAsideFiles(), isEmpty);

    // "Apartar y empezar": la vieja queda al lado (renombrada) y Remi empieza vacío.
    await tapText(tester, 'Apartar la base anterior y empezar de cero');
    await tapText(tester, 'Apartar y empezar', real: true);
    await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));
    // El aviso "La base anterior quedó guardada como…" se revisa aparte (falla).
    final moved = setAsideFiles().where((n) => RegExp(r'^remi-apartada-\d{8}-\d{6}\.db$').hasMatch(n)).toList();
    expect(moved, hasLength(1), reason: 'archivos: ${setAsideFiles()}');
    final movedPath = p.join(dir.path, moved.single);

    // No se borró: sigue cifrada y abre con la llave vieja, con sus datos.
    expect(String.fromCharCodes(File(movedPath).readAsBytesSync()), isNot(contains(_oldTitle)));
    final oldDb = await pumpFuture(tester, openRemiDatabase(key: oldKey, path: movedPath), realIo: true);
    final oldRepo = DriftReminderRepository(oldDb, deviceId: 'prueba');
    final old = await pumpFuture(tester, oldRepo.byId('viejo'), realIo: true);
    expect(old?.title, _oldTitle);
    await pumpFuture(tester, oldDb.close(), realIo: true);

    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    await closeApp(tester);
    await pumpRealIo(tester, rounds: 6);
  });

  testWidgets('"Apartar la base anterior" avisa con qué nombre quedó guardada',
      (tester) async {
    final h = Harness();
    h.vault.lockToForeignKey(); // la base es de una llave anterior
    var calls = 0;
    await pumpApp(tester, h, setAsideDatabase: () async {
      calls++;
      h.vault.forgetKey(); // como una base nueva y vacía
      return r'C:\prueba\remi-apartada-20261213-000000.db';
    });
    await firstRunThroughUi(tester);
    expect(find.text('No se pudo abrir tu base de datos con esta clave. Tus datos siguen cifrados y a salvo.'),
        findsOneWidget);
    await tapText(tester, 'Apartar la base anterior y empezar de cero');
    await tapText(tester, 'Apartar y empezar');
    expect(calls, 1);
    expect(isUnlocked, isTrue);
    expect(find.text('La base anterior quedó guardada como remi-apartada-20261213-000000.db.'), findsOneWidget);
  });
}
