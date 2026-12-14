// Escenas nocturnas de las portadas, dibujadas con código y con semilla fija
// (port del objeto `SC` de docs/plan-remi.html). No se descarga ninguna imagen.
//
// Nota: los colores de este archivo son "píxeles" de las ilustraciones, no
// colores de interfaz; por eso viven aquí y no en tokens.dart.
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';

import 'skull.dart';

/// Las siete escenas de la maqueta, con su tamaño de diseño.
enum RemiScene {
  city(Size(1400, 520)),
  roof(Size(1000, 500)),
  chains(Size(900, 600)),
  blinds(Size(900, 600)),
  wall(Size(800, 800)),
  lamp(Size(700, 900)),
  alley(Size(700, 900));

  const RemiScene(this.size);

  final Size size;
}

/// Portada decorativa que cubre todo su espacio (como `background-size: cover`).
class SceneArt extends StatelessWidget {
  const SceneArt(this.scene, {super.key, this.alignment = Alignment.center});

  final RemiScene scene;
  final Alignment alignment;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _ScenePainter(scene, alignment),
          child: const SizedBox.expand(),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.scene, this.alignment);

  final RemiScene scene;
  final Alignment alignment;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final src = scene.size;
    final s = math.max(size.width / src.width, size.height / src.height);
    final dw = src.width * s;
    final dh = src.height * s;
    final dx = (size.width - dw) * (alignment.x + 1) / 2;
    final dy = (size.height - dh) * (alignment.y + 1) / 2;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final image = SceneCache.image(scene);
    if (image != null) {
      canvas.drawImageRect(
        image,
        Offset.zero & src,
        Rect.fromLTWH(dx, dy, dw, dh),
        Paint()..filterQuality = FilterQuality.medium,
      );
    } else {
      canvas.translate(dx, dy);
      canvas.scale(s);
      canvas.drawPicture(SceneCache.picture(scene));
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.scene != scene || old.alignment != alignment;
}

/// Cada escena se dibuja una sola vez y se guarda (como imagen si se puede).
abstract final class SceneCache {
  static final Map<RemiScene, ui.Picture> _pictures = {};
  static final Map<RemiScene, ui.Image> _images = {};
  static bool _imagesFailed = false;

  static ui.Picture picture(RemiScene scene) => _pictures.putIfAbsent(scene, () {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder, Offset.zero & scene.size);
    paintScene(canvas, scene);
    return recorder.endRecording();
  });

  static ui.Image? image(RemiScene scene) {
    final cached = _images[scene];
    if (cached != null || _imagesFailed) return cached;
    try {
      final img = picture(scene).toImageSync(scene.size.width.round(), scene.size.height.round());
      _images[scene] = img;
      return img;
    } catch (_) {
      _imagesFailed = true; // se usa la imagen vectorial
      return null;
    }
  }
}

/// Dibuja [scene] en su tamaño de diseño ([RemiScene.size]).
void paintScene(Canvas canvas, RemiScene scene) {
  switch (scene) {
    case RemiScene.city:
      _city(canvas);
    case RemiScene.roof:
      _roof(canvas);
    case RemiScene.chains:
      _chains(canvas);
    case RemiScene.blinds:
      _blinds(canvas);
    case RemiScene.wall:
      _wall(canvas);
    case RemiScene.lamp:
      _lamp(canvas);
    case RemiScene.alley:
      _alley(canvas);
  }
}

// ---------------------------------------------------------------------------
// Ayudas

/// Generador de Park–Miller, el mismo de la maqueta (`rng`).
class _Rng {
  _Rng(this._s);

  int _s;

  double call() {
    _s = _s * 16807 % 2147483647;
    return _s / 2147483647;
  }
}

Color _hex(int rgb) => Color(0xFF000000 | rgb);

Color _rgba(int r, int g, int b, double a) => Color.fromRGBO(r, g, b, a);

