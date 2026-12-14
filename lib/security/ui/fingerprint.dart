// Huella dibujada con código, en el mismo estilo que los iconos de la app
// (cuadrícula de 24, trazo de 2, puntas redondeadas). Sin iconos de terceros.
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

/// Icono de huella (decorativo: el botón que lo lleva pone la etiqueta).
class FingerprintGlyph extends StatelessWidget {
  const FingerprintGlyph({super.key, this.size = 30, this.color = RemiColors.bone});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: FingerprintPainter(color)),
      ),
    );
  }
}

class FingerprintPainter extends CustomPainter {
  const FingerprintPainter(this.color);

  final Color color;

  /// Las crestas en una cuadrícula de 24 × 24.
  static Path ridges() {
    const c = Offset(12, 13);
    return Path()
      // Cresta exterior: solo el arco de arriba.
      ..addArc(Rect.fromCircle(center: c, radius: 9), -math.pi * 0.9,
          math.pi * 0.8)
      // Segunda cresta: baja por la izquierda, más corta a la derecha.
      ..moveTo(6, 19)
      ..lineTo(6, 13)
      ..arcToPoint(const Offset(18, 13), radius: const Radius.circular(6))
      ..lineTo(18, 15.5)
      // Tercera cresta.
      ..moveTo(9, 20.5)
      ..lineTo(9, 13)
      ..arcToPoint(const Offset(15, 13), radius: const Radius.circular(3))
      ..lineTo(15, 18)
      // Centro.
      ..moveTo(12, 13)
      ..lineTo(12, 21.5);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final scale = math.min(size.width, size.height) / 24;
    canvas
      ..save()
      ..translate((size.width - 24 * scale) / 2, (size.height - 24 * scale) / 2)
      ..scale(scale);
    canvas.drawPath(
      ridges(),
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(FingerprintPainter old) => old.color != color;
}
