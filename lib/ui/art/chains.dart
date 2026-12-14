// Separadores de cadenas (la variable `--chain` de docs/plan-remi.html):
// eslabón de 24 × 10 que se repite a lo ancho.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'skull.dart';

/// Una fila de eslabones que ocupa todo el ancho disponible.
class ChainLine extends StatelessWidget {
  const ChainLine({super.key, this.height = 10, this.opacity = 1});

  final double height;
  final double opacity;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: CustomPaint(painter: ChainPainter(opacity: opacity)),
      ),
    );
  }
}

/// Pinta eslabones repetidos; la altura del lienzo fija su escala (10 = tamaño de la maqueta).
class ChainPainter extends CustomPainter {
  const ChainPainter({this.opacity = 1});

  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final s = size.height / 10;
    final tile = 24 * s;
    final link = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2 * s
      ..color = RemiColors.chain.withValues(alpha: opacity);
    final bar = Paint()..color = RemiColors.chainBar.withValues(alpha: opacity);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    for (var x = 0.0; x < size.width; x += tile) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x + 1 * s, 1.5 * s, 15 * s, 7 * s), Radius.circular(3.5 * s)),
        link,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x + 13 * s, 4 * s, 12 * s, 2 * s), Radius.circular(s)),
        bar,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(x - 3 * s, 4 * s, 5 * s, 2 * s), Radius.circular(s)),
        bar,
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(ChainPainter old) => old.opacity != opacity;
}

/// Adorno de cierre: cadena, calavera, cadena (`.orn` en la maqueta).
class ChainOrnament extends StatelessWidget {
  const ChainOrnament({super.key});

  @override
  Widget build(BuildContext context) {
    return const ExcludeSemantics(
      child: Row(
        children: [
          Expanded(child: ChainLine(opacity: 0.55)),
          SizedBox(width: 12),
          SkullMark(width: 22, color: RemiColors.ornament),
          SizedBox(width: 12),
          Expanded(child: ChainLine(opacity: 0.55)),
        ],
      ),
    );
  }
}