Paint _fill(Color c) => Paint()..color = c;

Paint _stroke(Color c, double width) => Paint()
  ..style = PaintingStyle.stroke
  ..strokeWidth = width
  ..color = c;

void _fillAll(Canvas x, double w, double h, Paint p) => x.drawRect(Rect.fromLTWH(0, 0, w, h), p);

/// Como `createRadialGradient(x0, y0, r0, x1, y1, r1)` del lienzo HTML.
Shader _radial(Offset c0, double r0, Offset c1, double r1, List<Color> colors, [List<double>? stops]) {
  final st = stops ?? [for (var i = 0; i < colors.length; i++) i / (colors.length - 1)];
  if (c0 == c1) {
    final k = r0 / r1;
    return ui.Gradient.radial(c1, r1, colors, [for (final s in st) k + s * (1 - k)]);
  }
  return ui.Gradient.radial(c1, r1, colors, st, TileMode.clamp, null, c0, r0);
}

Shader _linear(Offset a, Offset b, List<Color> colors, [List<double>? stops]) =>
    ui.Gradient.linear(a, b, colors, stops);

void _rain(Canvas x, double w, double h, _Rng r, int n, double a, [double lw = 1]) {
  final p = Path();
  for (var i = 0; i < n; i++) {
    final px = r() * w * 1.1;
    final py = r() * h;
    final len = 10 + r() * 22;
    p.moveTo(px, py);
    p.lineTo(px - len * .22, py + len);
  }
  x.drawPath(p, _stroke(_rgba(225, 225, 235, a), lw));
}

/// Siluetas de edificios con ventanas encendidas (alguna roja) y tanques de agua.
void _sky(
  Canvas x,
  double w,
  double h,
  _Rng r,
  double base,
  double lo,
  double hi,
  Color col,
  double win,
  bool tower,
) {
  final paint = _fill(col);
  var bx = -20.0;
  while (bx < w) {
    final bw = 40 + r() * 90;
    final top = base - (lo + r() * (hi - lo));
    x.drawRect(Rect.fromLTWH(bx, top, bw, h - top), paint);
    if (r() < .3) x.drawRect(Rect.fromLTWH(bx + bw * .3, top - 12 - r() * 20, 4, 32), paint);
    if (tower && r() < .3) {
      final tx = bx + bw * .25;
      final tw = 24 + r() * 10;
      final ty = top - 44;
      x.drawRect(Rect.fromLTWH(tx + 3, ty + 26, 3, 20), paint);
      x.drawRect(Rect.fromLTWH(tx + tw - 6, ty + 26, 3, 20), paint);
      x.drawPath(
        Path()
          ..moveTo(tx - 3, ty + 8)
          ..lineTo(tx + tw / 2, ty - 4)
          ..lineTo(tx + tw + 3, ty + 8)
          ..close(),
        paint,
      );
      x.drawRect(Rect.fromLTWH(tx, ty + 8, tw, 20), paint);
    }
    if (win > 0) {
      for (var wy = top + 10; wy < h - 6; wy += 14) {
        for (var wx = bx + 6; wx < bx + bw - 8; wx += 11) {
          if (r() < win) {
            final c = r() < .12 ? _rgba(230, 40, 50, .8) : _rgba(240, 225, 200, .2 + r() * .5);
            x.drawRect(Rect.fromLTWH(wx, wy, 5, 7), _fill(c));
          }
        }
      }
    }
    bx += bw + 2 + r() * 6;
  }
}

