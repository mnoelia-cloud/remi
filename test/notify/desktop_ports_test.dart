// Contrato del canal "remi/escritorio" con windows/runner/flutter_window.cpp.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/desktop_ports.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel(RunnerWindowPort.channelName);
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late List<MethodCall> calls;

  setUp(() {
    calls = [];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'visible' ? true : null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('Dart → C++: nombres y argumentos', () async {
    final port = RunnerWindowPort();
    await port.setCloseToTray(true);
    await port.show();
    await port.hide();
    expect(await port.isVisible(), isTrue);
    await port.ready();
    await port.quit();
    expect([for (final c in calls) c.method],
        ['cerrarAlTray', 'mostrar', 'ocultar', 'visible', 'listo', 'salir']);
    expect(calls.first.arguments, true);
  });

  test('C++ → Dart: otraInstancia y ocultada', () async {
    final port = RunnerWindowPort();
    List<String>? args;
    var hidden = 0;
    port.setHandlers(onSecondInstance: (a) => args = a, onHidden: () => hidden++);
    const codec = StandardMethodCodec();
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(const MethodCall('otraInstancia', ['--resumen'])),
      (_) {},
    );
    await messenger.handlePlatformMessage(
      channel.name,
      codec.encodeMethodCall(const MethodCall('ocultada')),
      (_) {},
    );
    expect(args, ['--resumen']);
    expect(hidden, 1);
  });

  test('menú de la bandeja: separador y opciones', () {
    var picked = 0;
    final entry = TrayMenuEntry('Abrir', () => picked++);
    const separator = TrayMenuEntry.separator();
    expect(entry.isSeparator, isFalse);
    expect(separator.isSeparator, isTrue);
    entry.onSelected!();
    expect(picked, 1);
  });
}
