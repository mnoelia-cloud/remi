import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/theme/remi_theme.dart';
import 'package:remi/theme/tokens.dart';
import 'package:remi/ui/art/chains.dart';
import 'package:remi/ui/art/glyphs.dart';
import 'package:remi/ui/art/scenes.dart';
import 'package:remi/ui/art/skull.dart';
import 'package:remi/ui/art/svg_path.dart';

void main() {
  group('rutas SVG', () {
    test('la calavera ocupa su cuadro de 100 × 120', () {
      final b = skullPath.getBounds();
      expect(b.left, closeTo(8, 0.5));
      expect(b.top, closeTo(4, 0.5));
      expect(b.right, closeTo(92, 0.5));
      expect(b.bottom, closeTo(105, 0.5));
      expect(skullPath.fillType, PathFillType.evenOdd);
      // Los ojos quedan huecos.
      expect(skullPath.contains(const Offset(30, 58)), isFalse);
      expect(skullPath.contains(const Offset(50, 30)), isTrue);
    });

    test('todos los iconos se leen y caben en 24 × 24', () {
      for (final g in RemiGlyph.values) {
        final b = g.path.getBounds();
        expect(b.left, greaterThanOrEqualTo(-0.5), reason: g.name);
        expect(b.top, greaterThanOrEqualTo(-0.5), reason: g.name);
        expect(b.right, lessThanOrEqualTo(24.5), reason: g.name);
        expect(b.bottom, lessThanOrEqualTo(24.5), reason: g.name);
      }
    });

    test('comandos relativos, implícitos, curvas suaves y arcos', () {
      final p = parseSvgPath('m10 10 10 0v10h-10z');
      expect(p.getBounds(), const Rect.fromLTRB(10, 10, 20, 20));
      final arc = parseSvgPath('M2 12a10 10 0 1 0 20 0 10 10 0 1 0-20 0');
      expect(arc.getBounds().width, closeTo(20, 0.5));
      expect(arc.getBounds().height, closeTo(20, 0.5));
      final s = parseSvgPath('M0 0C0 10 10 10 10 0S20-10 20 0');
      expect(s.getBounds().right, closeTo(20, 0.01));
      final q = parseSvgPath('M0 0Q5 10 10 0T20 0');
      expect(q.getBounds().right, closeTo(20, 0.01));
      final dots = parseSvgPath('M.5.5L1e1 1E1');
      expect(dots.getBounds(), const Rect.fromLTRB(.5, .5, 10, 10));
    });

    test('una ruta inválida avisa', () {
      expect(() => parseSvgPath('10 10'), throwsFormatException);
      expect(() => parseSvgPath('M10'), throwsFormatException);
      expect(() => parseSvgPath('M0 0X1 1'), throwsFormatException);
    });
  });

  test('cada escena se dibuja con su semilla sin errores', () {
    for (final scene in RemiScene.values) {
      final recorder = ui.PictureRecorder();
      paintScene(Canvas(recorder), scene);
      final picture = recorder.endRecording();
      expect(picture, isNotNull, reason: scene.name);
      picture.dispose();
    }
  });

  testWidgets('portadas, cadenas, calavera e iconos se pintan', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: remiTheme(),
        home: Scaffold(
          body: ListView(
            children: [
              for (final s in RemiScene.values) SizedBox(height: 60, child: SceneArt(s)),
              const ChainLine(),
              const ChainOrnament(),
              const Row(
                children: [
                  SkullBadge(),
                  SkullMark(),
                  RemiIcon(RemiGlyph.lock, semanticLabel: 'Candado'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    expect(find.byType(SceneArt), findsNWidgets(RemiScene.values.length));
    expect(find.bySemanticsLabel('Candado'), findsOneWidget);
  });

  test('el tema usa los colores y fuentes de tokens.dart', () {
    final theme = remiTheme();
    expect(theme.brightness, Brightness.dark);
    expect(theme.scaffoldBackgroundColor, RemiColors.bg);
    expect(theme.colorScheme.primary, RemiColors.red);
    expect(theme.colorScheme.onSurface, RemiColors.bone);
    expect(theme.textTheme.headlineLarge!.fontFamily, RemiFonts.serif);
    expect(theme.textTheme.displayMedium!.fontFamily, RemiFonts.display);
    expect(theme.textTheme.bodyLarge!.fontFamily, RemiFonts.body);
    expect(theme.materialTapTargetSize, MaterialTapTargetSize.padded);
  });
}
