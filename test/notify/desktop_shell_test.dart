import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/desktop_ports.dart';
import 'package:remi/notify/desktop_shell.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/windows_task.dart';

import 'fakes.dart';

void main() {
  setUpAll(initTimeZones);

  late TestClock clock;
  late FakeNotificationPlatform platform;
  late MemoryKeyValueStore store;
  late NotificationService notifications;
  late FakeWindowPort window;
  late FakeTrayPort tray;
  late FakeStartupPort startup;
  late FakeCommandRunner runner;
  late DesktopShell shell;

  setUp(() async {
    clock = TestClock(DateTime(2026, 12, 13, 15));
    platform = FakeNotificationPlatform(clock: clock.call);
    store = MemoryKeyValueStore();
    notifications = NotificationService(
      platform: platform,
      store: store,
      clock: clock.call,
      listenToBackground: false,
    );
    await notifications.init();
    await notifications.reschedule([
      reminder('a', due: DateTime(2026, 12, 13, 18)),
      reminder('b', due: DateTime(2026, 12, 11, 9)),
    ]);
    window = FakeWindowPort();
    tray = FakeTrayPort();
    startup = FakeStartupPort();
    runner = FakeCommandRunner();
    shell = DesktopShell(
      notifications: notifications,
      window: window,
      tray: tray,
      startup: startup,
      store: store,
      clock: clock.call,
      tickEvery: const Duration(hours: 1),
      summaryTask: SummaryTaskScheduler(
        runner: runner,
        store: store,
        executablePath: r'C:\Remi\remi.exe',
        clock: clock.call,
        schtasksPath: 'schtasks.exe',
        writeTemp: (_) async => r'C:\tmp\t.xml',
        deleteTemp: (_) async {},
      ),
    );
  });

  tearDown(() => shell.dispose());

  test('al iniciar: bandeja con Abrir, Bloquear y Salir; cerrar va a la bandeja', () async {
    await shell.init(const []);
    expect(tray.visible, isTrue);
    expect(tray.tooltip, 'Remi');
    expect(tray.menu.map((e) => e.label), ['Abrir', 'Bloquear', null, 'Salir']);
    expect(window.calls, containsAllInOrder(['cerrarAlTray:true', 'listo']));
  });

  test('inicio con Windows activado por defecto, y se puede apagar', () async {
    await shell.init(const []);
    expect(startup.calls, [true]);
    expect(await shell.startWithWindows, isTrue);
    await shell.setStartWithWindows(false);
    expect(startup.calls.last, isFalse);
    expect(await shell.startWithWindows, isFalse);
  });

  test('registra la tarea de las 00:00 con el ejecutor falso', () async {
    await shell.init(const []);
    await settle();
    expect(runner.calls.single.$2.take(3), ['/Create', '/TN', 'Remi - resumen diario']);
  });

  test('abierto normalmente no muestra el resumen', () async {
    await shell.init(const []);
    expect(platform.shown, isEmpty);
  });

  test('--resumen muestra el resumen una sola vez por día', () async {
    await shell.init(const ['--resumen']);
    expect(platform.shown.single.id, NotificationIds.summary);
    expect(platform.shown.single.body, '1 para hoy · 1 vencido');
    expect(await shell.showDailySummaryIfDue(), isFalse);
    expect(platform.shown, hasLength(1));
  });

  test('inicio con Windows (--oculto) también muestra el resumen pendiente', () async {
    await shell.init(const ['--oculto']);
    expect(shell.launchArgs.startHidden, isTrue);
    expect(platform.shown.single.id, NotificationIds.summary);
  });

  test('a las 00:00 (cambio de día) muestra el resumen y reprograma', () async {
    await shell.init(const []);
    await shell.tick();
    expect(platform.shown, isEmpty);
    clock.now = DateTime(2026, 12, 14, 0, 0, 30);
    await shell.tick();
    expect(platform.shown.single.id, NotificationIds.summary);
    // Lo de ayer a las 18:00 ya quedó vencido.
    expect(platform.shown.single.body, '0 para hoy · 2 vencidos');
    await shell.tick();
    expect(platform.shown, hasLength(1));
  });

  test('la tarea programada con Remi abierto: la segunda instancia pasa --resumen', () async {
    await shell.init(const []);
    window.onSecondInstance!(const ['--resumen']);
    await settle();
    expect(platform.shown.single.id, NotificationIds.summary);
    expect(window.calls, isNot(contains('mostrar')));
  });

  test('abrir Remi otra vez muestra la ventana', () async {
    await shell.init(const []);
    window.onSecondInstance!(const []);
    await settle();
    expect(window.calls, contains('mostrar'));
  });

  test('menú: Abrir, Bloquear y Salir', () async {
    var locked = 0;
    final order = <String>[];
    shell.onLock = () => locked++;
    shell.onQuit = () async => order.add('onQuit');
    await shell.init(const []);

    tray.select('Abrir');
    await settle();
    expect(window.calls.last, 'mostrar');

    tray.select('Bloquear');
    expect(locked, 1);

    tray.select('Salir');
    await settle();
    expect(order, ['onQuit']);
    expect(tray.disposed, isTrue);
    expect(window.calls.last, 'salir');
  });

  test('clic en el icono muestra la ventana', () async {
    await shell.init(const []);
    tray.onActivate!();
    await settle();
    expect(window.calls.last, 'mostrar');
  });

  test('la primera vez que se cierra a la bandeja, avisa una sola vez', () async {
    await shell.init(const []);
    window.closeButton();
    await settle();
    window.closeButton();
    await settle();
    final hints = platform.shown.where((n) => n.id == NotificationIds.trayHint).toList();
    expect(hints, hasLength(1));
    expect(hints.single.body, contains('Salir'));
  });

  test('"Abrir" en una notificación muestra la ventana', () async {
    await shell.init(const ['--oculto']);
    platform.tap(const ParsedResponse(ResponseKind.abrir));
    await settle();
    expect(window.calls, contains('mostrar'));
  });

  test('sin icono en la bandeja: cerrar cierra y la ventana no queda escondida', () async {
    final noTray = _NoTrayPort();
    final s = DesktopShell(
      notifications: notifications,
      window: window,
      tray: noTray,
      startup: startup,
      store: store,
      clock: clock.call,
      tickEvery: const Duration(hours: 1),
    );
    await s.init(const ['--oculto']);
    expect(window.closeToTray, isFalse);
    expect(window.calls, contains('mostrar'));
    await s.dispose();
  });

  test('isSupported depende de la plataforma, sin fallar', () {
    expect(DesktopShell.isSupported, isA<bool>());
  });
}

/// Bandeja que no se puede mostrar (por ejemplo, Explorer sin barra de tareas).
class _NoTrayPort extends FakeTrayPort {
  @override
  Future<bool> show({
    required String tooltip,
    required List<TrayMenuEntry> menu,
    required void Function() onActivate,
  }) async =>
      false;
}
