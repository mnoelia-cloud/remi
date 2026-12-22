// Cámara y archivos, detrás de interfaces para poder probar sin hardware.
// Los valores por omisión son los reales (mobile_scanner y file_picker).
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../sync/backup.dart' show kMaxBackupFileBytes;
import '../../theme/tokens.dart';
import '../art/glyphs.dart';
import '../remi_controller.dart';
import 'sync_controller.dart' show BackupUiException;

enum QrScanStatus { scanned, permissionDenied, cancelled, unavailable }

class QrScanResult {
  const QrScanResult(this.status, [this.value]);
  const QrScanResult.scanned(String this.value) : status = QrScanStatus.scanned;

  final QrScanStatus status;

  /// El texto del QR (solo con [QrScanStatus.scanned]).
  final String? value;
}

/// Abre el escáner y devuelve lo leído. Las pruebas pasan uno falso.
typedef QrScanner = Future<QrScanResult> Function(BuildContext context);

/// Un archivo de respaldo elegido.
class PickedBackup {
  const PickedBackup(this.name, this.bytes);
  final String name;
  final List<int> bytes;
}

/// Guardar y abrir el archivo `.remibak`.
abstract interface class BackupFiles {
  /// Pide dónde guardar. false = la persona canceló.
  Future<bool> save(String fileName, List<int> bytes);

  /// Pide elegir un archivo. Null = canceló.
  Future<PickedBackup?> pick();
}

/// Con `file_picker`.
class FilePickerBackupFiles implements BackupFiles {
  const FilePickerBackupFiles();

  @override
  Future<bool> save(String fileName, List<int> bytes) async {
    // Android exige los bytes; en la PC también se aceptan.
    final out = await FilePicker.saveFile(
      fileName: fileName,
      bytes: Uint8List.fromList(bytes),
      dialogTitle: 'Guardar respaldo de Remi',
    );
    return out != null;
  }

  @override
  Future<PickedBackup?> pick() async {
    final f = await FilePicker.pickFile(dialogTitle: 'Elegir un respaldo de Remi');
    if (f == null) return null;
    final size = await f.length();
    if (size == null || size > kMaxBackupFileBytes) {
      throw const BackupUiException('Ese archivo es demasiado grande para ser un respaldo de Remi.');
    }
    return PickedBackup(f.name, await f.readAsBytes());
  }
}

/// Escáner real: página completa con la cámara. Permiso denegado → vuelve con
/// [QrScanStatus.permissionDenied].
Future<QrScanResult> scanQrWithCamera(BuildContext context) async {
  final c = RemiScope.maybeOf(context);
  final r = await Navigator.of(context).push<QrScanResult>(
    MaterialPageRoute<QrScanResult>(
      fullscreenDialog: true,
      builder: (_) => _CameraScanPage(isGone: () => c?.isDisposed ?? false),
    ),
  );
  return r ?? const QrScanResult(QrScanStatus.cancelled);
}

class _CameraScanPage extends StatefulWidget {
  const _CameraScanPage({required this.isGone});

  final bool Function() isGone;

  @override
  State<_CameraScanPage> createState() => _CameraScanPageState();
}

class _CameraScanPageState extends State<_CameraScanPage> {
  final _controller = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;

  void _finish(QrScanResult r) {
    // La cámara puede entregar el código con Remi ya bloqueado y esta ruta
    // quitada: un `pop` cerraría la pantalla de bloqueo.
    if (_done || !mounted || widget.isGone() || ModalRoute.of(context)?.isCurrent == false) return;
    _done = true;
    Navigator.of(context).pop(r);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: RemiColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: _controller,
              onDetect: (capture) {
                for (final b in capture.barcodes) {
                  final v = b.rawValue;
                  if (v != null && v.isNotEmpty) {
                    _finish(QrScanResult.scanned(v));
                    return;
                  }
                }
              },
              errorBuilder: (context, error) {
                final denied = error.errorCode == MobileScannerErrorCode.permissionDenied;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  _finish(QrScanResult(denied ? QrScanStatus.permissionDenied : QrScanStatus.unavailable));
                });
                return const SizedBox.shrink();
              },
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Align(
                alignment: Alignment.topLeft,
                child: IconButton(
                  tooltip: 'Cancelar',
                  onPressed: () => _finish(const QrScanResult(QrScanStatus.cancelled)),
                  icon: const RemiIcon(RemiGlyph.close),
                  style: IconButton.styleFrom(
                    backgroundColor: RemiColors.bg.withValues(alpha: 0.72),
                    foregroundColor: RemiColors.bone,
                    minimumSize: const Size(48, 48),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 32,
            child: SafeArea(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: RemiColors.bg.withValues(alpha: 0.8),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Apunta la cámara al código QR que se ve en Remi, en la PC.',
                  textAlign: TextAlign.center,
                  style: t.bodyLarge,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