/// Viñeta y grano de película (`finish` de la maqueta). El grano se aproxima con
/// puntos claros y oscuros repartidos al azar con la misma semilla.
void _finish(Canvas x, double w, double h, _Rng r, double amt, double vig) {
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        Offset(w / 2, h * .45),
        math.min(w, h) * .22,
        Offset(w / 2, h / 2),
        math.sqrt(w * w + h * h) * .6,
        [_rgba(0, 0, 0, 0), _rgba(0, 0, 0, vig)],
      ),
  );
  final n = (w * h / 110).round();
  final light = Float32List(n * 2);
  final dark = Float32List(n * 2);
  for (var i = 0; i < n; i++) {
    light[2 * i] = r() * w;
    light[2 * i + 1] = r() * h;
    dark[2 * i] = r() * w;
    dark[2 * i + 1] = r() * h;
  }
  final a = amt / 255 * .55;
  x.drawRawPoints(ui.PointMode.points, light, _fill(_rgba(255, 255, 255, a))..strokeWidth = 1.5);
  x.drawRawPoints(ui.PointMode.points, dark, _fill(_rgba(0, 0, 0, a * 1.3))..strokeWidth = 1.5);
}

// ---------------------------------------------------------------------------
// Escenas

/// Ciudad bajo la lluvia con resplandor rojo.
void _city(Canvas x) {
  const w = 1400.0, h = 520.0;
  final r = _Rng(7);
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _linear(
        Offset.zero,
        const Offset(0, h),
        [_hex(0x060607), _hex(0x1b0a0c), _hex(0x4a0d12), _hex(0x120607)],
        [0, .55, .82, 1],
      ),
  );
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(w * .62, h * .8),
        10,
        const Offset(w * .62, h * .8),
        w * .5,
        [_rgba(220, 30, 40, .45), _rgba(220, 30, 40, 0)],
      ),
  );
  _sky(x, w, h, r, h * .8, 60, 210, _hex(0x2b2325), 0, false);
  x.drawRect(const Rect.fromLTWH(0, h * .5, w, h * .5), _fill(_rgba(120, 20, 28, .2)));
  _sky(x, w, h, r, h * .88, 80, 290, _hex(0x151213), .18, true);
  _sky(x, w, h, r, h * 1.02, 60, 200, _hex(0x070607), .1, true);
  _rain(x, w, h, r, 900, .15);
  _rain(x, w, h, r, 140, .3, 1.4);
  _finish(x, w, h, r, 38, .75);
}

