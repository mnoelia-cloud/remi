// Punto de unión de la interfaz (ver PLAN.md): el líder lo pone dentro de
// LockGate en lib/main.dart, ya con el repositorio abierto.
//
//   RemiHome(
//     repository: repo,
//     money: repo,          // personas y pagos (fase 2)
//     settings: repo,       // ojito "Ocultar montos"
//     openReminder: taps,   // ids de los avisos tocados
//     onLock: lockNow,
//   )
//
// En Windows, Linux o macOS siempre se ve la PC (DesktopHome), que se adapta al
// ancho de la ventana. En Android o iOS: desde 1000 de ancho la PC; si no, las
// pestañas del celular (MobileHome).
import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../domain/money.dart';
import '../domain/repository.dart';
import 'desktop/desktop_home.dart';
import 'mobile/mobile_home.dart';
import 'money/contact_links.dart';
import 'remi_controller.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_io.dart';
import 'widgets/common.dart';

export 'localization.dart';
export 'sync/sync_controller.dart';
export 'sync/sync_io.dart' show BackupFiles, FilePickerBackupFiles, PickedBackup, QrScanResult, QrScanStatus, QrScanner, scanQrWithCamera;

class RemiHome extends StatefulWidget {
  const RemiHome({
    super.key,
    required this.repository,
    this.onLock,
    this.clock,
    this.personName,
    this.money,
    this.settings,
    this.openReminder,
    this.openUrl,
    this.sync,
    this.backup,
    this.qrScanner,
    this.backupFiles,
  });

  /// Sincronización y emparejamiento (fase 3). Sin esto, Ajustes muestra un aviso.
  final SyncController? sync;

  /// Crear y restaurar el respaldo (fase 3). Sin esto, Ajustes muestra un aviso.
  final BackupController? backup;

  /// Escáner de QR del celular; por omisión, la cámara (mobile_scanner).
  final QrScanner? qrScanner;

  /// Guardar y abrir el `.remibak`; por omisión, file_picker.
  final BackupFiles? backupFiles;

  /// Única fuente de datos de la interfaz.
  final ReminderRepository repository;

  /// Bloquear ahora (candado de la barra superior y "Bloquear ahora" en Ajustes).
  final VoidCallback? onLock;

  /// Hora actual; por defecto [DateTime.now]. Las pruebas pasan una fija.
  final DateTime Function()? clock;

  /// Opcional: nombre de la persona de un recordatorio (`personId`), para la
  /// fila "Persona" del detalle. Sin esto, esa fila no aparece.
  final String? Function(String personId)? personName;

  /// Personas y pagos (fase 2). Sin esto, la pestaña Dinero muestra un aviso
  /// y no hay pagos parciales ni mensaje.
  final MoneyRepository? money;

  /// Dónde se guarda el ojito ("Ocultar montos"). Sin esto, empieza visible y
  /// no se recuerda.
  final SettingsStore? settings;

  /// Ids de recordatorios para abrir (por ejemplo, al tocar un aviso). En la
  /// PC se elige y se muestra su detalle; en el celular se abre su detalle.
  final Stream<String>? openReminder;

  /// Quién abre WhatsApp o SMS; por defecto `url_launcher` (solo esos dos
  /// esquemas). Las pruebas pasan uno falso.
  final UrlOpener? openUrl;

  @override
  State<RemiHome> createState() => _RemiHomeState();
}

class _RemiHomeState extends State<RemiHome> {
  late RemiController _controller;
  Timer? _ticker;
  StreamSubscription<String>? _opens;

  RemiController _create() => RemiController(
    repository: widget.repository,
    clock: widget.clock,
    onLock: widget.onLock,
    personName: widget.personName,
    money: widget.money,
    settings: widget.settings,
    openUrl: widget.openUrl ?? openContactLink,
    sync: widget.sync,
    backup: widget.backup,
    scanner: widget.qrScanner,
    files: widget.backupFiles,
  )..start();

  void _listenOpens() {
    _opens?.cancel();
    _opens = widget.openReminder?.listen((id) => _controller.requestOpen(id));
  }

  @override
  void initState() {
    super.initState();
    _controller = _create();
    _listenOpens();
    // Recalcula "hoy", "ayer", "08:00"… cada minuto (por ejemplo al pasar la medianoche).
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _controller.tick());
  }

  @override
  void didUpdateWidget(RemiHome old) {
    super.didUpdateWidget(old);
    // Solo si cambia el stream: uno de una sola suscripción no se puede volver
    // a escuchar. El listener usa siempre el controlador actual.
    if (!identical(old.openReminder, widget.openReminder)) _listenOpens();
    if (!identical(old.repository, widget.repository) ||
        !identical(old.money, widget.money) ||
        !identical(old.settings, widget.settings)) {
      _controller.dispose();
      _controller = _create();
    } else {
      _controller.openUrl = widget.openUrl ?? openContactLink;
      _controller
        ..sync = widget.sync
        ..backup = widget.backup
        ..scanner = widget.qrScanner ?? scanQrWithCamera
        ..files = widget.backupFiles ?? const FilePickerBackupFiles();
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
    _opens?.cancel();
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
