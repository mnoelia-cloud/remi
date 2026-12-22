// Pausa acotada del bloqueo al pasar a segundo plano, mientras está abierto un
// selector del sistema (cámara, galería o archivos).
//
// El plazo se cuenta desde que empieza la primera acción y se comprueba de dos
// formas: con un temporizador y con el reloj en cada cambio de ciclo de vida
// (en segundo plano los temporizadores pueden congelarse).
import 'dart:async';

import 'package:flutter/widgets.dart';

class BackgroundLockPause {
  BackgroundLockPause({
    required this.clock,
    required this.onExpired,
    this.grace = const Duration(seconds: 2),
  });

  final DateTime Function() clock;

  /// Bloquea: se venció el plazo (o la acción terminó) estando fuera.
  final VoidCallback onExpired;

  /// Margen para volver cuando la acción termina y Remi todavía figura en
  /// segundo plano: en Android el resultado del selector puede llegar antes que
  /// el `resumed`.
  final Duration grace;

  /// Lo pone AutoLock: `true` si ya se cumplió el plazo de inactividad (su
  /// temporizador puede estar congelado en segundo plano).
  bool Function()? idleExpired;

  int _active = 0;
  DateTime? _start;
  DateTime? _deadline; // `null`: no hay pausa
  DateTime? _graceEnd;
  bool _timedOut = false;
  bool _outside = false; // se salió de Remi durante la pausa
  bool _disposed = false;
  Timer? _timer;

  bool get _inBackground => switch (WidgetsBinding.instance.lifecycleState) {
        AppLifecycleState.hidden ||
        AppLifecycleState.paused ||
        AppLifecycleState.detached =>
          true,
        _ => false,
      };

  bool get _expired {
    final deadline = _deadline;
    if (deadline == null) return false;
    final now = clock();
    final graceEnd = _graceEnd;
    return _timedOut ||
        now.isBefore(_start!) || // atrasaron el reloj
        !now.isBefore(deadline) ||
        (graceEnd != null && !now.isBefore(graceEnd));
  }

  /// Ejecuta [action] sin que pasar a segundo plano bloquee, hasta [max].
  Future<T> run<T>(Future<T> Function() action, Duration max) async {
    if (_disposed) return action();
    _begin(max);
    try {
      return await action();
    } finally {
      _end();
    }
  }

  void _begin(Duration max) {
    // Ya venció estando fuera (con el temporizador congelado): una acción nueva
    // no puede borrar ese vencimiento.
    if (_inBackground && _expired) {
      onExpired();
      return;
    }
    final now = clock();
    final end = now.add(max);
    final current = _deadline;
    // Un plazo en curso solo se puede acortar. Uno nuevo empieza si no había, o
    // si el anterior venció y la persona está en Remi.
    if (current == null || (_expired && !_inBackground)) {
      _start = now;
      _deadline = end;
      _timedOut = false;
      _outside = _inBackground;
    } else if (end.isBefore(current)) {
      _deadline = end;
    }
    _graceEnd = null;
    _active++;
    _schedule();
  }

  void _end() {
    if (_disposed) return;
    _active--;
    // El vencimiento se resuelve aquí, antes de que quien llamó reciba el
    // resultado, aunque queden otras acciones en curso.
    if ((idleExpired?.call() ?? false) ||
        ((_inBackground || _outside) && _expired)) {
      onExpired();
      return;
    }
    if (_active > 0) return;
    if (!_inBackground) {
      _clear();
    } else {
      _outside = true;
      _graceEnd = clock().add(grace);
      _schedule();
    }
  }

  /// Al pasar a `hidden` o `paused` (también de regreso, camino a `resumed`):
  /// `true` si la pausa evita el bloqueo.
  bool coversBackground() {
    if (_deadline == null) return false;
    _outside = true;
    return !_expired;
  }

  /// Al volver a `inactive` o `resumed`: `true` si hay que bloquear porque se
  /// pasó el plazo estando fuera.
  bool expiredWhileAway() {
    if (_outside && _expired) return true;
    _outside = false;
    if (_active == 0) _clear();
    return false;
  }

  void _schedule() {
    _timer?.cancel();
    _timer = null;
    var end = _deadline;
    if (end == null || _timedOut) return;
    var isGrace = false;
    final graceEnd = _graceEnd;
    if (graceEnd != null && graceEnd.isBefore(end)) {
      end = graceEnd;
      isGrace = true;
    }
    final left = end.difference(clock());
    _timer = Timer(left.isNegative ? Duration.zero : left, () {
      if (_inBackground) {
        onExpired();
      } else if (!isGrace) {
        _timedOut = true; // en Remi no bloquea; al salir, sí
      }
    });
  }

  void _clear() {
    _timer?.cancel();
    _timer = null;
    _start = _deadline = _graceEnd = null;
    _timedOut = _outside = false;
  }

  void dispose() {
    _disposed = true;
    _clear();
  }
}
