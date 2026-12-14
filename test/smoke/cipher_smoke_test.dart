// Prueba del líder: confirma que se carga SQLite3 Multiple Ciphers (y no el
// SQLite del sistema sin cifrado) y que una base con clave no se abre sin ella.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart';

void main() {
  test('sqlite3mc está cargado y cifra con AES-256 (modo SQLCipher)', () {
    final dir = Directory.systemTemp.createTempSync('remi_cipher_');
    final path = '${dir.path}${Platform.pathSeparator}t.db';
    try {
      final db = sqlite3.open(path);
      final mc = db.select('SELECT sqlite3mc_version() AS v').first['v'];
      expect(mc, isA<String>());
      db.execute("PRAGMA cipher = 'sqlcipher'");
      db.execute('PRAGMA legacy = 4');
      db.execute("PRAGMA key = 'clave-de-prueba'");
      db.execute('CREATE TABLE t (x TEXT)');
      db.execute("INSERT INTO t VALUES ('secreto')");
      db.close();

      final raw = File(path).readAsBytesSync();
      expect(String.fromCharCodes(raw).contains('secreto'), isFalse,
          reason: 'el texto no debe verse en el archivo');
      expect(String.fromCharCodes(raw.take(15)), isNot('SQLite format 3'),
          reason: 'un archivo cifrado no tiene la cabecera normal');

      final wrong = sqlite3.open(path);
      wrong.execute("PRAGMA cipher = 'sqlcipher'");
      wrong.execute('PRAGMA legacy = 4');
      wrong.execute("PRAGMA key = 'otra-clave'");
      expect(() => wrong.select('SELECT * FROM t'), throwsA(isA<SqliteException>()));
      wrong.close();

      final ok = sqlite3.open(path);
      ok.execute("PRAGMA cipher = 'sqlcipher'");
      ok.execute('PRAGMA legacy = 4');
      ok.execute("PRAGMA key = 'clave-de-prueba'");
      expect(ok.select('SELECT x FROM t').first['x'], 'secreto');
      ok.close();
    } finally {
      dir.deleteSync(recursive: true);
    }
  });
}