/// Azotea con tanque de agua, luna y pájaros.
void _roof(Canvas x) {
  const w = 1000.0, h = 500.0;
  final r = _Rng(11);
  _fillAll(x, w, h, Paint()..shader = _linear(Offset.zero, const Offset(0, h), [_hex(0x0b0b0d), _hex(0x2b2a2c)]));
  const mx = w * .72, my = h * .3;
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(mx, my),
        20,
        const Offset(mx, my),
        280,
        [_rgba(236, 232, 223, .35), _rgba(236, 232, 223, 0)],
      ),
  );
  x.drawCircle(const Offset(mx, my), 54, _fill(_hex(0xe9e4d8)));
  final crater = _fill(_rgba(0, 0, 0, .16));
  for (var i = 0; i < 7; i++) {
    final cx = mx - 22 + r() * 44;
    final cy = my - 22 + r() * 44;
    x.drawCircle(Offset(cx, cy), 4 + r() * 9, crater);
  }
  for (var i = 0; i < 9; i++) {
    final c = _rgba(10, 10, 12, .25 + r() * .35);
    final ex = r() * w;
    final ey = h * .12 + r() * h * .35;
    final rx = 120 + r() * 220;
    final ry = 9 + r() * 16;
    x.drawOval(Rect.fromCenter(center: Offset(ex, ey), width: rx * 2, height: ry * 2), _fill(c));
  }
  _sky(x, w, h, r, h * .88, 40, 170, _hex(0x1d1c1e), .05, false);
  final black = _fill(_hex(0x050505));
  x.drawRect(const Rect.fromLTWH(0, h * .84, w, h * .16), black);
  const cx = w * .16, top = h * .24, cw = 150.0, ch = 120.0, fl = h * .84;
  x.drawPath(
    Path()
      ..moveTo(cx - 8, top + 28)
      ..lineTo(cx + cw / 2, top - 6)
      ..lineTo(cx + cw + 8, top + 28)
      ..close(),
    black,
  );
  x.drawRect(const Rect.fromLTWH(cx, top + 26, cw, ch), black);
  final legs = Path();
  for (final (a, b) in const [(10.0, -12.0), (cw * .35, -3.0), (cw * .65, 3.0), (cw - 10, 12.0)]) {
    legs.moveTo(cx + a, top + 26 + ch);
    legs.lineTo(cx + a + b, fl);
  }
  x.drawPath(legs, _stroke(_hex(0x050505), 7));
  x.drawPath(
    Path()
      ..moveTo(cx + 8, top + ch + 40)
      ..lineTo(cx + cw - 8, fl - 6)
      ..moveTo(cx + cw - 8, top + ch + 40)
      ..lineTo(cx + 8, fl - 6),
    _stroke(_hex(0x050505), 3),
  );
  final shine = _fill(_rgba(236, 232, 223, .13));
  x.drawRect(const Rect.fromLTWH(cx + cw - 10, top + 26, 10, ch), shine);
  x.drawRect(const Rect.fromLTWH(cx - 4, top + 44, cw + 8, 4), shine);
  x.drawRect(const Rect.fromLTWH(cx - 4, top + 104, cw + 8, 4), shine);
  x.drawRect(const Rect.fromLTWH(w * .56, h * .7, 60, h * .3), black);
  x.drawRect(const Rect.fromLTWH(w * .54, h * .68, 84, 14), black);
  final bird = _stroke(_hex(0x080808), 3);
  for (var i = 0; i < 5; i++) {
    final bx = w * .42 + r() * w * .42;
    final by = h * .1 + r() * h * .25;
    final s = 8 + r() * 8;
    x.drawPath(
      Path()
        ..moveTo(bx - s, by - s * .3)
        ..quadraticBezierTo(bx - s * .4, by - s * .7, bx, by)
        ..quadraticBezierTo(bx + s * .4, by - s * .7, bx + s, by - s * .3),
      bird,
    );
  }
  _finish(x, w, h, r, 40, .7);
}

/// Cadenas gruesas en diagonal con luz roja.
void _chains(Canvas x) {
  const w = 900.0, h = 600.0;
  final r = _Rng(5);
  _fillAll(x, w, h, Paint()..shader = _linear(Offset.zero, const Offset(w, h), [_hex(0x1c1c1e), _hex(0x060606)]));
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(w * .82, h * .15),
        10,
        const Offset(w * .82, h * .15),
        w * .6,
        [_rgba(208, 16, 30, .4), _rgba(208, 16, 30, 0)],
      ),
  );
  void link(double cx, double cy, double a, bool face, Color lit) {
    const l = 112.0;
    final t = face ? 60.0 : 22.0;
    final width = face ? 17.0 : 15.0;
    final shape = RRect.fromRectAndRadius(Rect.fromLTWH(-l / 2, -t / 2, l, t), Radius.circular(t / 2));
    // Sombra (desplazada hacia abajo en la pantalla, no en el eslabón).
    x.save();
    x.translate(cx, cy + 10);
    x.rotate(a);
    x.drawRRect(
      shape,
      _stroke(_rgba(0, 0, 0, .85), width)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9),
    );
    x.restore();
    x.save();
    x.translate(cx, cy);
    x.rotate(a);
    x.drawRRect(
      shape,
      _stroke(_hex(0), width)
        ..shader = _linear(Offset(0, -t / 2), Offset(0, t / 2), [lit, _hex(0x5d5c5a), _hex(0x161616)], [0, .45, 1]),
    );
    x.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(-l / 2 + 3, -t / 2 + 2, l - 6, t - 4),
        Radius.circular(math.max(2, t / 2 - 2)),
      ),
      _stroke(_rgba(255, 255, 255, .3), 3),
    );
    x.restore();
  }

  void run(double x0, double y0, double a, int n, Color lit) {
    for (var k = 0; k < n; k++) {
      link(x0 + k * 82 * math.cos(a), y0 + k * 82 * math.sin(a), a, k.isEven, lit);
    }
  }

  run(-70, h * .72, -.18, 13, _hex(0x9b9893));
  run(-60, 60, .42, 14, _hex(0xefece6));
  _finish(x, w, h, r, 44, .6);
}

