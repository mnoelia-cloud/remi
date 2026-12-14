// Integración de escritorio de Remi en Windows:
// - icono en la bandeja con Abrir, Bloquear y Salir;
// - cerrar la ventana la esconde en la bandeja (avisa una vez);
// - inicio con Windows en la bandeja (`--oculto`);
// - resumen del día a las 00:00 con "Abrir" y "Recordar a las 8:00";
// - tarea programada de respaldo (`--resumen`), por si la PC estaba apagada.
// La instancia única la resuelve el runner en C++ (windows/runner).
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'desktop_ports.dart';
import 'launch_args.dart';
import 'notification_ids.dart';
import 'notification_service.dart';
import 'notification_texts.dart';
import 'ports.dart';
import 'time_math.dart';
import 'win32_native.dart';
import 'windows_task.dart';

class DesktopShell {
  DesktopShell({
    required this.notifications,
    required this._window,
    required this._tray,
    required this._startup,
    required this._store,
    this._summaryTask,
    this._clock = DateTime.now,
    this.tickEvery = const Duration(minutes: 1),
  });

  /// La integración real de Windows. Usa el mismo almacenamiento que
  /// [notifications] (el archivo cifrado propio de los avisos) y corre
  /// schtasks.exe sin mostrar una consola.
  factory DesktopShell.forWindows({required NotificationService notifications}) {
    final store = notifications.store;
    final exe = Platform.resolvedExecutable;
    return DesktopShell(
      notifications: notifications,
      window: RunnerWindowPort(),
      tray: TrayManagerPort(),
      startup: LaunchAtLoginStartupPort(executablePath: exe),
      store: store,
      summaryTask: SummaryTaskScheduler(
        runner: const HiddenProcessCommandRunner(),
        store: store,
        executablePath: exe,
        userId: SummaryTaskScheduler.currentUserId(),
      ),
    );
  }

  /// Solo en Windows.
  static bool get isSupported => !kIsWeb && Platform.isWindows;

  static const String startWithWindowsKey = 'remi.notify.inicioConWindows';
  static const String trayHintShownKey = 'remi.notify.avisoBandeja';

  final NotificationService notifications;
  final WindowPort _window;
  final TrayPort _tray;
  final StartupPort _startup;
  final KeyValueStore _store;
  final SummaryTaskScheduler? _summaryTask;
  final NowFn _clock;

  /// Cada cuánto se revisa si cambió el día (para el resumen de las 00:00).
  final Duration tickEvery;

  /// "Bloquear" en el menú de la bandeja. Conéctalo al `lockNow` de LockGate.
  VoidCallback? onLock;

  /// Antes de salir de verdad (por ejemplo, cerrar la base de datos).
  Future<void> Function()? onQuit;

  LaunchArgs _args = const LaunchArgs();
  DateTime? _lastDay;
  Timer? _timer;
  bool _started = false;
  bool _quitting = false;

  /// Cómo se abrió Remi en esta ejecución.
  LaunchArgs get launchArgs => _args;

  /// Arranca la integración. [args] son los argumentos de `main`.
  Future<void> init(List<String> args) async {
    if (_started) return;
    _started = true;
    _args = LaunchArgs.parse(args);
    notifications.onOpenRequested = () => unawaited(showWindow());
    _window.setHandlers(onSecondInstance: _onSecondInstance, onHidden: _onHidden);
    var trayShown = false;
    await _safe(() async {
      trayShown = await _tray.show(
        tooltip: NotificationTexts.trayTooltip,
        menu: [
          TrayMenuEntry(NotificationTexts.menuOpen, () => unawaited(showWindow())),
          TrayMenuEntry(NotificationTexts.menuLock, () => onLock?.call()),
          const TrayMenuEntry.separator(),
          TrayMenuEntry(NotificationTexts.menuQuit, () => unawaited(quit())),
        ],
        onActivate: () => unawaited(showWindow()),
      );
    });
    // Sin icono en la bandeja, cerrar la ventana cierra Remi (si no, quedaría
    // escondido sin forma de volver).
    await _safe(() => _window.setCloseToTray(trayShown));
    if (!trayShown && _args.startHidden) await showWindow();
    await _safe(_applyStartWithWindows);
    final task = _summaryTask;
    if (task != null) unawaited(_safe(task.ensureRegistered));

    _lastDay = localDay(_clock());
    // Al encender la PC (inicio con Windows) o desde la tarea programada, el
    // resumen sale si hoy todavía no salió.
    if (_args.summary || _args.hidden) await showDailySummaryIfDue();
    _timer = Timer.periodic(tickEvery, (_) => unawaited(tick()));
    await _safe(_window.ready);
  }

  /// Revisa si cambió el día: si sí, muestra el resumen y reprograma los
  /// avisos. La llama un temporizador cada [tickEvery].
  Future<void> tick() async {
    final today = localDay(_clock());
    if (_lastDay == today) return;
    _lastDay = today;
    await showDailySummaryIfDue();
    await notifications.refresh();
  }

  /// Muestra el resumen de hoy si todavía no se mostró. Devuelve true si lo
  /// mostró.
  Future<bool> showDailySummaryIfDue() async {
    final today = localDay(_clock());
    final last = await notifications.summaryCache.lastShownDay();
    if (last != null && !last.isBefore(today)) return false;
    await notifications.summaryCache.markShown(today);
    await _safe(notifications.showDailySummary);
    return true;
  }

  Future<void> showWindow() => _safe(_window.show);

  Future<void> hideToTray() => _safe(_window.hide);

  /// Sale de verdad: [onQuit], quita el icono y cierra la ventana.
  Future<void> quit() async {
    if (_quitting) return;
    _quitting = true;
    _timer?.cancel();
    final beforeQuit = onQuit;
    if (beforeQuit != null) await _safe(beforeQuit);
    await _safe(_tray.dispose);
    await _safe(_window.quit);
  }

  /// Inicio con Windows (activado por defecto).
  Future<bool> get startWithWindows async =>
      (await _store.read(startWithWindowsKey)) != 'no';

  Future<void> setStartWithWindows(bool enabled) async {
    await _store.write(startWithWindowsKey, enabled ? 'si' : 'no');
    await _safe(_applyStartWithWindows);
  }

  Future<void> dispose() async {
    _timer?.cancel();
    await _safe(_tray.dispose);
  }

  Future<void> _applyStartWithWindows() async {
    // Reescribe la ruta cada vez por si Remi cambió de carpeta.
    await _startup.setEnabled(await startWithWindows);
  }

  void _onSecondInstance(List<String> args) {
    final parsed = LaunchArgs.parse(args);
    if (parsed.summary) {
      unawaited(showDailySummaryIfDue());
    } else if (!parsed.startHidden) {
      unawaited(showWindow());
    }
  }

  void _onHidden() {
    unawaited(_safe(() async {
      if (await _store.read(trayHintShownKey) != null) return;
      await _store.write(trayHintShownKey, '1');
      await notifications.showInfo(
        id: NotificationIds.trayHint,
        title: NotificationTexts.trayHintTitle,
        body: NotificationTexts.trayHintBody,
      );
    }));
  }

  static Future<void> _safe(FutureOr<void> Function() job) async {
    try {
      await job();
    } catch (e) {
      // Solo el tipo de error: nada de datos en el registro.
      debugPrint('Remi escritorio: falló una operación (${e.runtimeType}).');
    }
  }
}
