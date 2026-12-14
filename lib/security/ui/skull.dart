// Calavera propia de Remi, dibujada por código a partir del símbolo `#skull`
// de docs/plan-remi.html (dibujo original del plan, no el logo de Marvel).
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

class Skull extends StatelessWidget {
  const Skull({super.key, this.width = 62, this.color = RemiColors.red});

  final double width;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: CustomPaint(
        size: Size(width, width * 1.2),
        painter: SkullPainter(color),
      ),
    );
  }
}

class SkullPainter extends CustomPainter {
  const SkullPainter(this.color);

  final Color color;

  /// El mismo trazado que el SVG del plan (viewBox 0 0 100 120, evenodd).
  static Path skullPath() {
    final path = Path()..fillType = PathFillType.evenOdd;
    // Cráneo y mandíbula.
    path
      ..moveTo(50, 4)
      ..cubicTo(23, 4, 8, 23, 8, 48)
      ..relativeCubicTo(0, 15, 6, 26, 15, 32)
      ..relativeLineTo(0, 14)
      ..relativeCubicTo(0, 5, 4, 9, 9, 9)
      ..relativeLineTo(36, 0)
      ..relativeCubicTo(5, 0, 9, -4, 9, -9)
      ..lineTo(77, 80)
      ..relativeCubicTo(9, -6, 15, -17, 15, -32)
      ..cubicTo(92, 23, 77, 4, 50, 4)
      ..close();
    // Ojo izquierdo.
    path
      ..moveTo(20, 49)
      ..relativeLineTo(24, 6)
      ..relativeLineTo(-2, 13)
      ..relativeCubicTo(-6, 5, -17, 3, -22, -4)
      ..close();
    // Ojo derecho.
    path
      ..moveTo(80, 49)
      ..relativeLineTo(-24, 6)
      ..relativeLineTo(2, 13)
      ..relativeCubicTo(6, 5, 17, 3, 22, -4)
      ..close();
    // Nariz.
    path
      ..moveTo(50, 72)
      ..relativeLineTo(-7, 13)
      ..relativeLineTo(14, 0)
      ..close();
    // Boca y dientes.
    path.addRect(const Rect.fromLTWH(28, 90, 44, 3));
    for (final x in const [34.0, 43.0, 53.0, 62.0]) {
      path.addRect(Rect.fromLTWH(x, 93, 4, 12));
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 120);
    canvas.drawPath(skullPath(), Paint()..color = color);
    canvas.restore();
  }

  @override
  bool shouldRepaint(SkullPainter old) => old.color != color;
}
