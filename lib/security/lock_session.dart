// Una sesión desbloqueada: sirve para saber, al momento y sin esperar un
// cuadro, que Remi ya se bloqueó.
import 'package:flutter/foundation.dart';

/// Nace con cada desbloqueo y se bloquea una sola vez, para siempre: tras
/// volver a desbloquear hay una sesión nueva y esta sigue bloqueada.
///
/// Se obtiene con `LockController.session`.
class LockSession {
  final List<VoidCallback> _listeners = [];
  bool _locked = false;

  /// `true` desde el instante en que Remi se bloquea (la clave ya está en
  /// ceros), aunque la pantalla todavía no se haya redibujado. Compruébalo
  /// después de cada `await` antes de abrir rutas, avisos o usar la base.
  bool get isLocked => _locked;

  /// [onLock] se llama una sola vez, de forma síncrona dentro del bloqueo,
  /// antes de `LockGate.onLocked` y antes de que siga cualquier código que
  /// esperaba con `await`. Si la sesión ya está bloqueada, se llama ahora
  /// mismo. Devuelve cómo quitarlo (hazlo en `dispose`).
  VoidCallback addLockListener(VoidCallback onLock) {
    if (_locked) {
      onLock();
      return () {};
    }
    _listeners.add(onLock);
    return () => _listeners.remove(onLock);
  }
}

/// Solo para LockGate (security.dart no la exporta).
extension LockSessionControl on LockSession {
  void markLocked() => _locked = true;

  /// Avisa una vez. Un aviso que falla no impide los demás.
  void notifyLocked() {
    final listeners = List.of(_listeners);
    _listeners.clear();
    for (final listener in listeners) {
      runLockCallback(listener);
    }
  }

  void dropListeners() => _listeners.clear();
}

/// Ejecuta un aviso de bloqueo sin dejar que su error corte el resto.
void runLockCallback(VoidCallback? callback) {
  try {
    callback?.call();
  } catch (error, stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: error,
      stack: stack,
      library: 'remi/security',
      context: ErrorDescription('al avisar que Remi se bloqueó'),
    ));
  }
}
