// Herramienta del líder: dibuja Remi con los datos de ejemplo, en varios
// tamaños de pantalla de PC y en el celular, y guarda las imágenes en
// build/screens/ (no se suben a git). Sirve para comparar con la maqueta del
// plan (docs/plan-remi.html) sin abrir la app de verdad ni tocar datos reales.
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

/// Tamaños de ventana en píxeles lógicos (lo que ve Flutter tras la escala de
/// Windows). Nombre → tamaño.
const Map<String, Size> _sizes = {
  // Full HD al 150 % (portátiles chicas): 1280x720.
  '1920x1080-150': Size(1280, 720),
  // Portátil chica: 1366x768 al 100 %.
  '1366x768': Size(1366, 768),
  // Full HD al 125 % (lo más común en portátiles): 1536x864.
  '1920x1080-125': Size(1536, 864),
  // Full HD al 100 %.
  '1920x1080': Size(1920, 1080),
  // 2K al 100 %.
  '2560x1440': Size(2560, 1440),
  // Ventana a media pantalla en Full HD al 100 %.
  'media-1080': Size(960, 1040),
  // Ventana chica: justo en el límite de los tres paneles.
  'ventana-1000x700': Size(1000, 700),
  // Pantalla ultra ancha.
  'ultraancha-3440x1440': Size(3440, 1440),
  // Ventana chica.
  'ventana-800x600': Size(800, 600),
};

/// El S25 Ultra en píxeles lógicos.
const Size _phone = Size(412, 915);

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
  late Directory out;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  /// Dibuja Remi en [size] y guarda una imagen por cada paso de [steps]
  /// (nombre → toques antes de la captura; null = como abre).
  Future<void> shoot(
    WidgetTester tester, {
    required String prefix,
    required Size size,
    required TargetPlatform platform,
    required Map<String, Future<void> Function()?> steps,
  }) async {
    debugDefaultTargetPlatformOverride = platform;
    tester.view.physicalSize = size;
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
    await settle(tester);
    for (final MapEntry(key: name, value: step) in steps.entries) {
      if (step != null) {
        await step();
        await settle(tester);
      }
      final render = boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      await tester.runAsync(() async {
        final image = await render.toImage(pixelRatio: 1);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/$prefix-$name.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    await tester.pumpWidget(const SizedBox());
    await repo.close();
    debugDefaultTargetPlatformOverride = null;
  }

  testWidgets('dibuja Remi en la PC y en el celular', (tester) async {
    await tester.runAsync(_loadFonts);
    out = Directory('build/screens')..createSync(recursive: true);
    Future<void> tap(String text) => tester.tap(find.text(text).first);

    // PC (flutter_test usa Android por defecto: se fuerza Windows).
    for (final MapEntry(key: name, value: size) in _sizes.entries) {
      await shoot(tester, prefix: 'pc', size: size, platform: TargetPlatform.windows, steps: {
        name: null,
        // La vista de dinero, solo en la pantalla de la persona y en la base.
        if (name == '1920x1080' || name == '1920x1080-125') ...{
          '$name-deudas': () => tap('Deudas'),
          '$name-pagos': () => tap('Pagos'),
        },
      });
    }

    // Celular.
    await shoot(tester, prefix: 'cel', size: _phone, platform: TargetPlatform.android, steps: {
      'hoy': null,
      'dinero': () => tester.tap(find.text('Dinero').last),
    });
    tester.view.reset();
  });
}
