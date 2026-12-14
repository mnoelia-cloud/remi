// Nunca ejecuta schtasks: todo pasa por FakeCommandRunner.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/windows_task.dart';

import 'fakes.dart';

const exe = r'C:\Program Files\Remi & Co\remi.exe';

void main() {
  group('XML de la tarea', () {
    final xml = buildSummaryTaskXml(
      executablePath: exe,
      now: DateTime(2026, 12, 13, 15, 30),
      userId: r'EQUIPO\usuario',
    );

    test('empieza la próxima medianoche y se repite cada día', () {
      expect(xml, contains('<StartBoundary>2026-12-14T00:00:00</StartBoundary>'));
      expect(xml, contains('<DaysInterval>1</DaysInterval>'));
      expect(xml, contains('<CalendarTrigger>'));
    });

    test('ejecutar en cuanto sea posible, sin límite de tiempo', () {
      expect(xml, contains('<StartWhenAvailable>true</StartWhenAvailable>'));
      expect(xml, contains('<ExecutionTimeLimit>PT0S</ExecutionTimeLimit>'));
      expect(xml, contains('<DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>'));
      expect(xml, contains('<RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>'));
      expect(xml, contains('<WakeToRun>false</WakeToRun>'));
    });

    test('con la sesión del usuario y sin privilegios elevados', () {
      expect(xml, contains('<LogonType>InteractiveToken</LogonType>'));
      expect(xml, contains('<RunLevel>LeastPrivilege</RunLevel>'));
      expect(xml, contains(r'<UserId>EQUIPO\usuario</UserId>'));
      expect(xml, isNot(contains('HighestAvailable')));
    });

    test('abre Remi con --resumen, con la ruta entre comillas y escapada', () {
      expect(xml,
          contains(r'<Command>&quot;C:\Program Files\Remi &amp; Co\remi.exe&quot;</Command>'));
      expect(xml, contains('<Arguments>--resumen</Arguments>'));
      expect(xml, contains(r'<WorkingDirectory>C:\Program Files\Remi &amp; Co</WorkingDirectory>'));
    });

    test('declaración UTF-16 y etiquetas bien anidadas', () {
      expect(xml, startsWith('<?xml version="1.0" encoding="UTF-16"?>'));
      final stack = <String>[];
      for (final m in RegExp(r'<(/?)([A-Za-z][\w:]*)[^>]*?(/?)>').allMatches(xml)) {
        if (m[3] == '/') continue;
        if (m[1] == '/') {
          expect(stack.removeLast(), m[2]);
        } else {
          stack.add(m[2]!);
        }
      }
      expect(stack, isEmpty);
      // Sin '&' sueltos (todo escapado).
      expect(RegExp(r'&(?!amp;|lt;|gt;|quot;|apos;)').hasMatch(xml), isFalse);
    });

    test('fin de año', () {
      final x = buildSummaryTaskXml(executablePath: exe, now: DateTime(2026, 12, 31, 23, 59));
      expect(x, contains('<StartBoundary>2027-01-01T00:00:00</StartBoundary>'));
      expect(x, isNot(contains('<UserId>')));
    });
  });

  test('UTF-16 LE con BOM', () {
    final bytes = encodeUtf16LeWithBom('Añ<');
    expect(bytes, [0xFF, 0xFE, 0x41, 0x00, 0xF1, 0x00, 0x3C, 0x00]);
  });

  test('xmlEscape', () {
    expect(xmlEscape(r'a&b<c>"d' "'"), 'a&amp;b&lt;c&gt;&quot;d&apos;');
  });

  group('SummaryTaskScheduler (con comandos falsos)', () {
    late MemoryKeyValueStore store;
    late List<List<int>> written;
    late List<String> deleted;

    SummaryTaskScheduler scheduler(FakeCommandRunner runner, {String path = exe}) =>
        SummaryTaskScheduler(
          runner: runner,
          store: store,
          executablePath: path,
          userId: r'EQUIPO\usuario',
          clock: () => DateTime(2026, 12, 13, 15),
          schtasksPath: 'schtasks.exe',
          writeTemp: (bytes) async {
            written.add(bytes);
            return r'C:\tmp\tarea.xml';
          },
          deleteTemp: (path) async => deleted.add(path),
        );

    setUp(() {
      store = MemoryKeyValueStore();
      written = [];
      deleted = [];
    });

    test('registra con /Create /XML /F y borra el temporal', () async {
      final runner = FakeCommandRunner();
      expect(await scheduler(runner).register(), isTrue);
      expect(runner.calls.single.$1, 'schtasks.exe');
      expect(runner.calls.single.$2,
          ['/Create', '/TN', 'Remi - resumen diario', '/XML', r'C:\tmp\tarea.xml', '/F']);
      expect(written.single.take(2), [0xFF, 0xFE]);
      expect(deleted, [r'C:\tmp\tarea.xml']);
      expect(store.values[SummaryTaskScheduler.registeredKey], isNotNull);
    });

    test('si schtasks falla, no guarda nada y borra el temporal', () async {
      final runner = FakeCommandRunner((_, _) => const CommandResult(1, stderr: 'Acceso denegado'));
      expect(await scheduler(runner).register(), isFalse);
      expect(store.values, isEmpty);
      expect(deleted, hasLength(1));
    });

    test('ensureRegistered no la reescribe si ya está igual', () async {
      final runner = FakeCommandRunner();
      final s = scheduler(runner);
      await s.ensureRegistered();
      expect(runner.calls.map((c) => c.$2.first), ['/Create']);
      runner.calls.clear();
      await s.ensureRegistered();
      expect(runner.calls.map((c) => c.$2.first), ['/Query']);
    });

    test('ensureRegistered la vuelve a crear si la borraron', () async {
      await scheduler(FakeCommandRunner()).ensureRegistered();
      final runner = FakeCommandRunner(
        (_, args) => CommandResult(args.first == '/Query' ? 1 : 0),
      );
      await scheduler(runner).ensureRegistered();
      expect(runner.calls.map((c) => c.$2.first), ['/Query', '/Create']);
    });

    test('ensureRegistered la actualiza si Remi cambió de carpeta', () async {
      await scheduler(FakeCommandRunner()).ensureRegistered();
      final runner = FakeCommandRunner();
      await scheduler(runner, path: r'D:\Remi\remi.exe').ensureRegistered();
      expect(runner.calls.map((c) => c.$2.first), ['/Create']);
    });

    test('unregister usa /Delete /F y olvida la huella', () async {
      final runner = FakeCommandRunner();
      final s = scheduler(runner);
      await s.register();
      runner.calls.clear();
      expect(await s.unregister(), isTrue);
      expect(runner.calls.single.$2, ['/Delete', '/TN', 'Remi - resumen diario', '/F']);
      expect(store.values, isEmpty);
    });
  });
}