/// Luz entre persianas, con un perchero y polvo en el aire.
void _blinds(Canvas x) {
  const w = 900.0, h = 600.0;
  final r = _Rng(3);
  final dark = _fill(_hex(0x0b0b0c));
  _fillAll(x, w, h, dark);
  x.save();
  x.translate(w * .22, -40);
  x.transform(Float64List.fromList(const [1, .32, 0, 0, -.3, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1]));
  final slat = Paint()
    ..shader = _linear(
      Offset.zero,
      const Offset(w * .75, 0),
      [_rgba(236, 220, 205, 0), _rgba(236, 215, 200, .5), _rgba(210, 40, 45, .2)],
      [0, .3, 1],
    );
  for (var i = 0; i < 12; i++) {
    x.drawRect(Rect.fromLTWH(0, 40 + i * 44.0, w * .75, 24), slat);
  }
  x.drawRect(const Rect.fromLTWH(w * .36, 0, 16, h + 80), dark);
  x.restore();
  final black = _fill(_hex(0x040404));
  x.drawRect(const Rect.fromLTWH(w * .13, h * .12, 10, h), black);
  x.drawRect(const Rect.fromLTWH(w * .13 - 40, h * .95, 90, 12), black);
  x.drawOval(Rect.fromCenter(center: const Offset(w * .13 + 5, h * .17), width: 92, height: 18), black);
  x.drawRRect(
    RRect.fromRectAndRadius(const Rect.fromLTWH(w * .13 - 24, h * .08, 58, 32), const Radius.circular(12)),
    black,
  );
  x.drawPath(
    Path()
      ..moveTo(w * .13 - 30, h * .24)
      ..lineTo(w * .13 + 40, h * .24)
      ..lineTo(w * .13 + 66, h * .8)
      ..lineTo(w * .13 - 56, h * .8)
      ..close(),
    black,
  );
  for (var i = 0; i < 500; i++) {
    final c = _rgba(255, 240, 225, r() * .35);
    final px = w * .3 + r() * w * .6;
    final py = r() * h;
    x.drawRect(Rect.fromLTWH(px, py, 1.5, 1.5), _fill(c));
  }
  _finish(x, w, h, r, 46, .7);
}

/// Pared de ladrillos con la calavera pintada en rojo, chorreando.
void _wall(Canvas x) {
  const w = 800.0, h = 800.0;
  final r = _Rng(13);
  _fillAll(x, w, h, _fill(_hex(0x121212)));
  var row = 0;
  for (var y = 0.0; y < h; y += 34, row++) {
    for (var bx = row.isOdd ? -40.0 : 0.0; bx < w; bx += 82) {
      final v = (34 + r() * 22).floor();
      x.drawRect(Rect.fromLTWH(bx + 2, y + 2, 78, 30), _fill(Color.fromRGBO(v, v - 3, v - 4, 1)));
    }
  }
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(w * .3, h * .1),
        50,
        const Offset(w * .3, h * .1),
        w,
        [_rgba(255, 240, 220, .16), _rgba(0, 0, 0, .55)],
      ),
  );
  x.save();
  x.translate(w / 2 - 190, h * .1);
  x.scale(3.8);
  final ghost = _fill(_rgba(200, 14, 28, .3));
  for (var i = 0; i < 5; i++) {
    x.save();
    x.translate((r() - .5) * 1.8, (r() - .5) * 1.8);
    x.drawPath(skullPath, ghost);
    x.restore();
  }
  x.drawPath(skullPath, _fill(_rgba(208, 16, 30, .86)));
  x.restore();
  final dripColor = _rgba(190, 14, 26, .82);
  for (var i = 0; i < 14; i++) {
    final dx = w / 2 - 140 + r() * 280;
    final dy = h * .52 + r() * h * .12;
    final len = 30 + r() * 150;
    final lw = 2 + r() * 4;
    x.drawLine(Offset(dx, dy), Offset(dx, dy + len), _stroke(dripColor, lw)..strokeCap = StrokeCap.round);
    x.drawCircle(Offset(dx, dy + len), lw * .9, _fill(dripColor));
  }
  for (var i = 0; i < 1600; i++) {
    final a = r() * 6.283;
    final d = 150 + r() * 140;
    final c = _rgba(208, 16, 30, r() * .25);
    x.drawRect(Rect.fromLTWH(w / 2 + math.cos(a) * d, h * .38 + math.sin(a) * d * 1.1, 1.5, 1.5), _fill(c));
  }
  _finish(x, w, h, r, 50, .7);
}

