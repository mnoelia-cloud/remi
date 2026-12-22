// Bloqueo automático: tras un rato sin uso y al minimizar o pasar a segundo
// plano.
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'background_pause.dart';

/// Envuelve el contenido desbloqueado y llama a [onLock] cuando:
/// - pasan [timeout] sin toques, ratón, rueda ni teclado (5 min por defecto;
///   `null` lo desactiva), o
/// - la app se minimiza o pasa a segundo plano (estados `hidden`, `paused` o
///   `detached`), si [lockOnBackground] es `true`.
///
/// La actividad se cuenta en toda la app, no solo dentro de [child]: los
/// diálogos, el editor, los selectores y las vistas que se abren encima (en
/// otras rutas del Navigator) también cuentan como uso. Para eso escucha la
/// ruta global de punteros de [GestureBinding] y el teclado físico.
///
/// No bloquea en `inactive` (en Android aparece con el aviso de huella o un
/// permiso, y en Windows al perder el foco).
///
/// Con [pause] en curso, `hidden` y `paused` no bloquean hasta que vence su
/// plazo; `detached` (la pantalla se destruye) bloquea siempre.
///
/// [onLock] puede llamarse más de una vez (por ejemplo `hidden` y luego
/// `paused`): debe ser idempotente.
class AutoLock extends StatefulWidget {
  const AutoLock({
    super.key,
    required this.onLock,
    required this.child,
    this.timeout = const Duration(minutes: 5),
    this.lockOnBackground = true,
    this.clock,
    this.pause,
  });

  final VoidCallback onLock;
  final Widget child;
  final Duration? timeout;
  final bool lockOnBackground;

  /// Reloj para comprobar, al volver, si el tiempo se cumplió mientras la app
  /// estaba suspendida (los temporizadores pueden congelarse).
  final DateTime Function()? clock;

  /// Pausa acotada del bloqueo al pasar a segundo plano.
  final BackgroundLockPause? pause;

  @override
  State<AutoLock> createState() => _AutoLockState();
}

class _AutoLockState extends State<AutoLock> {
  Timer? _timer;
  late final AppLifecycleListener _lifecycle;
  late DateTime _lastActivity;

  DateTime _now() => (widget.clock ?? DateTime.now)();

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(onStateChange: _onLifecycle);
    HardwareKeyboard.instance.addHandler(_onKey);
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    widget.pause?.idleExpired = _idleExpired;
    _activity();
  }

  @override
  void didUpdateWidget(AutoLock old) {
    super.didUpdateWidget(old);
    if (old.pause != widget.pause) widget.pause?.idleExpired = _idleExpired;
    if (old.timeout != widget.timeout) _activity();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _lifecycle.dispose();
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  void _activity() {
    _lastActivity = _now();
    _timer?.cancel();
    final t = widget.timeout;
    if (t == null || t <= Duration.zero) return;
    _timer = Timer(t, _lock);
  }

  void _lock() {
    _timer?.cancel();
    _timer = null;
    widget.onLock();
  }

  void _onLifecycle(AppLifecycleState state) {
    switch (state) {
      case AppLifecycleState.hidden:
      case AppLifecycleState.paused:
        if (widget.lockOnBackground &&
            !(widget.pause?.coversBackground() ?? false)) {
          _lock();
        }
      case AppLifecycleState.detached:
        if (widget.lockOnBackground) _lock();
      case AppLifecycleState.resumed:
        if (_pauseExpired() || _idleExpired()) _lock();
      case AppLifecycleState.inactive:
        if (_pauseExpired()) _lock();
    }
  }

  bool _idleExpired() {
    final t = widget.timeout;
    return t != null &&
        t > Duration.zero &&
        _now().difference(_lastActivity) >= t;
  }

  bool _pauseExpired() =>
      widget.lockOnBackground && (widget.pause?.expiredWhileAway() ?? false);

  /// Recibe los eventos de puntero de toda la app, sin importar qué ruta o
  /// diálogo los recibe. No consume nada: solo reinicia la cuenta.
  void _onPointer(PointerEvent event) {
    if (event is PointerDownEvent ||
        event is PointerMoveEvent ||
        event is PointerHoverEvent ||
        event is PointerSignalEvent ||
        event is PointerPanZoomUpdateEvent) {
      _activity();
    }
  }

  bool _onKey(KeyEvent event) {
    _activity();
    return false; // no se consume: el teclado sigue funcionando
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
