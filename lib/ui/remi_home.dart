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

import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../domain/money.dart';
import '../domain/repository.dart';
import 'desktop/desktop_home.dart';
import 'documents/device_photo_source.dart';
import 'documents/photo_source.dart';
import 'home_request.dart';
import 'mobile/mobile_home.dart';
import 'money/contact_links.dart';
import 'plan/mlkit_photo_reader.dart';
import 'plan/photo_reader.dart';
import 'remi_controller.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_io.dart';
import 'widgets/common.dart';

export 'documents/photo_source.dart';
export 'home_request.dart';
export 'localization.dart';
export 'plan/photo_reader.dart';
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
    this.keepUnlocked,
    this.requests,
    this.loadWeeklyReview,
    this.setWeeklyReview,
    this.photoReader,
    this.documentPhotos,
    this.isLocked,
  });

  /// Fotos de documentos; por omisión, cámara o galería en Android y archivo en
  /// la PC.
  final DocumentPhotoSource? documentPhotos;

  /// Si Remi ya se bloqueó. En segundo plano no se dibujan cuadros y esta
  /// pantalla puede seguir montada un rato con la sesión cerrada.
  final bool Function()? isLocked;

  /// Envuelve lo que abre otra app (cámara, galería, archivos) para que Remi
  /// no se bloquee mientras tanto.
  final KeepUnlocked? keepUnlocked;

  /// Botón (+) del widget y aviso del domingo.
  final Stream<HomeRequest>? requests;

  /// Interruptor "Revisión del domingo". Sin las dos, no se muestra.
  final Future<bool> Function()? loadWeeklyReview;
  final Future<void> Function(bool)? setWeeklyReview;

  /// Lector de fotos del plan de pagos; por omisión en Android, cámara o
  /// galería con ML Kit. En la PC el plan de pagos no aparece.
  final PhotoReader? photoReader;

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

final PhotoReader _deviceReader = MlKitPhotoReader();
final DocumentPhotoSource _deviceDocumentPhotos = DeviceDocumentPhotoSource();

class _RemiHomeState extends State<RemiHome> {
  late RemiController _controller;
  Timer? _ticker;
  StreamSubscription<String>? _opens;
  StreamSubscription<HomeRequest>? _requests;

  PhotoReader? get _photos => defaultTargetPlatform == TargetPlatform.android
      ? (widget.photoReader ?? _deviceReader)
      : null;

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
    keepUnlocked: widget.keepUnlocked,
    photos: _photos,
    documentPhotos: widget.documentPhotos ?? _deviceDocumentPhotos,
    loadWeeklyReview: widget.loadWeeklyReview,
    setWeeklyReview: widget.setWeeklyReview,
    lockCheck: widget.isLocked,
  )..start();

  void _listenOpens() {
    _opens?.cancel();
    _opens = widget.openReminder?.listen((id) => _controller.requestOpen(id));
  }

  void _listenRequests() {
    _requests?.cancel();
    _requests = widget.requests?.listen((r) => _controller.requestHome(r));
  }

  @override
  void initState() {
    super.initState();
    _controller = _create();
    _listenOpens();
    _listenRequests();
    // Si Android cerró Remi con la cámara abierta, se borra lo que quedó.
    _photos?.discardLost();
    // Recalcula "hoy", "ayer", "08:00"… cada minuto (por ejemplo al pasar la medianoche).
    _ticker = Timer.periodic(const Duration(minutes: 1), (_) => _controller.tick());
  }

  @override
  void didUpdateWidget(RemiHome old) {
    super.didUpdateWidget(old);
    // Solo si cambia el stream: uno de una sola suscripción no se puede volver
    // a escuchar. El listener usa siempre el controlador actual.
    if (!identical(old.openReminder, widget.openReminder)) _listenOpens();
    if (!identical(old.requests, widget.requests)) _listenRequests();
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
        ..files = widget.backupFiles ?? const FilePickerBackupFiles()
        ..keepUnlocked = widget.keepUnlocked
        ..photos = _photos
        ..documentPhotos = widget.documentPhotos ?? _deviceDocumentPhotos
        ..loadWeeklyReview = widget.loadWeeklyReview
        ..setWeeklyReview = widget.setWeeklyReview
        ..lockCheck = widget.isLocked;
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
    _requests?.cancel();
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
