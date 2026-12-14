// Base cifrada: SQLite3 Multiple Ciphers en modo SQLCipher 4 con clave cruda de 32 bytes.
import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:remi/data/data.dart';
import 'package:remi/data/db/open_database.dart' show applyRemiCipher, ensureCipherAvailable;
import 'package:remi/domain/models.dart';
import 'package:sqlite3/sqlite3.dart';

final List<int> keyA = List<int>.generate(32, (i) => (i * 7 + 3) % 256);
final List<int> keyB = List<int>.generate(32, (i) => 255 - i);

String hex(List<int> key) => key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

const secretTitle = 'Titulo-secreto-de-prueba';

Reminder secretReminder() => Reminder(
      id: 'secreto',
      type: ReminderType.debo,
      title: secretTitle,
      notes: 'Nota-secreta-de-prueba',
      due: DateTime(2026, 12, 21),
      amountCents: 12000,
      updatedAt: DateTime.utc(2000),
    );

void main() {
  late Directory dir;
  late String path;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('remi_db_');
    path = p.join(dir.path, 'remi.db');
  });

  tearDown(() async {
    // En Windows el isolate de drift puede tardar un instante en soltar el archivo.
    for (var i = 0; i < 20; i++) {
      try {
        dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  Future<void> writeSecret(List<int> key) async {
    final db = await openRemiDatabase(key: key, path: path);
    final repo = DriftReminderRepository(db, deviceId: 'pc');
    await repo.save(secretReminder());
    await repo.close();
  }

  test('el archivo queda cifrado: sin cabecera de SQLite ni texto a la vista', () async {
    await writeSecret(keyA);
    final raw = File(path).readAsBytesSync();
    expect(raw.length, greaterThan(0));
    final text = String.fromCharCodes(raw);
    expect(text.startsWith('SQLite format 3'), isFalse);
    expect(text.contains(secretTitle), isFalse);
    expect(text.contains('Nota-secreta-de-prueba'), isFalse);
    expect(text.contains('reminders'), isFalse, reason: 'ni siquiera el esquema se ve');
  });

  test('con la misma clave se vuelve a abrir y conserva los datos', () async {
    await writeSecret(keyA);
    final db = await openRemiDatabase(key: keyA, path: path);
    final repo = DriftReminderRepository(db, deviceId: 'pc');
    final r = await repo.byId('secreto');
    expect(r?.title, secretTitle);
    expect(r?.amountCents, 12000);
    await repo.close();
  });

  test('con otra clave no abre: WrongDatabaseKeyException', () async {
    await writeSecret(keyA);
    await expectLater(openRemiDatabase(key: keyB, path: path), throwsA(isA<WrongDatabaseKeyException>()));
    // El intento fallido no daña el archivo.
    final db = await openRemiDatabase(key: keyA, path: path);
    final repo = DriftReminderRepository(db, deviceId: 'pc');
    expect((await repo.byId('secreto'))?.title, secretTitle);
    await repo.close();
  });

  test('un SQLite sin clave no puede leerla', () async {
    await writeSecret(keyA);
    final plain = sqlite3.open(path);
    try {
      expect(() => plain.select('SELECT * FROM reminders'), throwsA(isA<SqliteException>()));
    } finally {
      plain.close();
    }
  });

  test('es SQLCipher 4 con clave cruda x\'hex\' (compatible con otras herramientas)', () async {
    await writeSecret(keyA);
    final raw = sqlite3.open(path);
    try {
      raw.execute("PRAGMA cipher = 'sqlcipher'");
      raw.execute('PRAGMA legacy = 4');
      raw.execute('PRAGMA key = "x\'${hex(keyA)}\'"');
      expect(raw.select('SELECT sqlite3mc_version() AS v').first['v'], isA<String>());
      expect(raw.select('SELECT title FROM reminders').single['title'], secretTitle);
      expect(raw.select('PRAGMA cipher').single.values.single, 'sqlcipher');
    } finally {
      raw.close();
    }
  });

  test('el SQLite cargado es SQLite3 Multiple Ciphers', () {
    expect(ensureCipherAvailable, returnsNormally);
  });

  test('applyRemiCipher sobre un archivo cifrado: clave correcta abre, otra falla tipada', () async {
    await writeSecret(keyA);
    final ok = sqlite3.open(path);
    try {
      applyRemiCipher(ok, hex(keyA));
      expect(ok.select('SELECT count(*) AS n FROM reminders').single['n'], 1);
    } finally {
      ok.close();
    }
    final wrong = sqlite3.open(path);
    try {
      expect(() => applyRemiCipher(wrong, hex(keyB)), throwsA(isA<WrongDatabaseKeyException>()));
    } finally {
      wrong.close();
    }
  });

  test('crea la carpeta si no existe', () async {
    path = p.join(dir.path, 'a', 'b', 'remi.db');
    final db = await openRemiDatabase(key: keyA, path: path);
    await db.close();
    expect(File(path).existsSync(), isTrue);
  });

  test('la clave debe tener 32 bytes', () async {
    await expectLater(openRemiDatabase(key: List<int>.filled(31, 1), path: path), throwsArgumentError);
    await expectLater(openRemiDatabase(key: List<int>.filled(33, 1), path: path), throwsArgumentError);
    await expectLater(openRemiDatabase(key: [...List<int>.filled(31, 1), 256], path: path), throwsArgumentError);
    expect(File(path).existsSync(), isFalse, reason: 'no crea el archivo con una clave inválida');
  });

  test('el mensaje de error no incluye la clave', () async {
    await writeSecret(keyA);
    try {
      await openRemiDatabase(key: keyB, path: path);
      fail('debió fallar');
    } on RemiDatabaseException catch (e) {
      expect(e.toString().toLowerCase(), isNot(contains(hex(keyB))));
    }
  });

  test('el id del dispositivo persiste entre aperturas', () async {
    var db = await openRemiDatabase(key: keyA, path: path);
    final id = await db.ensureThisDevice(name: 'PC', platform: 'windows');
    await db.close();
    db = await openRemiDatabase(key: keyA, path: path);
    expect(await db.ensureThisDevice(), id);
    await db.close();
  });

  test('un error al poner la clave no deja salir la clave', () {
    final closed = sqlite3.openInMemory()..close();
    try {
      applyRemiCipher(closed, hex(keyA));
      fail('debió fallar');
    } on RemiDatabaseException catch (e) {
      expect(e, isA<CipherUnavailableException>());
      expect(e.toString().toLowerCase(), isNot(contains(hex(keyA))));
    }
  });

  group('apartar la base anterior', () {
    final fixed = DateTime(2026, 12, 13, 9, 45, 1);

    test('renombra remi.db y sus -wal/-shm/-journal; nunca borra', () async {
      File(path).writeAsStringSync('base');
      File('$path-wal').writeAsStringSync('wal');
      File('$path-journal').writeAsStringSync('journal');
      final moved = await setAsideRemiDatabase(path: path, clock: () => fixed);

      expect(moved, p.join(dir.path, 'remi-apartada-20261213-094501.db'));
      expect(File(moved!).readAsStringSync(), 'base');
      expect(File('$moved-wal').readAsStringSync(), 'wal');
      expect(File('$moved-journal').readAsStringSync(), 'journal');
      expect(File('$moved-shm').existsSync(), isFalse);
      for (final s in ['', '-wal', '-shm', '-journal']) {
        expect(File('$path$s').existsSync(), isFalse, reason: 'remi.db$s');
      }
      expect(dir.listSync(), hasLength(3), reason: 'nada se borra');
    });

    test('sin archivo devuelve null y no hace nada', () async {
      expect(await setAsideRemiDatabase(path: path, clock: () => fixed), isNull);
      expect(dir.listSync(), isEmpty);
    });

    test('dos veces en el mismo segundo no pisa la anterior', () async {
      File(path).writeAsStringSync('primera');
      final a = await setAsideRemiDatabase(path: path, clock: () => fixed);
      File(path).writeAsStringSync('segunda');
      final b = await setAsideRemiDatabase(path: path, clock: () => fixed);
      expect(b, p.join(dir.path, 'remi-apartada-20261213-094501-2.db'));
      expect(File(a!).readAsStringSync(), 'primera');
      expect(File(b!).readAsStringSync(), 'segunda');
    });

    test('clave perdida: apartar y empezar de cero; la vieja sigue intacta', () async {
      await writeSecret(keyA);
      await expectLater(openRemiDatabase(key: keyB, path: path), throwsA(isA<WrongDatabaseKeyException>()));

      final moved = await setAsideRemiDatabase(path: path, clock: () => fixed);
      expect(moved, isNotNull);

      final fresh = await openRemiDatabase(key: keyB, path: path);
      final freshRepo = DriftReminderRepository(fresh, deviceId: 'pc');
      expect(await freshRepo.watchAll().first, isEmpty);
      await freshRepo.close();

      final old = await openRemiDatabase(key: keyA, path: moved);
      final oldRepo = DriftReminderRepository(old, deviceId: 'pc');
      expect((await oldRepo.byId('secreto'))?.title, secretTitle);
      await oldRepo.close();
    });
  });

  test('RemiDatabase.inMemory sirve para pruebas', () async {
    final repo = DriftReminderRepository(RemiDatabase.inMemory(), deviceId: 'test');
    await repo.save(secretReminder());
    expect(await repo.watchActive().first, hasLength(1));
    await repo.close();
  });
}
