// Lector de fotos real, con la cámara y el OCR falsos y archivos de prueba.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/payment_plan.dart';
import 'package:remi/ui/plan/mlkit_photo_reader.dart';
import 'package:remi/ui/plan/photo_reader.dart';

final now = DateTime(2026, 12, 12);

/// Palabras de una tabla inventada, con sus cajas.
List<OcrWord> table({int rows = 3}) {
  OcrWord w(String text, double x, double y) => OcrWord(text, x, y, x + 8.0 * text.length, y + 20);
  const months = ['DICIEMBRE', 'ENERO', 'FEBRERO'];
  return [
    w('Capital', 100, 0), w('Interes', 250, 0), w('Cuota', 400, 0),
    for (var i = 0; i < rows; i++) ...[
      w('${i + 1}', 20, 40.0 + 40 * i),
      w('1.000,00', 100, 40.0 + 40 * i),
      w('100,00', 250, 40.0 + 40 * i),
      w('1.100,00', 400, 40.0 + 40 * i),
      w(months[i], 550, 40.0 + 40 * i),
    ],
  ];
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('remi_foto'));
  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  Future<String> photo() async => (await File('${dir.path}/foto.jpg').writeAsBytes([1, 2, 3])).path;
  List<String> left() => [for (final f in dir.listSync()) f.uri.pathSegments.last];

  test('prueba las orientaciones, se queda con la mejor y borra todo', () async {
    final tried = <int>[];
    final reader = MlKitPhotoReader(
      rotate: (source, degrees, target) async {
        tried.add(degrees);
        await File(target).writeAsBytes([degrees % 256]);
      },
      recognize: (path) async => path.endsWith('.g270.png') ? table() : const [],
    );
    final plan = await reader.read(PickedPhoto(await photo()), now: now);
    expect(plan.rows, hasLength(3));
    expect(tried, [90, 270]);
    expect(left(), isEmpty);
  });

  test('sin filas en 0, 90 y 270 prueba 180', () async {
    final tried = <int>[];
    final reader = MlKitPhotoReader(
      rotate: (source, degrees, target) async {
        tried.add(degrees);
        await File(target).writeAsBytes([1]);
      },
      recognize: (path) async => const [],
    );
    final plan = await reader.read(PickedPhoto(await photo()), now: now);
    expect(plan.rows, isEmpty);
    expect(tried, [90, 270, 180]);
    expect(left(), isEmpty);
  });

  test('si el OCR falla, igual borra la foto y las copias giradas', () async {
    final reader = MlKitPhotoReader(
      rotate: (source, degrees, target) async {
        await File(target).writeAsBytes([1]);
        throw StateError('a medias');
      },
      recognize: (path) async => throw StateError('falla'),
    );
    await expectLater(reader.read(PickedPhoto(await photo()), now: now), throwsA(isA<PhotoReadException>()));
    expect(left(), isEmpty);
  });

  test('discard y discardLost borran; un original compartido no se toca', () async {
    final lost = await photo();
    final reader = MlKitPhotoReader(lostImages: () async => [lost]);
    await reader.discardLost();
    expect(left(), isEmpty);
    final other = await photo();
    await reader.discard(PickedPhoto(other));
    expect(left(), isEmpty);
    // No existe y es almacenamiento compartido: no lanza ni hace nada.
    await deleteTempImage('/storage/emulated/0/DCIM/foto.jpg');
  });

  test('al montar barre los temporales de la foto de la caché y nada más', () async {
    const uuid = '0f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b';
    const other = '1f1e2d3c-4b5a-6978-8a9b-0c1d2e3f4a5b';
    Future<void> make(String path) async => (await File('${dir.path}/$path').create(recursive: true)).writeAsBytes([1]);
    final gone = [
      '${uuid}123456.jpg',
      '${uuid}123456.jpg.g90.png',
      'scaled_foto.jpg',
      '$uuid/IMG_0001.jpg',
      '$kPhotoTempFolder/x.g270.png',
    ];
    final kept = [
      'file_picker/123/copia.remibak',
      'file_picker/123/foto.jpg',
      'share/nota.txt',
      'otra.jpg',
      '$uuid.remibak',
      '$other/datos.bin',
    ];
    for (final path in [...gone, ...kept]) {
      await make(path);
    }
    await MlKitPhotoReader(lostImages: () async => const [], cacheDir: () async => dir).discardLost();
    for (final path in gone) {
      expect(File('${dir.path}/$path').existsSync(), isFalse, reason: path);
    }
    for (final path in kept) {
      expect(File('${dir.path}/$path').existsSync(), isTrue, reason: path);
    }
    expect(Directory('${dir.path}/$uuid').existsSync(), isFalse);
    expect(Directory('${dir.path}/$kPhotoTempFolder').existsSync(), isFalse);
  });

  test('las copias giradas van a la carpeta propia de la caché', () async {
    final targets = <String>[];
    final reader = MlKitPhotoReader(
      cacheDir: () async => dir,
      rotate: (source, degrees, target) async {
        targets.add(target);
        await File(target).writeAsBytes([1]);
      },
      recognize: (path) async => const [],
    );
    await reader.read(PickedPhoto(await photo()), now: now);
    expect(targets, isNotEmpty);
    expect(targets.every((t) => t.startsWith('${dir.path}/$kPhotoTempFolder/')), isTrue);
    expect(Directory('${dir.path}/$kPhotoTempFolder').listSync(), isEmpty);
  });

  test('el permiso de cámara negado llega como mensaje en español', () async {
    final reader = MlKitPhotoReader(
      pickImage: (_) async => throw PlatformException(code: 'camera_access_denied'),
    );
    await expectLater(
      reader.pick(PhotoSource.camera),
      throwsA(isA<PhotoReadException>().having((e) => e.message, 'message', contains('permiso'))),
    );
    expect(await MlKitPhotoReader(pickImage: (_) async => null).pick(PhotoSource.gallery), isNull);
  });

  test('girar 90 y 270 intercambia ancho y alto; 180 no', () async {
    final recorder = ui.PictureRecorder();
    ui.Canvas(recorder).drawRect(const ui.Rect.fromLTWH(0, 0, 3, 2), ui.Paint());
    final image = await recorder.endRecording().toImage(3, 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    final source = '${dir.path}/a.png';
    await File(source).writeAsBytes(png!.buffer.asUint8List());

    for (final (degrees, w, h) in [(90, 2, 3), (180, 3, 2), (270, 2, 3)]) {
      final target = '${dir.path}/g$degrees.png';
      await rotateImageFile(source, degrees, target);
      final codec = await ui.instantiateImageCodec(await File(target).readAsBytes());
      final out = (await codec.getNextFrame()).image;
      expect((out.width, out.height), (w, h), reason: '$degrees');
    }
  });
}
