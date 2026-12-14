// Interfaces pequeñas para probar la lógica de avisos sin plugins reales:
// reloj, almacenamiento clave-valor y ejecución de comandos (schtasks).
import 'dart:io';

/// Reloj inyectable. En la app es `DateTime.now`; en las pruebas, uno fijo.
typedef NowFn = DateTime Function();

/// Almacenamiento clave-valor. En la app va cifrado (ver
/// `SecureKeyValueStore`); en las pruebas, en memoria.
///
/// Remi solo guarda aquí datos no sensibles de los avisos: ids, horas y
/// vencimientos. Nunca títulos ni montos.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// En memoria, para pruebas. Se puede compartir entre dos servicios para
/// simular que la app se cerró y se volvió a abrir.
class MemoryKeyValueStore implements KeyValueStore {
  MemoryKeyValueStore([Map<String, String>? initial]) : values = {...?initial};

  final Map<String, String> values;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

/// Resultado de un comando externo.
class CommandResult {
  const CommandResult(this.exitCode, {this.stdout = '', this.stderr = ''});

  final int exitCode;
  final String stdout;
  final String stderr;

  bool get ok => exitCode == 0;
}

/// Ejecuta programas externos (en Remi, solo `schtasks.exe`).
abstract interface class CommandRunner {
  Future<CommandResult> run(String executable, List<String> arguments);
}

/// Implementación real con `Process.run`, sin pasar por la consola (los
/// argumentos no se interpretan).
class ProcessCommandRunner implements CommandRunner {
  const ProcessCommandRunner();

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final result = await Process.run(executable, arguments, runInShell: false);
    return CommandResult(
      result.exitCode,
      stdout: '${result.stdout}',
      stderr: '${result.stderr}',
    );
  }
}
