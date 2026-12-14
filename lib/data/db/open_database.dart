import 'dart:io';

import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqlite3/sqlite3.dart';

import 'database.dart';

/// Nombre del archivo de la base dentro de la carpeta de soporte de la app.
const String remiDatabaseFileName = 'remi.db';

/// Error al abrir la base cifrada. No incluye la clave ni datos.
sealed class RemiDatabaseException implements Exception {
  const RemiDatabaseException(this.message);
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// Se cargó un SQLite sin SQLite3 Multiple Ciphers: la base no se abre, para no
/// guardar nada sin cifrar.
final class CipherUnavailableException extends RemiDatabaseException {
  const CipherUnavailableException()
      : super('SQLite3 Multiple Ciphers no está disponible; la base no se abre sin cifrado.');
}

/// La clave no abre el archivo (otra clave o archivo dañado).
final class WrongDatabaseKeyException extends RemiDatabaseException {
  const WrongDatabaseKeyException()
      : super('La clave no abre la base (o el archivo está dañado).');
}

/// Abre (o crea) la base cifrada de Remi.
///
/// - [key]: 32 bytes al azar que entrega security-sync-engineer; se usan como
///   clave cruda AES-256 (`PRAGMA key = "x'<hex>'"`), modo SQLCipher 4.
/// - [path]: archivo de la base; por defecto `remi.db` en la carpeta de soporte
///   de la app (`getApplicationSupportDirectory`).
///
/// Antes de tocar el archivo comprueba con `SELECT sqlite3mc_version()` que el
/// SQLite cargado cifra; si no, lanza [CipherUnavailableException]. Si la clave
/// no abre una base existente, lanza [WrongDatabaseKeyException]. La base corre
/// en un isolate aparte para no trabar la interfaz.
Future<RemiDatabase> openRemiDatabase({required List<int> key, String? path}) async {
  final hexKey = _hexKey(key);
  ensureCipherAvailable();
  final file = File(path ?? await remiDatabasePath());
  await file.parent.create(recursive: true);

  // 1) Comprobación en este isolate, con errores tipados.
  _verifyCipherAndKey(file, hexKey);

  // 2) Drift en segundo plano con la misma preparación en cada apertura.
  final db = RemiDatabase(NativeDatabase.createInBackground(
    file,
    setup: _cipherSetup(hexKey),
  ));
  try {
    // Fuerza la apertura (y la creación de tablas) ahora, no en la primera consulta.
    await db.customSelect('SELECT count(*) FROM sqlite_master').get();
  } catch (_) {
    await db.close();
    rethrow;
  }
  return db;
}

/// Comprueba, en una base en memoria y sin tocar ningún archivo, que el SQLite
/// cargado es SQLite3 Multiple Ciphers. Si no, lanza [CipherUnavailableException].
void ensureCipherAvailable() {
  final mem = sqlite3.openInMemory();
  try {
    final version = mem.select('SELECT sqlite3mc_version() AS v').first['v'];
    if (version is! String || version.isEmpty) throw const CipherUnavailableException();
  } on SqliteException {
    throw const CipherUnavailableException();
  } finally {
    mem.close();
  }
}

/// Prepara una conexión recién abierta: modo SQLCipher 4 y clave cruda; luego
/// comprueba que es SQLite3 Multiple Ciphers y que la clave abre el archivo.
/// Los archivos temporales de SQLite quedan en memoria (nunca en disco sin cifrar).
///
/// La clave va primero: en un archivo ya cifrado, cualquier consulta (incluso
/// `SELECT sqlite3mc_version()`) lee el esquema y falla sin ella. Un SQLite sin
/// cifrado ignora estos PRAGMA sin escribir nada, y la consulta de la versión
/// lo detecta antes de cualquier escritura.
void applyRemiCipher(Database raw, String hexKey) {
  try {
    raw.execute("PRAGMA cipher = 'sqlcipher'");
    raw.execute('PRAGMA legacy = 4');
    raw.execute('PRAGMA key = "x\'$hexKey\'"');
  } catch (_) {
    // El texto de SqliteException trae la sentencia, y esta lleva la clave:
    // ningún error de aquí sale tal cual. Es la única sentencia con la clave.
    throw const CipherUnavailableException();
  }
  try {
    final version = raw.select('SELECT sqlite3mc_version() AS v').first['v'];
    if (version is! String || version.isEmpty) throw const CipherUnavailableException();
  } on SqliteException catch (e) {
    // 26 = SQLITE_NOTADB: el archivo no se descifra con esta clave.
    if (e.resultCode == 26) throw const WrongDatabaseKeyException();
    throw const CipherUnavailableException();
  }
  try {
    raw.select('SELECT count(*) FROM sqlite_master');
  } on SqliteException {
    throw const WrongDatabaseKeyException();
  }
  raw.execute('PRAGMA temp_store = MEMORY');
}

/// La preparación viaja al isolate de drift: se arma en una función síncrona
/// aparte para que el cierre solo capture la clave (y no el estado de un `async`,
/// que no se puede enviar a otro isolate).
DatabaseSetup _cipherSetup(String hexKey) => (raw) => applyRemiCipher(raw, hexKey);

void _verifyCipherAndKey(File file, String hexKey) {
  final existed = file.existsSync();
  final raw = sqlite3.open(file.path);
  try {
    applyRemiCipher(raw, hexKey);
  } catch (_) {
    raw.close();
    // No dejar un archivo vacío creado por este intento fallido.
    if (!existed && file.existsSync() && file.lengthSync() == 0) file.deleteSync();
    rethrow;
  }
  raw.close();
}

/// Ruta de la base: `remi.db` en la carpeta de soporte de la app.
Future<String> remiDatabasePath() async =>
    p.join((await getApplicationSupportDirectory()).path, remiDatabaseFileName);

/// Aparta la base anterior para empezar de cero (por ejemplo, si se perdieron
/// la clave y el código de recuperación): renombra `remi.db` y sus archivos
/// `-wal`, `-shm` y `-journal` a `remi-apartada-AAAAMMDD-HHMMSS.db` (más el mismo
/// sufijo) en la misma carpeta. **Nunca borra nada.** Llamar con la base cerrada.
///
/// Devuelve la ruta nueva de la base, o null si no había `remi.db` (los
/// archivos `-wal`/`-shm`/`-journal` sueltos igual se apartan). [path] y
/// [clock] sirven para pruebas.
Future<String?> setAsideRemiDatabase({String? path, DateTime Function()? clock}) async {
  final main = File(path ?? await remiDatabasePath());
  final dir = main.parent.path;
  final stem = p.basenameWithoutExtension(main.path);
  final ext = p.extension(main.path);
  const sidecars = ['-wal', '-shm', '-journal'];
  final present = [
    if (main.existsSync()) '',
    for (final s in sidecars)
      if (File('${main.path}$s').existsSync()) s,
  ];
  if (present.isEmpty) return null;

  final t = (clock ?? DateTime.now)();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp = '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  // Si ya existe uno con ese nombre (dos veces en el mismo segundo), agrega -2, -3…
  bool taken(String base) => ['', ...sidecars].any((s) => File('$base$s').existsSync());
  var target = p.join(dir, '$stem-apartada-$stamp$ext');
  for (var n = 2; taken(target); n++) {
    target = p.join(dir, '$stem-apartada-$stamp-$n$ext');
  }
  for (final s in present) {
    await File('${main.path}$s').rename('$target$s');
  }
  return present.contains('') ? target : null;
}

String _hexKey(List<int> key) {
  if (key.length != 32) {
    throw ArgumentError('La clave de la base debe tener 32 bytes.');
  }
  final b = StringBuffer();
  for (final x in key) {
    if (x < 0 || x > 255) throw ArgumentError('La clave debe ser de bytes (0 a 255).');
    b.write(x.toRadixString(16).padLeft(2, '0'));
  }
  return b.toString();
}
