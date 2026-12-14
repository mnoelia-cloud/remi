// Puerta de Remi: muestra la configuración inicial, el bloqueo o la
// recuperación y, al desbloquear, entrega la clave de la base al resto de la
// app. Incluye el bloqueo automático (AutoLock).
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'auto_lock.dart';
import 'key_crypto.dart' show wipe;
import 'security_service.dart';
import 'ui/lock_screen.dart';
import 'ui/lock_style.dart';
import 'ui/recovery_screen.dart';
import 'ui/setup_screen.dart';
import 'ui/skull.dart';

/// Lo que se dibuja cuando Remi está abierto.
///
/// [dbKey]: la clave de 32 bytes para `openRemiDatabase(key: dbKey)`
/// (inmodificable; no la guardes en ningún lado). Úsala o cópiala al
/// momento: al bloquear, Remi llena esos bytes con ceros.
/// [lockNow]: bloquea ya (botón "Bloquear").
typedef UnlockedBuilder = Widget Function(
  BuildContext context,
  List<int> dbKey,
  VoidCallback lockNow,
);

/// Para bloquear desde fuera del árbol desbloqueado (por ejemplo, la opción
/// "Bloquear" del menú de la bandeja en la PC).
class LockController extends ChangeNotifier {
  _LockGateState? _gate;

  /// `true` mientras Remi está bloqueado (o configurándose).
  bool get isLocked => _gate?._key == null;

  /// Bloquea si está abierto. No hace nada si ya está bloqueado.
  void lock() => _gate?._lockNow();

  void _changed() => notifyListeners();
}

class LockGate extends StatefulWidget {
  const LockGate({
    super.key,
    required this.builder,
    this.service,
    this.controller,
    this.autoLockAfter = const Duration(minutes: 5),
    this.lockOnBackground = true,
    this.onLocked,
  });

  final UnlockedBuilder builder;

  /// Por defecto, [SecurityService.forThisDevice].
  final SecurityService? service;

  final LockController? controller;

  /// Bloqueo por inactividad (`null` lo desactiva).
  final Duration? autoLockAfter;

  /// Bloquear al minimizar o pasar a segundo plano.
  final bool lockOnBackground;

  /// Se llama cada vez que Remi se bloquea (después de quitar el contenido).
  final VoidCallback? onLocked;

  @override
  State<LockGate> createState() => _LockGateState();
}

enum _Phase { loading, setup, locked, recovery, unlocked, error }

class _LockGateState extends State<LockGate> {
  late final SecurityService _service =
      widget.service ?? SecurityService.forThisDevice();

  _Phase _phase = _Phase.loading;
  Uint8List? _key;
  int _session = 0;
  bool _lostStorage = false;
  bool _recoveryFromLock = false;

  @override
  void initState() {
    super.initState();
    widget.controller?._gate = this;
    _loadStatus();
  }

  @override
  void didUpdateWidget(LockGate old) {
    super.didUpdateWidget(old);
    if (old.controller != widget.controller) {
      if (old.controller?._gate == this) old.controller?._gate = null;
      widget.controller?._gate = this;
    }
  }

  @override
  void dispose() {
    if (widget.controller?._gate == this) widget.controller?._gate = null;
    _dropKey();
    super.dispose();
  }

  /// Llena la clave con ceros y la suelta. La vista que recibió el `builder`
  /// apunta a estos mismos bytes, así que también queda en ceros.
  void _dropKey() {
    wipe(_key);
    _key = null;
  }

  Future<void> _loadStatus() async {
    setState(() => _phase = _Phase.loading);
    try {
      final status = await _service.status();
      if (!mounted) return;
      setState(() {
        switch (status) {
          case SecurityStatus.notSetUp:
            _phase = _Phase.setup;
          case SecurityStatus.locked:
            _phase = _Phase.locked;
          case SecurityStatus.needsRecovery:
            _lostStorage = true;
            _recoveryFromLock = false;
            _phase = _Phase.recovery;
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _phase = _Phase.error);
    }
  }

  /// Se queda con la única copia de la clave: la recibida se borra.
  void _unlocked(Uint8List key) {
    final copy = Uint8List.fromList(key);
    wipe(key);
    if (!mounted) {
      wipe(copy);
      return;
    }
    setState(() {
      wipe(_key); // por si quedaba una de antes
      _key = copy;
      _session++;
      _phase = _Phase.unlocked;
    });
    widget.controller?._changed();
  }

  void _lockNow() {
    if (!mounted || _phase != _Phase.unlocked) return;
    setState(() {
      _dropKey();
      _phase = _Phase.locked;
    });
    widget.controller?._changed();
    widget.onLocked?.call();
  }

  @override
  Widget build(BuildContext context) {
    switch (_phase) {
      case _Phase.loading:
        return const LockScaffold(children: [Skull()]);
      case _Phase.setup:
        return SetupScreen(service: _service, onDone: _unlocked);
      case _Phase.locked:
        return LockScreen(
          key: ValueKey('lock-$_session'),
          service: _service,
          onUnlocked: _unlocked,
          onForgotPin: () => setState(() {
            _lostStorage = false;
            _recoveryFromLock = true;
            _phase = _Phase.recovery;
          }),
        );
      case _Phase.recovery:
        return RecoveryScreen(
          service: _service,
          lostStorage: _lostStorage,
          onRecovered: _unlocked,
          onCancel: _recoveryFromLock
              ? () => setState(() => _phase = _Phase.locked)
              : null,
        );
      case _Phase.error:
        return LockScaffold(children: [
          const Skull(),
          const SizedBox(height: 16),
          const Text('No se pudo abrir la llave de Remi',
              style: LockStyle.title, textAlign: TextAlign.center),
          const SizedBox(height: 10),
          const Text(
            'La llave guardada en este equipo está dañada. Si tienes tu código '
            'de recuperación, puedes intentar recuperarla.',
            style: LockStyle.body,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 18),
          FilledButton(
            style: LockStyle.primaryButton,
            onPressed: _loadStatus,
            child: const Text('Reintentar'),
          ),
          const SizedBox(height: 8),
          TextButton(
            style: LockStyle.secondaryButton,
            onPressed: () => setState(() {
              _lostStorage = true;
              _recoveryFromLock = false;
              _phase = _Phase.recovery;
            }),
            child: const Text('Usar código de recuperación'),
          ),
        ]);
      case _Phase.unlocked:
        final key = _key!.asUnmodifiableView();
        return ColoredBox(
          color: RemiColors.bg,
          child: AutoLock(
            timeout: widget.autoLockAfter,
            lockOnBackground: widget.lockOnBackground,
            clock: _service.clock,
            onLock: _lockNow,
            child: KeyedSubtree(
              key: ValueKey('remi-$_session'),
              child: Builder(
                builder: (context) => widget.builder(context, key, _lockNow),
              ),
            ),
          ),
        );
    }
  }
}
