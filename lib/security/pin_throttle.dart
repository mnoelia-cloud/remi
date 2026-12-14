// Espera creciente tras PIN fallidos. Se guarda en el almacenamiento seguro,
// así que cerrar y abrir la app no la reinicia.
//
// En Windows todo el almacenamiento seguro es un solo archivo DPAPI que el
// plugin reescribe entero en cada escritura, y si un corte de luz lo deja a
// medias el plugin lo borra (y hay que usar el código de recuperación). Por
// eso aquí no se escribe nada que no haya cambiado: sin fallos guardados,
// [PinThrottle.reset] no toca el archivo.
import 'dart:convert';
import 'dart:math';

import 'secure_store.dart';

/// Cuántos intentos libres hay y cuánto se espera después.
class ThrottlePolicy {
  const ThrottlePolicy({
    this.freeAttempts = 5,
    this.delays = const [
      Duration(seconds: 30),
      Duration(minutes: 1),
      Duration(minutes: 5),
      Duration(minutes: 15),
      Duration(minutes: 30),
      Duration(hours: 1),
    ],
  });

  /// Fallos seguidos permitidos antes de la primera espera (para errores de
  /// dedo). Al llegar a este número de fallos empieza la espera.
  final int freeAttempts;

  /// Esperas en orden; la última se repite para siempre.
  final List<Duration> delays;

  /// Espera obligatoria después de [failures] fallos seguidos.
  Duration delayAfter(int failures) {
    if (failures < freeAttempts) return Duration.zero;
    final i = min(failures - freeAttempts, delays.length - 1);
    return delays[i];
  }

  /// Intentos que quedan antes de la primera espera.
  int attemptsBeforeWait(int failures) => max(0, freeAttempts - failures);
}

/// Contador persistente de fallos.
///
/// Con fallos ya guardados, [SecurityService] anota el intento ANTES de
/// comprobar el PIN ([recordAttempt]) y lo borra si acierta ([reset]): si
/// alguien cierra la app a mitad de la comprobación, el intento cuenta igual.
/// Sin fallos guardados, el intento se anota justo al saber que falló, para
/// que abrir con el PIN correcto no escriba nada (ver `unlockWithPin`).
class PinThrottle {
  PinThrottle({
    required this._store,
    required this._clock,
    this.policy = const ThrottlePolicy(),
  });

  static const storageKey = 'remi.sec.throttle';

  final SecureStore _store;
  final DateTime Function() _clock;
  final ThrottlePolicy policy;

  /// Fallos seguidos guardados.
  Future<int> failures() async => (await _load())?.failures ?? 0;

  /// Cuánto falta para poder intentar (cero si ya se puede).
  Future<Duration> remaining() async {
    final s = await _load();
    if (s == null) return Duration.zero;
    final delay = policy.delayAfter(s.failures);
    if (delay == Duration.zero) return Duration.zero;
    final now = _clock();
    if (now.isBefore(s.lastFailure)) {
      // El reloj retrocedió: la espera cuenta desde ahora, entera.
      await _save(_State(s.failures, now));
      return delay;
    }
    final left = s.lastFailure.add(delay).difference(now);
    return left.isNegative ? Duration.zero : left;
  }

  /// Anota un intento (se da por fallido hasta que [reset] diga lo contrario).
  /// Devuelve el nuevo número de fallos.
  Future<int> recordAttempt() async {
    final s = await _load();
    final n = (s?.failures ?? 0) + 1;
    await _save(_State(n, _clock()));
    return n;
  }

  /// El PIN fue correcto (o se usó huella o el código de recuperación).
  ///
  /// Si no hay nada guardado no escribe (en Windows, cada escritura reescribe
  /// el archivo DPAPI entero).
  Future<void> reset() async {
    if (await _store.contains(storageKey)) await _store.delete(storageKey);
  }

  Future<_State?> _load() async {
    final raw = await _store.read(storageKey);
    if (raw == null) return null;
    try {
      final j = jsonDecode(raw);
      final f = (j as Map)['f'], t = j['t'];
      if (f is int && t is int && f >= 0) {
        return _State(f, DateTime.fromMillisecondsSinceEpoch(t, isUtc: true));
      }
    } catch (_) {
      // Dañado: abajo se trata como si hubiera llegado al límite.
    }
    // Registro dañado: se reemplaza por uno válido que obliga a la primera
    // espera desde ahora (prudente, y no deja la app bloqueada para siempre).
    final s = _State(policy.freeAttempts, _clock());
    await _save(s);
    return s;
  }

  Future<void> _save(_State s) => _store.write(
        storageKey,
        jsonEncode({'f': s.failures, 't': s.lastFailure.millisecondsSinceEpoch}),
      );
}

class _State {
  _State(this.failures, DateTime lastFailure) : lastFailure = lastFailure.toUtc();

  final int failures;
  final DateTime lastFailure;
}
