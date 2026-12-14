// Línea de comandos de Windows y procesos sin ventana. Nunca corre schtasks:
// la prueba de proceso usa `cmd.exe /c exit 3`, que no cambia nada.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/win32_native.dart';
import 'package:remi/notify/windows_task.dart';

void main() {
  group('comillas de Windows', () {
    test('sin espacios ni comillas, tal cual', () {
      expect(quoteWindowsArg('/Create'), '/Create');
      expect(quoteWindowsArg(r'C:\Windows\System32\schtasks.exe'),
          r'C:\Windows\System32\schtasks.exe');
    });

    test('con espacios, entre comillas; las barras finales se duplican', () {
      expect(quoteWindowsArg('Remi - resumen diario'), '"Remi - resumen diario"');
      expect(quoteWindowsArg(r'C:\Users\Ana Pérez\tarea.xml'), r'"C:\Users\Ana Pérez\tarea.xml"');
      expect(quoteWindowsArg(r'C:\con espacio\'), r'"C:\con espacio\\"');
      expect(quoteWindowsArg(''), '""');
    });

    test('comillas internas escapadas', () {
      expect(quoteWindowsArg('a"b'), r'"a\"b"');
      expect(quoteWindowsArg(r'a\"b'), r'"a\\\"b"');
    });

    test('la línea de la tarea programada', () {
      final scheduler = SummaryTaskScheduler(
        runner: const HiddenProcessCommandRunner(),
        store: MemoryKeyValueStore(),
        executablePath: r'C:\Remi\remi.exe',
        schtasksPath: r'C:\Windows\System32\schtasks.exe',
      );
      expect(
        windowsCommandLine([scheduler.schtasksPath, ...scheduler.createArgs(r'C:\Temp dir\t.xml')]),
        r'C:\Windows\System32\schtasks.exe /Create /TN "Remi - resumen diario" /XML "C:\Temp dir\t.xml" /F',
      );
    });
  });

  test('corre un programa de consola sin ventana y devuelve su código', () async {
    final cmd = '${Platform.environment['SystemRoot'] ?? r'C:\Windows'}\\System32\\cmd.exe';
    const runner = HiddenProcessCommandRunner();
    final result = await runner.run(cmd, ['/c', 'exit', '3']);
    expect(result.exitCode, 3);
    final ok = await runner.run(cmd, ['/c', 'exit', '0']);
    expect(ok.ok, isTrue);
    final missing = await runner.run(r'C:\no\existe.exe', const []);
    expect(missing.ok, isFalse);
  }, skip: Platform.isWindows ? false : 'Solo en Windows');
}
