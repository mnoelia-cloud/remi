// Iconos de trazo de la maqueta (objeto `P` de docs/plan-remi.html), dibujados
// con código: cuadrícula de 24, trazo de 2, puntas redondeadas.
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import 'svg_path.dart';

enum RemiGlyph {
  today('M4 6h16v14H4zM4 10h16M8 3v4M16 3v4M11 14h2v2h-2z'),
  calendar('M4 6h16v14H4zM4 10h16M8 3v4M16 3v4'),
  inbox('M12 3v10M8 9l4 4 4-4M4 17h16v4H4z'),
  outbox('M12 13V3M8 7l4-4 4 4M4 17h16v4H4z'),
  bill('M6 3h12v18l-3-2-3 2-3-2-3 2zM9 8h6M9 12h6'),
  task('M4 4h16v16H4zM8 12l3 3 5-6'),
  med('M10 6h4a6 6 0 0 1 0 12h-4a6 6 0 0 1 0-12zM12 6v12'),
  doc('M3 6h18v12H3zM7 10h4M7 14h6M15 10h3v4h-3z'),
  lent('M4 12a8 8 0 0 1 14-5.3L20 9M20 4v5h-5M20 12a8 8 0 0 1-14 5.3L4 15M4 20v-5h5'),
  gift('M3 9h18v4H3zM5 13h14v8H5zM12 9v12M12 9C10 5 6 5 6 7.5S10 9 12 9zM12 9c2-4 6-4 6-1.5S14 9 12 9z'),
  urgent('M12 3 2 20h20zM12 10v4M12 17v.5'),
  done('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM8 12l3 3 5-6'),
  lock('M6 11h12v9H6zM8 11V8a4 4 0 0 1 8 0v3'),
  wifi('M2 9a15 15 0 0 1 20 0M5 12.5a10 10 0 0 1 14 0M8.5 16a5 5 0 0 1 7 0M12 19.5v.5'),
  search('M10 4a6 6 0 1 0 0 12 6 6 0 0 0 0-12zM20 20l-5.5-5.5'),
  plus('M12 5v14M5 12h14'),
  check('M5 12l5 5 9-10'),
  close('M6 6l12 12M18 6 6 18'),
  back('M15 5l-7 7 7 7'),
  gear('M12 8.5a3.5 3.5 0 1 0 0 7 3.5 3.5 0 0 0 0-7zM12 2v3M12 19v3M2 12h3M19 12h3M4.9 4.9 7 7M17 17l2.1 2.1M4.9 19.1 7 17M17 7l2.1-2.1'),
  money('M3 6h18v12H3zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM6 9v.5M18 14.5v.5'),
  // Propios de la app (mismo estilo):
  clock('M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18zM12 7v5l3 3'),
  edit('M4 20h4L19 9l-4-4L4 16zM13.5 6.5l4 4'),
  trash('M4 7h16M9 7V4h6v3M6 7l1 13h10l1-13M10 11v6M14 11v6'),
  repeat('M4 11V9a3 3 0 0 1 3-3h12M16 3l3 3-3 3M20 13v2a3 3 0 0 1-3 3H5M8 21l-3-3 3-3'),
  bell('M6 16V11a6 6 0 0 1 12 0v5l2 2H4zM10 21h4'),
  list('M9 6h11M9 12h11M9 18h11M4 6h.5M4 12h.5M4 18h.5'),
  note('M5 3h10l4 4v14H5zM14 3v5h5M8 12h8M8 16h6'),
  eye('M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6z'),
  eyeOff('M2 12s3.5-7 10-7 10 7 10 7-3.5 7-10 7S2 12 2 12zM12 9a3 3 0 1 0 0 6 3 3 0 0 0 0-6zM3 3l18 18'),
  person('M12 4a4 4 0 1 0 0 8 4 4 0 0 0 0-8zM4 21a8 8 0 0 1 16 0'),
  chat('M4 5h16v11H9l-5 4z'),
  copy('M8 8h12v12H8zM4 16V4h12');

  const RemiGlyph(this.d);

  /// Atributo `d` en una cuadrícula de 24 × 24.
  final String d;

  static final Map<RemiGlyph, Path> _cache = {};

  Path get path => _cache.putIfAbsent(this, () => parseSvgPath(d));
}

/// Icono de trazo. Decorativo salvo que se le dé [semanticLabel].
class RemiIcon extends StatelessWidget {
  const RemiIcon(this.glyph, {super.key, this.size = 20, this.color, this.semanticLabel});

  final RemiGlyph glyph;
  final double size;
  final Color? color;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final c = color ?? IconTheme.of(context).color ?? RemiColors.bone;
    final icon = SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _GlyphPainter(glyph, c)),
    );
    if (semanticLabel == null) return ExcludeSemantics(child: icon);
    return Semantics(label: semanticLabel, image: true, excludeSemantics: true, child: icon);
  }
}

class _GlyphPainter extends CustomPainter {
  _GlyphPainter(this.glyph, this.color);

  final RemiGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 24;
    canvas.save();
    canvas.translate((size.width - 24 * s) / 2, (size.height - 24 * s) / 2);
    canvas.scale(s);
    canvas.drawPath(
      glyph.path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color
        ..isAntiAlias = true,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlyphPainter old) => old.glyph != glyph || old.color != color;
}
