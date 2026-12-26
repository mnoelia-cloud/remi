// Prepara la foto de un documento: la endereza según EXIF, la achica a
// kDocumentPhotoMaxSide, la pasa a JPEG de como mucho kMaxPhotoBytes y sin
// ningún metadato (ubicación, cámara, fecha). Todo en memoria: no escribe
// archivos.
import 'dart:isolate';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import '../../domain/models.dart';

const int kDocumentPhotoMaxSide = 1600;

/// Tope del archivo de entrada (una foto de 50 MP ronda los 20 MB).
const int kDocumentInputMaxBytes = 40 * 1024 * 1024;

/// JPEG listo para guardar, o null si [input] no se puede leer como imagen.
/// Fuera del hilo principal.
Future<Uint8List?> processDocumentPhoto(Uint8List input) async {
  if (input.isEmpty || input.length > kDocumentInputMaxBytes) return null;
  final direct = await Isolate.run(() => encodeDocumentPhoto(input));
  if (direct != null) return direct;
  // Formatos que solo entiende el sistema (por ejemplo HEIC de la galería).
  final raw = await _decodeWithSystem(input);
  if (raw == null) return null;
  final (width, height, rgba) = raw;
  return Isolate.run(
    () => _compress(img.Image.fromBytes(width: width, height: height, bytes: rgba.buffer, numChannels: 4)),
  );
}

/// La parte sin Flutter de [processDocumentPhoto] (también para las pruebas).
Uint8List? encodeDocumentPhoto(Uint8List input) {
  try {
    final decoded = img.decodeImage(input);
    if (decoded == null) return null;
    // Primero enderezar: después se pierde la orientación EXIF.
    return _compress(img.bakeOrientation(decoded));
  } catch (_) {
    return null;
  }
}

/// Gris (1 canal) y gris con alfa (2) a RGBA de 8 bits. El paquete los trata
/// como rojo y rojo-verde: saldrían en rojo y sin transparencia.
img.Image _expandGray(img.Image source) {
  if (source.numChannels >= 3) return source;
  final out = img.Image(width: source.width, height: source.height, numChannels: 4);
  for (final p in source) {
    final gray = (p.r * 255 / p.maxChannelValue).round();
    final alpha = source.numChannels == 2 ? (p.a * 255 / p.maxChannelValue).round() : 255;
    out.setPixelRgba(p.x, p.y, gray, gray, gray, alpha);
  }
  return out;
}

Uint8List? _compress(img.Image input) {
  // Antes de achicar: el redimensionado tampoco entiende el alfa de 2 canales.
  final source = _expandGray(input);
  var side = kDocumentPhotoMaxSide;
  for (var attempt = 0; attempt < 8; attempt++) {
    final long = source.width > source.height ? source.width : source.height;
    final resized = long <= side
        ? source
        : img.copyResize(
            source,
            width: source.width >= source.height ? side : null,
            height: source.height > source.width ? side : null,
            interpolation: img.Interpolation.average,
          );
    // Lienzo nuevo y blanco: aplana la transparencia y no hereda metadatos.
    final clean = img.Image(width: resized.width, height: resized.height, numChannels: 3);
    img.fill(clean, color: img.ColorRgb8(255, 255, 255));
    img.compositeImage(clean, resized);
    for (final quality in const [85, 72, 60, 48]) {
      final out = img.encodeJpg(clean, quality: quality);
      if (out.length <= kMaxPhotoBytes) return out;
    }
    side = (side * 0.8).round();
  }
  return null;
}

Future<(int, int, Uint8List)?> _decodeWithSystem(Uint8List input) async {
  try {
    final buffer = await ui.ImmutableBuffer.fromUint8List(input);
    final codec = await ui.instantiateImageCodecWithSize(
      buffer,
      getTargetSize: (w, h) {
        final long = w > h ? w : h;
        if (long <= kDocumentPhotoMaxSide) return ui.TargetImageSize(width: w, height: h);
        final scale = kDocumentPhotoMaxSide / long;
        return ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round());
      },
    );
    final image = (await codec.getNextFrame()).image;
    codec.dispose();
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    final width = image.width, height = image.height;
    image.dispose();
    if (data == null) return null;
    return (width, height, Uint8List.fromList(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes)));
  } catch (_) {
    return null;
  }
}