/// Farol bajo la lluvia y una figura con abrigo.
void _lamp(Canvas x) {
  const w = 700.0, h = 900.0;
  final r = _Rng(17);
  _fillAll(x, w, h, Paint()..shader = _linear(Offset.zero, const Offset(0, h), [_hex(0x050506), _hex(0x1a1819)]));
  _sky(x, w, h, r, h * .72, 120, 380, _hex(0x121112), .05, false);
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _linear(
        const Offset(0, h * .45),
        const Offset(0, h),
        [_rgba(180, 175, 170, 0), _rgba(150, 145, 140, .18)],
      ),
  );
  const px = w * .68, ly = h * .2, hx = px - 70, hy = ly - 14, fy = h * .92;
  final black = _fill(_hex(0x050505));
  x.drawRect(const Rect.fromLTWH(px - 6, ly, 12, h), black);
  x.drawRect(const Rect.fromLTWH(px - 14, h * .88, 28, h), black);
  x.drawPath(
    Path()
      ..moveTo(px, ly + 10)
      ..quadraticBezierTo(px, ly - 30, px - 70, ly - 26),
    _stroke(_hex(0x050505), 10),
  );
  x.drawPath(
    Path()
      ..moveTo(px - 100, ly - 16)
      ..lineTo(px - 40, ly - 16)
      ..lineTo(px - 55, ly - 34)
      ..lineTo(px - 85, ly - 34)
      ..close(),
    black,
  );
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(hx, hy),
        4,
        const Offset(hx, hy),
        190,
        [_rgba(255, 236, 205, .95), _rgba(255, 225, 190, .35), _rgba(255, 225, 190, 0)],
        [0, .15, 1],
      ),
  );
  final cone = Path()
    ..moveTo(hx - 14, hy)
    ..lineTo(hx + 14, hy)
    ..lineTo(hx + 220, fy)
    ..lineTo(hx - 240, fy)
    ..close();
  x.save();
  x.drawPath(
    cone,
    Paint()
      ..shader = _linear(
        const Offset(0, hy),
        const Offset(0, fy),
        [_rgba(255, 230, 200, .3), _rgba(255, 230, 200, .04)],
      ),
  );
  x.clipPath(cone);
  _rain(x, w, h, r, 500, .35, 1.2);
  x.restore();
  _rain(x, w, h, r, 500, .08);
  x.drawOval(
    Rect.fromCenter(center: const Offset(hx, fy + 6), width: 520, height: 52),
    Paint()
      ..shader = _radial(
        const Offset(hx, fy + 6),
        10,
        const Offset(hx, fy + 6),
        260,
        [_rgba(255, 230, 200, .25), _rgba(255, 230, 200, 0)],
      ),
  );
  const fx = w * .3;
  final figure = _fill(_hex(0x040404));
  x.drawCircle(const Offset(fx, fy - 238), 17, figure);
  x.drawPath(
    Path()
      ..moveTo(fx - 12, fy - 224)
      ..lineTo(fx + 12, fy - 224)
      ..lineTo(fx + 32, fy - 214)
      ..lineTo(fx + 46, fy - 70)
      ..lineTo(fx - 48, fy - 70)
      ..lineTo(fx - 32, fy - 214)
      ..close(),
    figure,
  );
  x.drawRect(const Rect.fromLTWH(fx - 22, fy - 75, 14, 75), figure);
  x.drawRect(const Rect.fromLTWH(fx + 6, fy - 75, 14, 75), figure);
  x.drawOval(Rect.fromCenter(center: const Offset(fx - 40, fy + 4), width: 140, height: 16), _fill(_rgba(0, 0, 0, .6)));
  _finish(x, w, h, r, 40, .75);
}

