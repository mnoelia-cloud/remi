// El "tono" de la PC, como en el plan: degradados verticales suaves en los
// paneles y un grano fino encima de todo (`body::after` con `--grain`).
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// Fondo de la barra lateral y del detalle (gris un poco más claro arriba).
const kPanelGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [RemiColors.panelTop, RemiColors.panelBottom],
);

/// Fondo de la lista, el panel del medio.
const kListGradient = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [RemiColors.listTop, RemiColors.listBottom],
);

/// Lado de la baldosa del grano, en píxeles (como en el plan).
const int kGrainTileSize = 140;

ui.Image? _grainTile;

/// Baldosa del grano: se dibuja una sola vez y queda guardada.
///
/// Es la misma del plan: `rng(99)` y, por cada píxel, blanco o negro al azar
/// con alfa al azar de 0 a 20 (sobre 255). Siempre sale igual.
ui.Image grainTile() => _grainTile ??= _makeGrainTile();

ui.Image _makeGrainTile() {
  var seed = 99;
  double next() {
    seed = seed * 16807 % 2147483647;
    return seed / 2147483647;
  }

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final paint = Paint()..isAntiAlias = false;
  for (var y = 0; y < kGrainTileSize; y++) {
    for (var x = 0; x < kGrainTileSize; x++) {
      final base = next() < 0.5 ? RemiColors.grainDark : RemiColors.grainLight;
      final alpha = (next() * 20).round();
      if (alpha == 0) continue;
      paint.color = base.withAlpha(alpha);
      canvas.drawRect(Rect.fromLTWH(x.toDouble(), y.toDouble(), 1, 1), paint);
    }
  }
  final picture = recorder.endRecording();
  final image = picture.toImageSync(kGrainTileSize, kGrainTileSize);
  picture.dispose();
  return image;
}

/// Grano encima de todo: no recibe toques ni se lee en voz alta, y se pinta
/// con un solo rectángulo repetido (queda en su propia capa).
class GrainOverlay extends StatelessWidget {
  const GrainOverlay({super.key});

  @override
  Widget build(BuildContext context) {
    // Un punto del grano = un píxel real de la pantalla, con cualquier escala
    // de Windows.
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return IgnorePointer(
      child: ExcludeSemantics(
        child: RepaintBoundary(
          child: CustomPaint(
            isComplex: true,
            size: Size.infinite,
            painter: _GrainPainter(grainTile(), 1 / dpr),
          ),
        ),
      ),
    );
  }
}

class _GrainPainter extends CustomPainter {
  _GrainPainter(this.tile, this.scale);

  final ui.Image tile;
  final double scale;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = Float64List.fromList([scale, 0, 0, 0, 0, scale, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]);
    final paint = Paint()
      ..shader = ImageShader(tile, TileMode.repeated, TileMode.repeated, matrix, filterQuality: FilterQuality.none);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(_GrainPainter old) => old.tile != tile || old.scale != scale;
}
