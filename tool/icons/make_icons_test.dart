// Genera los iconos de la app con la calavera propia de Remi (el dibujo
// `#skull` del plan, SkullPainter.skullPath) y reemplaza el logo de Flutter:
//   - Android: android/app/src/main/res/mipmap-*/ic_launcher.png
//   - Windows: windows/runner/resources/app_icon.ico (entradas PNG)
//
// Dueño: líder. No corre con `flutter test` normal (está fuera de test/).
// Uso:
//   & .\tool\flutter.ps1 test tool/icons/make_icons_test.dart
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/ui/skull.dart';
import 'package:remi/theme/tokens.dart';

/// Fondo negro mate y calavera roja centrada (sin texto, sin logos ajenos).
Future<Uint8List> renderIcon(int size) async {
  final s = size.toDouble();
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  canvas.drawRect(ui.Rect.fromLTWH(0, 0, s, s), ui.Paint()..color = RemiColors.bg);

  // El trazado mide 100 × 120; ocupa el 74 % del alto.
  final scale = s * 0.74 / 120;
  canvas
    ..translate((s - 100 * scale) / 2, (s - 120 * scale) / 2)
    ..scale(scale)
    ..drawPath(
      SkullPainter.skullPath(),
      ui.Paint()
        ..color = RemiColors.red
        ..isAntiAlias = true,
    );

  final image = await recorder.endRecording().toImage(size, size);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  return bytes!.buffer.asUint8List();
}

/// ICO con imágenes PNG (Windows Vista en adelante).
Uint8List buildIco(List<(int, Uint8List)> images) {
  final out = BytesBuilder();
  void u16(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF]);
  void u32(int v) => out.add([v & 0xFF, (v >> 8) & 0xFF, (v >> 16) & 0xFF, (v >> 24) & 0xFF]);

  u16(0); // reservado
  u16(1); // tipo: icono
  u16(images.length);
  var offset = 6 + 16 * images.length;
  for (final (size, png) in images) {
    out
      ..addByte(size >= 256 ? 0 : size) // ancho (0 = 256)
      ..addByte(size >= 256 ? 0 : size) // alto
      ..addByte(0) // sin paleta
      ..addByte(0); // reservado
    u16(1); // planos
    u16(32); // bits por píxel
    u32(png.length);
    u32(offset);
    offset += png.length;
  }
  for (final (_, png) in images) {
    out.add(png);
  }
  return out.toBytes();
}

void main() {
  testWidgets('genera los iconos de Android y Windows', (tester) async {
    await tester.runAsync(() async {
      const android = {
        'mdpi': 48,
        'hdpi': 72,
        'xhdpi': 96,
        'xxhdpi': 144,
        'xxxhdpi': 192,
      };
      for (final MapEntry(key: density, value: size) in android.entries) {
        final file = File('android/app/src/main/res/mipmap-$density/ic_launcher.png');
        expect(file.parent.existsSync(), isTrue, reason: file.parent.path);
        file.writeAsBytesSync(await renderIcon(size));
      }

      const windowsSizes = [16, 24, 32, 48, 64, 256];
      final images = <(int, Uint8List)>[
        for (final size in windowsSizes) (size, await renderIcon(size)),
      ];
      final ico = File('windows/runner/resources/app_icon.ico');
      expect(ico.parent.existsSync(), isTrue, reason: ico.parent.path);
      ico.writeAsBytesSync(buildIco(images));
    });
  });
}
