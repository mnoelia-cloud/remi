// Herramienta del líder: dibuja Remi con los datos de ejemplo y guarda
// imágenes chicas en build/screens/ (no se suben a git), para comparar con la
// maqueta del plan (docs/plan-remi.html) sin abrir la app ni tocar datos reales.
//
// Por defecto saca solo 4 capturas (PC 1920x1080, PC 1366x768, ventana
// 800x600 y celular), reducidas a 960 px de ancho como máximo. Para otras:
//   $env:REMI_SCREENS = 'dinero'          # vistas de dinero
//   $env:REMI_SCREENS = 'todas'           # todo el catálogo
//   $env:REMI_SCREENS = 'pc-2560x1440,cel-dinero'   # por nombre
//
// Uso, desde la carpeta del proyecto:
//   & .\tool\flutter.ps1 test tool/screens/render_screens_test.dart
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/data/sample_data.dart';
import 'package:remi/theme/remi_theme.dart';
import 'package:remi/ui/remi_home.dart';

/// Sábado 12 de diciembre de 2026 a las 10:00, como en la maqueta.
final DateTime _now = DateTime(2026, 12, 12, 10);

/// Ancho máximo de las imágenes guardadas (se dibuja al tamaño real y se
/// guarda reducido).
const double _maxWidth = 960;

/// Una captura: tamaño en píxeles lógicos (lo que ve Flutter tras la escala de
/// Windows), plataforma y, si hace falta, un toque antes de capturar.
class _Shot {
  const _Shot(this.size, {this.phone = false, this.tap, this.tapLast = false, this.groups = const {}});
  final Size size;
  final bool phone;

  /// Texto que se toca antes de la captura (null = como abre).
  final String? tap;

  /// Tocar la última coincidencia de [tap] en vez de la primera.
  final bool tapLast;

  /// Grupos de REMI_SCREENS que la incluyen ("basicas", "dinero").
  final Set<String> groups;
}

/// Catálogo. Las "basicas" salen siempre que no se pida otra cosa.
const Map<String, _Shot> _catalog = {
  // La pantalla de la persona: Full HD al 100 %.
  'pc-1920x1080': _Shot(Size(1920, 1080), groups: {'basicas'}),
  // Portátil chica.
  'pc-1366x768': _Shot(Size(1366, 768), groups: {'basicas'}),
  // Ventana chica: dos paneles.
  'pc-ventana-800x600': _Shot(Size(800, 600), groups: {'basicas'}),
  'cel-hoy': _Shot(Size(412, 915), phone: true, groups: {'basicas'}),
  // Dinero.
  'pc-1920x1080-deudas': _Shot(Size(1920, 1080), tap: 'Deudas', groups: {'dinero'}),
  'pc-1920x1080-pagos': _Shot(Size(1920, 1080), tap: 'Pagos', groups: {'dinero'}),
  'cel-dinero': _Shot(Size(412, 915), phone: true, tap: 'Dinero', tapLast: true, groups: {'dinero'}),
  // Otros tamaños de PC.
  'pc-1920x1080-150': _Shot(Size(1280, 720)),
  'pc-1920x1080-125': _Shot(Size(1536, 864)),
  'pc-2560x1440': _Shot(Size(2560, 1440)),
  'pc-media-1080': _Shot(Size(960, 1040)),
  'pc-ventana-1000x700': _Shot(Size(1000, 700)),
  'pc-ultraancha-3440x1440': _Shot(Size(3440, 1440)),
};

/// Nombres a sacar según REMI_SCREENS (vacío = las básicas).
List<String> _selected() {
  final raw = (Platform.environment['REMI_SCREENS'] ?? '').trim();
  final wanted = raw.isEmpty ? {'basicas'} : raw.split(',').map((s) => s.trim()).where((s) => s.isNotEmpty).toSet();
  if (wanted.contains('todas')) return _catalog.keys.toList();
  return [
    for (final MapEntry(key: name, value: shot) in _catalog.entries)
      if (wanted.contains(name) || shot.groups.any(wanted.contains)) name,
  ];
}

Future<void> _loadFonts() async {
  Future<void> family(String name, List<String> files) async {
    final loader = FontLoader(name);
    for (final f in files) {
      final bytes = File(f).readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }

  await family('BebasNeue', ['assets/fonts/BebasNeue-Regular.ttf']);
  await family('Barlow', [
    'assets/fonts/Barlow-Regular.ttf',
    'assets/fonts/Barlow-Medium.ttf',
    'assets/fonts/Barlow-SemiBold.ttf',
    'assets/fonts/Barlow-Bold.ttf',
  ]);
  await family('IMFellEnglish', [
    'assets/fonts/IMFellEnglish-Regular.ttf',
    'assets/fonts/IMFellEnglish-Italic.ttf',
  ]);
  final flutterRoot = Platform.environment['FLUTTER_ROOT'];
  if (flutterRoot != null) {
    final icons = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (icons.existsSync()) await family('MaterialIcons', [icons.path]);
  }
}

void main() {
  testWidgets('dibuja Remi (capturas chicas)', (tester) async {
    await tester.runAsync(_loadFonts);
    final out = Directory('build/screens')..createSync(recursive: true);
    final names = _selected();
    expect(names, isNotEmpty, reason: 'REMI_SCREENS no coincide con ninguna captura');

    for (final name in names) {
      final shot = _catalog[name]!;
      // flutter_test usa Android por defecto: en la PC se fuerza Windows.
      debugDefaultTargetPlatformOverride = shot.phone ? TargetPlatform.android : TargetPlatform.windows;
      tester.view.physicalSize = shot.size;
      tester.view.devicePixelRatio = 1;
      final repo = InMemoryReminderRepository(
        initial: sampleReminders(_now),
        people: samplePeople(),
        payments: samplePayments(_now),
        clock: () => _now,
      );
      final boundary = GlobalKey();
      await tester.pumpWidget(RepaintBoundary(
        key: boundary,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: remiTheme(),
          locale: remiLocale,
          supportedLocales: remiSupportedLocales,
          localizationsDelegates: remiLocalizationsDelegates,
          home: RemiHome(repository: repo, money: repo, settings: repo, clock: () => _now, onLock: () {}),
        ),
      ));
      await _settle(tester);
      final tap = shot.tap;
      if (tap != null) {
        final found = find.text(tap);
        await tester.tap(shot.tapLast ? found.last : found.first);
        await _settle(tester);
      }
      final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final ratio = shot.size.width > _maxWidth ? _maxWidth / shot.size.width : 1.0;
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: ratio);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
      await tester.pumpWidget(const SizedBox());
      await repo.close();
      debugDefaultTargetPlatformOverride = null;
    }
    tester.view.reset();
  });
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}
