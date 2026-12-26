// Preparación de las fotos (tamaño, JPEG, sin EXIF, orientación) y borrado de
// temporales de la fuente real.
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:remi/domain/models.dart';
import 'package:remi/ui/documents/device_photo_source.dart';
import 'package:remi/ui/documents/photo_processing.dart';
import 'package:remi/ui/documents/photo_source.dart';
import 'package:remi/ui/sync/sync_controller.dart';

bool _hasExif(Uint8List bytes) => String.fromCharCodes(bytes).contains('Exif\u0000');

void main() {
  test('achica a 1600, respeta la orientación y quita el EXIF', () async {
    final source = img.Image(width: 2400, height: 1200);
    img.fill(source, color: img.ColorRgb8(20, 20, 20));
    // Franja blanca a la izquierda: al girar 90° queda arriba.
    img.fillRect(source, x1: 0, y1: 0, x2: 400, y2: 1199, color: img.ColorRgb8(255, 255, 255));
    source.exif.imageIfd.orientation = 6;
    source.exif.imageIfd['Make'] = 'CamaraSecreta';
    final input = img.encodeJpg(source);
    expect(_hasExif(input), isTrue);

    final out = (await processDocumentPhoto(input))!;
    expect(_hasExif(out), isFalse);
    expect(String.fromCharCodes(out).contains('CamaraSecreta'), isFalse);
    expect(out.length, lessThanOrEqualTo(kMaxPhotoBytes));
    final decoded = img.decodeJpg(out)!;
    expect((decoded.width, decoded.height), (800, 1600));
    expect(decoded.getPixel(400, 50).r, greaterThan(200));
    expect(decoded.getPixel(400, 1500).r, lessThan(60));
  });

  test('una imagen con mucho ruido baja hasta el tope de bytes', () {
    final random = Random(7);
    final noisy = img.Image(width: 1800, height: 1800);
    for (final p in noisy) {
      p.setRgb(random.nextInt(256), random.nextInt(256), random.nextInt(256));
    }
    final out = encodeDocumentPhoto(img.encodePng(noisy))!;
    expect(out.length, lessThanOrEqualTo(kMaxPhotoBytes));
  });

  group('PNG en gris o con paleta', () {
    /// PNG de 8x8 de un solo color, comprobando antes el tipo que se escribió.
    Uint8List png(img.Image image, List<num> pixel, {required int colorType, required int bits}) {
      for (final p in image) {
        p.r = pixel[0];
        // En 2 canales el segundo es el alfa (escribir g no hace nada).
        if (pixel.length > 1) p.a = pixel[1];
      }
      final out = img.encodePng(image);
      // IHDR: profundidad en el byte 24 y tipo de color en el 25.
      expect((out[24], out[25]), (bits, colorType));
      return out;
    }

    void expectColor(Uint8List input, (int, int, int) color) {
      final p = img.decodeJpg(encodeDocumentPhoto(input)!)!.getPixel(4, 4);
      expect(p.r, closeTo(color.$1, 3), reason: 'rojo');
      expect(p.g, closeTo(color.$2, 3), reason: 'verde');
      expect(p.b, closeTo(color.$3, 3), reason: 'azul');
    }

    img.Image blank(int channels, [img.Format format = img.Format.uint8]) =>
        img.Image(width: 8, height: 8, numChannels: channels, format: format);

    test('gris de 8 bits sigue gris', () {
      expectColor(png(blank(1), [200], colorType: 0, bits: 8), (200, 200, 200));
    });

    test('gris de 16 bits sigue gris', () {
      expectColor(png(blank(1, img.Format.uint16), [200 * 257], colorType: 0, bits: 16), (200, 200, 200));
    });

    test('gris de 1 bit: blanco sigue blanco', () {
      expectColor(png(blank(1, img.Format.uint1), [1], colorType: 0, bits: 1), (255, 255, 255));
    });

    // Gris 100 a media opacidad sobre blanco: unos 177.
    test('gris con alfa de 8 bits se aplana sobre blanco', () {
      expectColor(png(blank(2), [100, 128], colorType: 4, bits: 8), (177, 177, 177));
    });

    test('gris con alfa de 16 bits se aplana sobre blanco', () {
      expectColor(
        png(blank(2, img.Format.uint16), [100 * 257, 128 * 257], colorType: 4, bits: 16),
        (177, 177, 177),
      );
    });

    test('gris con alfa que hay que achicar sigue gris', () {
      final image = img.Image(width: 2000, height: 1000, numChannels: 2);
      for (final p in image) {
        p
          ..r = 100
          ..a = 128;
      }
      expectColor(img.encodePng(image), (177, 177, 177));
    });

    test('con paleta conserva el color', () {
      final image = img.Image(width: 8, height: 8, numChannels: 3, withPalette: true);
      image.palette!.setRgb(1, 30, 120, 210);
      expectColor(png(image, [1], colorType: 3, bits: 8), (30, 120, 210));
    });

    test('con paleta y transparencia se aplana sobre blanco', () {
      final image = img.Image(width: 8, height: 8, numChannels: 4, withPalette: true);
      image.palette!.setRgba(1, 100, 100, 100, 128);
      expectColor(png(image, [1], colorType: 3, bits: 8), (177, 177, 177));
    });
  });

  test('algo que no es una imagen no se acepta', () {
    expect(encodeDocumentPhoto(Uint8List.fromList(List.filled(200, 3))), isNull);
  });

  group('fuente real', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('remi_doc'));
    tearDown(() => dir.deleteSync(recursive: true));

    File temp() => File('${dir.path}/foto.jpg')..writeAsBytesSync([1, 2, 3]);

    test('borra el temporal tras prepararlo, también si falla', () async {
      for (final result in [Uint8List.fromList([9]), null]) {
        final file = temp();
        final source = DeviceDocumentPhotoSource(
          pickImage: (_) async => file.path,
          process: (_) async => result,
        );
        final picked = (await source.pick(DocumentPhotoOrigin.camera))!;
        if (result == null) {
          await expectLater(source.prepare(picked), throwsA(isA<UserMessageException>()));
        } else {
          expect(await source.prepare(picked), [9]);
        }
        expect(file.existsSync(), isFalse);
      }
    });

    test('cancelar da null y descartar borra la copia', () async {
      final file = temp();
      final source = DeviceDocumentPhotoSource(pickImage: (_) async => null, pickFile: () async => null);
      expect(await source.pick(DocumentPhotoOrigin.gallery), isNull);
      expect(await source.pick(DocumentPhotoOrigin.file), isNull);
      await source.discard(PickedDocument(path: file.path));
      expect(file.existsSync(), isFalse);
    });
  });
}
