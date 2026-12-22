// Pantalla de bloqueo: calavera, teclado de PIN, huella en Android y espera
// creciente con cuenta regresiva.
import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../biometrics.dart';
import '../key_crypto.dart' show wipe;
import '../security_service.dart';
import 'fingerprint.dart';
import 'lock_style.dart';
import 'pin_entry.dart';
import 'skull.dart';

class LockScreen extends StatefulWidget {
  const LockScreen({
    super.key,
    required this.service,
    required this.onUnlocked,
    required this.onForgotPin,
    this.offerBiometrics = true,
  });

  /// Lanzar la huella sola al aparecer (no tras "Bloquear ahora"). Al volver
  /// de segundo plano se ofrece igual.
  final bool offerBiometrics;

  final SecurityService service;
  final ValueChanged<Uint8List> onUnlocked;
  final VoidCallback onForgotPin;

  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  bool _busy = false;
  bool _bioReady = false;
  bool _bioInFlight = false;
  bool _promptOnResume = false;
  String? _message;
  DateTime? _waitUntil;
  Timer? _ticker;
  late final AppLifecycleListener _lifecycle;

  SecurityService get _service => widget.service;

  Duration get _waitLeft {
    final until = _waitUntil;
    if (until == null) return Duration.zero;
    final left = until.difference(_service.clock());
    return left.isNegative ? Duration.zero : left;
  }

  bool get _waiting => _waitLeft > Duration.zero;

  @override
  void initState() {
    super.initState();
    // Al volver de segundo plano (hidden → inactive → resumed) se ofrece la
    // huella una vez. No en cada `resumed`: el propio aviso de huella pasa por
    // `inactive` y volvería a abrirse sin fin.
    _lifecycle = AppLifecycleListener(
      onShow: () => _promptOnResume = true,
      onResume: () {
        if (_promptOnResume) {
          _promptOnResume = false;
          _tryBiometrics();
        }
      },
    );
    _load();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final remaining = await _service.lockoutRemaining();
    final bio = await _service.biometricsReady();
    if (!mounted) return;
    setState(() => _bioReady = bio);
    if (remaining > Duration.zero) {
      _startWait(remaining, 'Demasiados intentos.');
    }
    final state = WidgetsBinding.instance.lifecycleState;
    if (bio &&
        widget.offerBiometrics &&
        (state == null || state == AppLifecycleState.resumed)) {
      _tryBiometrics();
    }
  }

  void _startWait(Duration wait, String message) {
    _ticker?.cancel();
    setState(() {
      _message = message;
      _waitUntil = _service.clock().add(wait);
    });
    _ticker = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      if (!_waiting) {
        t.cancel();
        setState(() {
          _waitUntil = null;
          _message = null;
        });
      } else {
        setState(() {});
      }
    });
  }

  Future<void> _submit(String pin) async {
    if (_busy || _waiting) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final result = await _service.unlockWithPin(pin);
    if (!mounted) {
      if (result is Unlocked) wipe(result.key); // nadie la va a usar
      return;
    }
    setState(() => _busy = false);
    switch (result) {
      case Unlocked(:final key):
        widget.onUnlocked(key);
      case WrongPin(:final attemptsBeforeWait, :final wait):
        if (wait > Duration.zero) {
          _startWait(wait, 'PIN incorrecto.');
        } else {
          setState(() => _message = attemptsBeforeWait == 1
              ? 'PIN incorrecto. Te queda 1 intento antes de tener que esperar.'
              : 'PIN incorrecto. Te quedan $attemptsBeforeWait intentos antes '
                  'de tener que esperar.');
        }
      case LockedOut(:final remaining):
        _startWait(remaining, 'Demasiados intentos.');
      case BiometricNotPassed():
        break;
    }
  }

  Future<void> _tryBiometrics() async {
    if (!_bioReady || _bioInFlight || _busy || !mounted) return;
    setState(() {
      _bioInFlight = true;
      if (!_waiting) _message = null;
    });
    final result = await _service.unlockWithBiometrics();
    if (!mounted) {
      if (result is Unlocked) wipe(result.key); // nadie la va a usar
      return;
    }
    setState(() => _bioInFlight = false);
    switch (result) {
      case Unlocked(:final key):
        widget.onUnlocked(key);
      case BiometricNotPassed(:final outcome):
        final msg = switch (outcome) {
          BiometricOutcome.failed => 'No te reconoció. Usa tu PIN.',
          BiometricOutcome.lockedOut =>
            'La huella está bloqueada por ahora. Usa tu PIN.',
          BiometricOutcome.unavailable =>
            'La huella o el rostro no están disponibles. Usa tu PIN.',
          _ => null,
        };
        if (msg != null && !_waiting) setState(() => _message = msg);
      default:
        break;
    }
  }

  static String _fmt(Duration d) {
    final s = d.inSeconds + (d.inMilliseconds % 1000 > 0 ? 1 : 0);
    final h = s ~/ 3600, m = (s % 3600) ~/ 60, sec = s % 60;
    final ss = sec.toString().padLeft(2, '0');
    if (h > 0) return '$h:${m.toString().padLeft(2, '0')}:$ss';
    return '$m:$ss';
  }

  @override
  Widget build(BuildContext context) {
    final waiting = _waiting;
    final enabled = !_busy && !waiting && !_bioInFlight;
    return LockScaffold(children: [
      const Skull(),
      const SizedBox(height: 12),
      Semantics(
        header: true,
        child: const Text('Remi está bloqueado',
            style: LockStyle.title, textAlign: TextAlign.center),
      ),
      const SizedBox(height: 6),
      Text(
        _bioReady ? 'Usa tu huella o escribe tu PIN' : 'Escribe tu PIN',
        style: LockStyle.body,
        textAlign: TextAlign.center,
      ),
      const SizedBox(height: 16),
      PinEntry(
        enabled: enabled,
        onSubmit: _submit,
        bottomLeft: _bioReady
            ? PadKey(
                label: 'Usar huella o rostro',
                enabled: !_busy && !_bioInFlight,
                onTap: _tryBiometrics,
                child: const FingerprintGlyph(),
              )
            : null,
      ),
      const SizedBox(height: 14),
      SizedBox(
        height: 72,
        child: Semantics(
          liveRegion: true,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_busy)
                const Text('Comprobando…', style: LockStyle.body)
              else if (_message != null)
                Text(_message!, style: LockStyle.error, textAlign: TextAlign.center),
              if (waiting)
                Text(
                  'Espera ${_fmt(_waitLeft)} para volver a intentar.',
                  style: LockStyle.body,
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      ),
      TextButton(
        style: LockStyle.secondaryButton,
        onPressed: _busy ? null : widget.onForgotPin,
        child: const Text('¿Olvidaste tu PIN?'),
      ),
    ]);
  }
}
