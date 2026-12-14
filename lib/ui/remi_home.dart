// Punto de unión de la interfaz (ver PLAN.md): el líder lo pone dentro de
// LockGate en lib/main.dart, ya con el repositorio abierto.
//
//   RemiHome(repository: repo, onLock: lockNow)
//
// En Windows, Linux o macOS siempre se ve la PC (DesktopHome), que se adapta al
// ancho de la ventana. En Android o iOS: desde 1000 de ancho la PC; si no, las
// pestañas del celular (MobileHome).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/repository.dart';
import 'desktop/desktop_home.dart';
import 'mobile/mobile_home.dart';
import 'remi_controller.dart';
import 'widgets/common.dart';

export 'localization.dart';

class RemiHome extends StatefulWidget {
  const RemiHome({super.key, required this.repository, this.onLock, this.clock, this.personName});

  /// Única fuente de datos de la interfaz.
  final ReminderRepository repository;

  /// Bloquear ahora (candado de la barra superior y "Bloquear ahora" en Ajustes).
  final VoidCallback? onLock;

  /// Hora actual; por defecto [DateTime.now]. Las pruebas pasan una fija.
  final DateTime Function()? clock;

  /// Opcional: nombre de la persona de un recordatorio (`personId`), para la
  /// fila "Persona" del detalle. Sin esto, esa fila no aparece.
  final String? Function(String personId)? personName;

  @override
  State<RemiHome> createState() => _RemiHomeState();
}

class _RemiHomeState extends State<RemiHome> {
  late RemiController _controller;
  Timer? _ticker;

  RemiController _create() => RemiController(
    repository: widget.repository,
    clock: widget.clock,
    onLock: widget.onLock,
    personName: widget.personName,
  )..start();

  @override
  void initState() {
    super.initState();
    _controller = _create();
    // Recalcula "hoy", "ayer", "08:00"… cada minuto (por ejemplo al pasar la medianoche).
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _controller.tick());
  }

  @override
  void didUpdateWidget(RemiHome old) {
    super.didUpdateWidget(old);
    if (!identical(old.repository, widget.repository)) {
      _controller.dispose();
      _controller = _create();
    } else {
      final lockChanged = (old.onLock == null) != (widget.onLock == null);
      _controller
        ..clock = widget.clock ?? DateTime.now
        ..onLock = widget.onLock
        ..personName = widget.personName;
      if (lockChanged) {
        // Mostrar u ocultar el candado después de este cuadro.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _controller.tick();
        });
      }
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RemiScope(
      controller: _controller,
      child: LayoutBuilder(
        builder: (context, box) => isDesktopPlatform() || box.maxWidth >= kWideLayoutMinWidth
            ? const DesktopHome()
            : const MobileHome(),
      ),
    );
  }
}