/// Callejón con escaleras de incendio y un letrero rojo.
void _alley(Canvas x) {
  const w = 700.0, h = 900.0;
  final r = _Rng(23);
  _fillAll(x, w, h, _fill(_hex(0x0e0d0e)));
  final scan = _fill(_rgba(255, 255, 255, .03));
  for (var y = 0.0; y < h; y += 12) {
    x.drawRect(Rect.fromLTWH(0, y, w, 1), scan);
  }
  final shade = _fill(_rgba(0, 0, 0, .6));
  for (var fl = 0; fl < 5; fl++) {
    final y = 50.0 + fl * 170;
    for (final wx in const [90.0, 330.0, 520.0]) {
      final lit = r() < .35;
      x.drawRect(Rect.fromLTWH(wx, y, 90, 120), _fill(lit ? _rgba(240, 220, 190, .45) : _hex(0x060606)));
      x.drawRect(Rect.fromLTWH(wx + 42, y, 6, 120), shade);
      x.drawRect(Rect.fromLTWH(wx, y + 56, 90, 6), shade);
    }
  }
  _fillAll(
    x,
    w,
    h,
    Paint()
      ..shader = _radial(
        const Offset(w * .96, h * .35),
        10,
        const Offset(w * .96, h * .35),
        380,
        [_rgba(230, 20, 35, .55), _rgba(230, 20, 35, 0)],
      ),
  );
  x.drawRect(const Rect.fromLTWH(w - 46, h * .22, 14, h * .26), _fill(_hex(0xff3040)));
  final iron = _fill(_hex(0x020202));
  for (var fl = 0; fl < 5; fl++) {
    final y = 190.0 + fl * 170;
    x.drawRect(Rect.fromLTWH(60, y, 420, 8), iron);
    final rail = Path()
      ..moveTo(60, y - 50)
      ..lineTo(480, y - 50);
    for (var px = 60.0; px <= 480; px += 20) {
      rail.moveTo(px, y - 50);
      rail.lineTo(px, y);
    }
    x.drawPath(rail, _stroke(_hex(0x020202), 3));
    if (fl < 4) {
      final a = fl.isOdd ? [80.0, y + 8, 300.0, y + 170] : [460.0, y + 8, 240.0, y + 170];
      x.drawLine(Offset(a[0], a[1]), Offset(a[2], a[3]), _stroke(_hex(0x020202), 6));
      final steps = Path();
      for (var s = 0; s < 12; s++) {
        final t = s / 12;
        final sx = a[0] + (a[2] - a[0]) * t;
        final sy = a[1] + (a[3] - a[1]) * t;
        steps.moveTo(sx - 14, sy);
        steps.lineTo(sx + 14, sy);
      }
      x.drawPath(steps, _stroke(_hex(0x020202), 2));
    }
  }
  _rain(x, w, h, r, 700, .14);
  _finish(x, w, h, r, 44, .7);
}
