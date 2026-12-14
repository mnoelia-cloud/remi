// Archivo de respaldo con la copia envuelta por el código de recuperación
// (ver RecoveryBackup en key_vault.dart). No contiene nada que sirva sin el
// código.
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

abstract interface class BackupStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> delete();
}

/// Un archivo en disco. Escribe primero a un temporal y luego lo renombra,
/// para no dejar un archivo a medias si la app se cierra.
class FileBackupStore implements BackupStore {
  FileBackupStore(this._resolvePath);

  /// `<carpeta de soporte de la app>/remi_recovery.json` (la misma carpeta de
  /// la base de datos).
  factory FileBackupStore.inAppSupportDir({
    String fileName = 'remi_recovery.json',
  }) =>
      FileBackupStore(() async {
        final dir = await getApplicationSupportDirectory();
        return p.join(dir.path, fileName);
      });

  final Future<String> Function() _resolvePath;

  @override
  Future<String?> read() async {
    final file = File(await _resolvePath());
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String value) async {
    final path = await _resolvePath();
    final tmp = File('$path.tmp');
    await tmp.parent.create(recursive: true);
    await tmp.writeAsString(value, flush: true);
    try {
      await tmp.rename(path);
    } on FileSystemException {
      final target = File(path);
      if (await target.exists()) await target.delete();
      await tmp.rename(path);
    }
  }

  @override
  Future<void> delete() async {
    final file = File(await _resolvePath());
    if (await file.exists()) await file.delete();
  }
}

/// En memoria, para pruebas.
class MemoryBackupStore implements BackupStore {
  MemoryBackupStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String v) async => value = v;

  @override
  Future<void> delete() async => value = null;
}
