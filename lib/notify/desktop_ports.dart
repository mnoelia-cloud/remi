// Piezas de escritorio (Windows) detrás de interfaces pequeñas, para probar
// DesktopShell sin bandeja, ventana ni registro reales.
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:tray_manager/tray_manager.dart' as tray;

import 'tray_icon_png.dart';

/// Una opción del menú de la bandeja (o un separador).
class TrayMenuEntry {
  const TrayMenuEntry(String this.label, void Function() this.onSelected);
  const TrayMenuEntry.separator()
      : label = null,
        onSelected = null;

  final String? label;
  final void Function()? onSelected;

  bool get isSeparator => label == null;
}

/// Icono en la bandeja del sistema.
abstract interface class TrayPort {
  /// Muestra el icono con [menu] (clic derecho). [onActivate] se llama con el
  /// clic izquierdo o el doble clic. Devuelve false si no se pudo.
  Future<bool> show({
    required String tooltip,
    required List<TrayMenuEntry> menu,
    required void Function() onActivate,
  });

  Future<void> dispose();
}

/// La ventana principal, manejada por el runner de Windows (C++).
abstract interface class WindowPort {
  /// [onSecondInstance]: otra copia de Remi se abrió con estos argumentos.
  /// [onHidden]: la ventana se escondió en la bandeja al cerrarla.
  void setHandlers({
    void Function(List<String> args)? onSecondInstance,
    void Function()? onHidden,
  });

  /// Si es true, cerrar la ventana la esconde en la bandeja en vez de salir.
  Future<void> setCloseToTray(bool enabled);

  /// Muestra, restaura y trae al frente la ventana.
  Future<void> show();

  Future<void> hide();

  Future<bool> isVisible();

  /// Cierra Remi de verdad.
  Future<void> quit();

  /// Avisa al runner que Dart ya escucha (entrega lo que tenía guardado).
  Future<void> ready();
}

/// Inicio con Windows.
abstract interface class StartupPort {
  Future<bool> isEnabled();
  Future<bool> setEnabled(bool enabled);
}

/// [WindowPort] real: canal `remi/escritorio` con `windows/runner/flutter_window.cpp`.
///
/// Dart → C++: `mostrar`, `ocultar`, `cerrarAlTray` (bool), `visible` → bool,
/// `salir`, `listo`. C++ → Dart: `otraInstancia` (lista de argumentos),
/// `ocultada`.
class RunnerWindowPort implements WindowPort {
  RunnerWindowPort({this._channel = const MethodChannel(channelName)});

  static const String channelName = 'remi/escritorio';

  final MethodChannel _channel;
  void Function(List<String> args)? _onSecondInstance;
  void Function()? _onHidden;

  @override
  void setHandlers({
    void Function(List<String> args)? onSecondInstance,
    void Function()? onHidden,
  }) {
    _onSecondInstance = onSecondInstance;
    _onHidden = onHidden;
    _channel.setMethodCallHandler(_handle);
  }

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'otraInstancia':
        final args = call.arguments;
        _onSecondInstance?.call(args is List ? [for (final a in args) '$a'] : const []);
      case 'ocultada':
        _onHidden?.call();
    }
    return null;
  }

  @override
  Future<void> setCloseToTray(bool enabled) =>
      _channel.invokeMethod<void>('cerrarAlTray', enabled);

  @override
  Future<void> show() => _channel.invokeMethod<void>('mostrar');

  @override
  Future<void> hide() => _channel.invokeMethod<void>('ocultar');

  @override
  Future<bool> isVisible() async => await _channel.invokeMethod<bool>('visible') ?? false;

  @override
  Future<void> quit() => _channel.invokeMethod<void>('salir');

  @override
  Future<void> ready() => _channel.invokeMethod<void>('listo');
}

/// [TrayPort] real con tray_manager 0.9 (API nativa de nativeapi).
class TrayManagerPort implements TrayPort {
  tray.TrayIcon? _icon;
  tray.Menu? _menu;
  final List<tray.MenuItem> _items = [];

  @override
  Future<bool> show({
    required String tooltip,
    required List<TrayMenuEntry> menu,
    required void Function() onActivate,
  }) async {
    await dispose();
    final icon = tray.TrayIcon.create();
    if (icon == null) return false;
    // Hay que guardar las referencias: si se pierden, el icono desaparece.
    _icon = icon;
    final image = tray.Image.fromBase64(base64Encode(remiSkullPng(scale: 2)));
    if (image != null) icon.icon = image;
    icon.setTooltip(tooltip);

    final nativeMenu = tray.Menu.create();
    if (nativeMenu != null) {
      _menu = nativeMenu;
      for (final entry in menu) {
        final label = entry.label;
        if (label == null) {
          nativeMenu.addSeparator();
          continue;
        }
        final item = tray.MenuItem.createWithLabelAndType(label, tray.MenuItemType.normal);
        if (item == null) continue;
        final onSelected = entry.onSelected;
        item.addListener((event) {
          if (event is tray.MenuItemClickedEvent) onSelected?.call();
        });
        nativeMenu.addItem(item);
        _items.add(item);
      }
      icon.setContextMenu(nativeMenu);
      icon.setContextMenuTrigger(tray.ContextMenuTrigger.rightClicked);
    }

    icon.addListener((event) {
      if (event is tray.TrayIconClickedEvent || event is tray.TrayIconDoubleClickedEvent) {
        onActivate();
      }
    });
    return icon.setVisible(true);
  }

  @override
  Future<void> dispose() async {
    _icon?.setVisible(false);
    _icon?.dispose();
    _icon = null;
    _menu?.dispose();
    _menu = null;
    for (final item in _items) {
      item.dispose();
    }
    _items.clear();
  }
}

/// [StartupPort] real con launch_at_startup 0.6 (en Windows sin empaquetar
/// escribe en HKCU\...\Run). Remi arranca con `--oculto`, en la bandeja.
class LaunchAtLoginStartupPort implements StartupPort {
  LaunchAtLoginStartupPort({
    required this.executablePath,
    this.arguments = const ['--oculto'],
  });

  static const String id = 'RemiApp.Remi';
  static const String displayName = 'Remi';

  final String executablePath;
  final List<String> arguments;
  LaunchAtLogin? _launch;

  LaunchAtLogin? get _impl {
    if (_launch != null) return _launch;
    if (!LaunchAtLogin.isSupported()) return null;
    return _launch = LaunchAtLogin.createWithIdAndDisplayName(id, displayName);
  }

  @override
  Future<bool> isEnabled() async => _impl?.isEnabled ?? false;

  @override
  Future<bool> setEnabled(bool enabled) async {
    final impl = _impl;
    if (impl == null) return false;
    if (!enabled) return impl.disable();
    impl.setProgram(executablePath, arguments);
    return impl.enable();
  }
}
