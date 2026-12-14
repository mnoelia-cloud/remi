// Almacenamiento de los avisos en Windows: un archivo propio en la carpeta de
// soporte de la app, cifrado con DPAPI para la cuenta de Windows.
//
// No usa flutter_secure_storage a propósito: ese plugin guarda todo en un
// único `flutter_secure_storage.dat` (también la llave de la base), lo
// reescribe sin archivo temporal y, si no lo puede descifrar, lo borra. Los
// avisos se escriben seguido (cada reprogramación), así que van aparte y
// nunca tocan ese archivo.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import 'ports.dart';
import 'win32_native.dart';

/// Cifra y descifra el contenido del archivo.
abstract interface class DataProtector {
  Uint8List protect(Uint8List plain);

  /// null si no se puede descifrar (dañado, de otra cuenta o de otra PC).
  Uint8List? unprotect(Uint8List sealed);
}

/// DPAPI de Windows, con una entropía propia de Remi.
class DpapiDataProtector implements DataProtector {
  const DpapiDataProtector();

  static final Uint8List _entropy =
      Uint8List.fromList(utf8.encode('RemiApp.Remi/avisos/v1'));

  @override
  Uint8List protect(Uint8List plain) => dpapiProtect(plain, entropy: _entropy);

  @override
  Uint8List? unprotect(Uint8List sealed) => dpapiUnprotect(sealed, entropy: _entropy);
}

/// Reemplaza el archivo [to] con [from] de una sola vez.
typedef FileReplacer = Future<void> Function(String from, String to);

/// [KeyValueStore] en un archivo cifrado propio.
///
/// - Se lee una vez y queda en memoria; cada cambio reescribe el archivo
///   entero en `<archivo>.tmp` y lo reemplaza de una sola vez (si se corta la
///   luz queda el archivo anterior o el nuevo, nunca uno a medias).
/// - Si el archivo está dañado o no se puede descifrar, empieza vacío (lo
///   peor que pasa es que se reprograman los avisos) y lo reemplaza en la
///   próxima escritura.
/// - Las operaciones van en fila: dos escrituras nunca se pisan.
///
/// Usa una sola instancia por proceso (ver `deviceNotifyStore`): dos
/// instancias sobre el mismo archivo se pisarían lo que tienen en memoria.
class ProtectedFileStore implements KeyValueStore {
  ProtectedFileStore({
    required Future<String> Function() path,
    this._protector = const DpapiDataProtector(),
    FileReplacer? replace,
  })  : _resolvePath = path,
        _replace = replace ?? _replaceFile;

  /// `remi_avisos.dat` en la carpeta de soporte de Remi (AppData).
  factory ProtectedFileStore.forWindows() => ProtectedFileStore(
        path: () async {
          final dir = await getApplicationSupportDirectory();
          return '${dir.path}${Platform.pathSeparator}$fileName';
        },
      );

  static const String fileName = 'remi_avisos.dat';

  final Future<String> Function() _resolvePath;
  final DataProtector _protector;
  final FileReplacer _replace;

  String? _path;
  Map<String, String>? _values;
  Future<void> _tail = Future<void>.value();

  @override
  Future<String?> read(String key) => _serial(() async => (await _load())[key]);

  @override
  Future<void> write(String key, String value) => _serial(() async {
        final values = await _load();
        if (values[key] == value) return;
        await _save({...values, key: value});
      });

  @override
  Future<void> delete(String key) => _serial(() async {
        final values = await _load();
        if (!values.containsKey(key)) return;
        await _save({...values}..remove(key));
      });

  Future<T> _serial<T>(Future<T> Function() job) {
    final run = _tail.then((_) => job());
    _tail = run.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return run;
  }

  Future<String> _filePath() async => _path ??= await _resolvePath();

  Future<Map<String, String>> _load() async {
    final cached = _values;
    if (cached != null) return cached;
    final file = File(await _filePath());
    var values = <String, String>{};
    try {
      if (await file.exists()) {
        final plain = _protector.unprotect(await file.readAsBytes());
        if (plain != null) values = _decode(plain);
      }
    } catch (_) {
      values = {}; // Dañado o ilegible: empieza vacío.
    }
    return _values = values;
  }

  /// Escribe [values] y, si salió bien, los deja como los actuales.
  Future<void> _save(Map<String, String> values) async {
    final path = await _filePath();
    final plain = Uint8List.fromList(utf8.encode(jsonEncode({'v': 1, 'd': values})));
    final Uint8List sealed;
    try {
      sealed = _protector.protect(plain);
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
    final tmp = File('$path.tmp');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsBytes(sealed, flush: true);
    await _replace(tmp.path, path);
    _values = values;
  }

  static Map<String, String> _decode(Uint8List plain) {
    try {
      final json = jsonDecode(utf8.decode(plain));
      final data = json is Map ? json['d'] : null;
      if (data is! Map) return {};
      return {
        for (final MapEntry(:key, :value) in data.entries)
          if (key is String && value is String) key: value,
      };
    } on FormatException {
      return {};
    } finally {
      plain.fillRange(0, plain.length, 0);
    }
  }

  static Future<void> _replaceFile(String from, String to) async {
    if (Platform.isWindows) {
      if (!replaceFileAtomically(from, to)) {
        throw FileSystemException('No se pudo reemplazar el archivo de avisos', to);
      }
      return;
    }
    await File(from).rename(to); // En POSIX, rename ya reemplaza de una vez.
  }
}
