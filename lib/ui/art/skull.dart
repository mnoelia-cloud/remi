// Calavera original de Remi: el símbolo `#skull` de docs/plan-remi.html.
// Es un dibujo propio, no el logo de Marvel.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'svg_path.dart';

/// Ruta de la calavera en su cuadro de 100 × 120.
const String skullPathData =
    'M50 4C23 4 8 23 8 48c0 15 6 26 15 32v14c0 5 4 9 9 9h36c5 0 9-4 9-9V80c9-6 15-17 15-32'
    'C92 23 77 4 50 4zM20 49l24 6-2 13c-6 5-17 3-22-4zM80 49l-24 6 2 13c6 5 17 3 22-4z'
    'M50 72l-7 13h14zM28 90h44v3H28zM34 93h4v12h-4zM43 93h4v12h-4zM53 93h4v12h-4zM62 93h4v12h-4z';

const Size skullViewBox = Size(100, 120);

Path? _skull;

/// Ruta de la calavera (regla par-impar: ojos, nariz y boca quedan huecos).
Path get skullPath => _skull ??= parseSvgPath(skullPathData)..fillType = PathFillType.evenOdd;

/// Dibuja la calavera llenando [rect] (conserva la proporción 100 × 120).
void paintSkull(Canvas canvas, Rect rect, Paint paint) {
  final s = (rect.width / skullViewBox.width) < (rect.height / skullViewBox.height)
      ? rect.width / skullViewBox.width
      : rect.height / skullViewBox.height;
  canvas.save();
  canvas.translate(
    rect.left + (rect.width - skullViewBox.width * s) / 2,
    rect.top + (rect.height - skullViewBox.height * s) / 2,
  );
  canvas.scale(s);
  canvas.drawPath(skullPath, paint);
  canvas.restore();
}

/// La calavera sola, por ejemplo junto a la marca o entre cadenas.
class SkullMark extends StatelessWidget {
  const SkullMark({super.key, this.width = 24, this.color = RemiColors.red});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        width: width,
        height: width * skullViewBox.height / skullViewBox.width,
        child: CustomPaint(painter: _SkullPainter(color)),
      ),
    );
  }
}

class _SkullPainter extends CustomPainter {
  _SkullPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    paintSkull(canvas, Offset.zero & size, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_SkullPainter old) => old.color != color;
}

/// Icono cuadrado de portada: la calavera negra sobre blanco hueso, con marco
/// y sombra, como el icono de una página de Notion (`.pi` en la maqueta).
class SkullBadge extends StatelessWidget {
  const SkullBadge({super.key, this.size = 60});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        padding: EdgeInsets.symmetric(vertical: size * 0.11, horizontal: size * 0.16),
        decoration: BoxDecoration(
          color: RemiColors.bone,
          borderRadius: BorderRadius.circular(size * 0.13),
          border: Border.all(color: RemiColors.panelLow, width: 3),
          boxShadow: [
            BoxShadow(
              color: RemiColors.shadow.withValues(alpha: 0.55),
              blurRadius: 18,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: CustomPaint(painter: _SkullPainter(RemiColors.ink)),
      ),
    );
  }
}
