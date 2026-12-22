// Lector real: image_picker (cámara o galería) y ML Kit en el equipo (modelo
// latino incluido). La foto se prueba girada 0°, 90°, 270° (y 180° si nada
// sirve) y se queda la lectura con más filas válidas. Los temporales se borran
// siempre; el original de la galería no se toca (image_picker entrega una copia).
// Si Android cierra Remi a mitad de camino, [MlKitPhotoReader.discardLost]
// barre lo que haya quedado en la caché.
// Ni el texto leído ni las rutas van a los registros.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart' show PlatformException;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../domain/payment_plan.dart';
import 'photo_reader.dart';

/// Lado más largo de las copias giradas (alcanza para leer una tabla).
const int kRotatedMaxSide = 3000;

/// Carpeta de la caché con los temporales propios (las copias giradas).
const String kPhotoTempFolder = 'remi_plan_foto';

class MlKitPhotoReader implements PhotoReader {
  /// Los parámetros solo se cambian en las pruebas.
  MlKitPhotoReader({
    Future<String?> Function(PhotoSource source)? pickImage,
    Future<List<OcrWord>> Function(String path)? recognize,
    Future<void> Function(String source, int degrees, String target)? rotate,
    Future<List<String>> Function()? lostImages,
    Future<Directory?> Function()? cacheDir,
  }) : _cacheDir = cacheDir ?? _androidCache,
       _pickImage = pickImage ?? _pickWithPlugin,
       _recognize = recognize ?? _recognizeWithMlKit,
       _rotate = rotate ?? rotateImageFile,
       _lostImages = lostImages ?? _lostFromPlugin;

  final Future<String?> Function(PhotoSource source) _pickImage;
  final Future<List<OcrWord>> Function(String path) _recognize;
  final Future<void> Function(String source, int degrees, String target) _rotate;
  final Future<List<String>> Function() _lostImages;

  /// Caché de la app; null = no hay qué barrer (fuera de Android).
  final Future<Directory?> Function() _cacheDir;

  Future<Directory?> _cache() async {
    try {
      return await _cacheDir();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    try {
      final path = await _pickImage(source);
      return path == null ? null : PickedPhoto(path);
    } on PlatformException catch (e) {
      throw PhotoReadException(pickErrorMessage(e.code, source));
    }
  }

  @override
  Future<PaymentPlan> read(PickedPhoto photo, {required DateTime now}) async {
    final temps = <String>[photo.path];
    try {
      final cache = await _cache();
      return await bestOrientation((degrees) async {
        var path = photo.path;
        if (degrees != 0) {
          if (cache == null) {
            path = '${photo.path}.g$degrees.png';
          } else {
            final own = await Directory('${cache.path}/$kPhotoTempFolder').create(recursive: true);
            path = '${own.path}/${File(photo.path).uri.pathSegments.last}.g$degrees.png';
          }
          // Antes de girar: si falla a medias, también se borra.
          temps.add(path);
          await _rotate(photo.path, degrees, path);
        }
        try {
          return parsePaymentPlan(await _recognize(path), now: now);
        } finally {
          if (degrees != 0) await deleteTempImage(path);
        }
      });
    } catch (_) {
      throw const PhotoReadException('No se pudo leer la foto. Prueba con otra, con buena luz y la tabla entera.');
    } finally {
      for (final path in temps) {
        await deleteTempImage(path);
      }
    }
  }

  @override
  Future<void> discard(PickedPhoto photo) => deleteTempImage(photo.path);

  @override
  Future<void> discardLost() async {
    try {
      for (final path in await _lostImages()) {
        await deleteTempImage(path);
      }
    } catch (_) {
      // Sin nada que recuperar (o sin el plugin): no hay nada que borrar.
    }
    final cache = await _cache();
    if (cache != null) await sweepPhotoCache(cache);
  }
}

const String _uuid = r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}';

/// Sueltos de image_picker en la raíz de la caché: la foto de la cámara
/// (`<uuid>123.jpg`), las reducidas (`scaled_*`) y sus copias giradas.
final RegExp _looseTemp = RegExp(
  '^(scaled_.+\\.(jpe?g|png|webp|heic|heif)|$_uuid.*\\.jpe?g)(\\.g(90|180|270)\\.png)?\$',
  caseSensitive: false,
);

/// Carpeta `<uuid>` con la copia de una foto de la galería.
final RegExp _uuidFolder = RegExp('^$_uuid\$', caseSensitive: false);

final RegExp _imageFile = RegExp(r'\.(jpe?g|png|webp|heic|heif|gif)$', caseSensitive: false);

String _nameOf(FileSystemEntity e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last;

/// Borra de [cache] los temporales de la foto y nada más: la carpeta propia,
/// los sueltos de image_picker y las imágenes de sus carpetas `<uuid>`. Lo demás
/// (por ejemplo, lo de file_picker) no se toca.
Future<void> sweepPhotoCache(Directory cache) async {
  try {
    await for (final entry in cache.list(followLinks: false)) {
      try {
        final name = _nameOf(entry);
        if (entry is File && _looseTemp.hasMatch(name)) {
          await entry.delete();
        } else if (entry is Directory && name == kPhotoTempFolder) {
          await entry.delete(recursive: true);
        } else if (entry is Directory && _uuidFolder.hasMatch(name)) {
          await for (final f in entry.list(followLinks: false)) {
            if (f is File && _imageFile.hasMatch(_nameOf(f))) await f.delete();
          }
          if (await entry.list().isEmpty) await entry.delete();
        }
      } catch (_) {
        // Se intenta de nuevo la próxima vez.
      }
    }
  } catch (_) {
    // Sin caché que leer.
  }
}

Future<Directory?> _androidCache() async => Platform.isAndroid ? await getTemporaryDirectory() : null;

/// Lee con las orientaciones que hagan falta y devuelve la mejor. Si todas
/// fallan, lanza.
Future<PaymentPlan> bestOrientation(Future<PaymentPlan> Function(int degrees) read) async {
  PaymentPlan? best;
  Object? error;
  Future<void> attempt(int degrees) async {
    try {
      final plan = await read(degrees);
      if (best == null || comparePlans(plan, best!) > 0) best = plan;
    } catch (e) {
      error = e;
    }
  }

  await attempt(0);
  // Todo cuadra derecha: no hace falta girar.
  if (best != null && best!.rows.isNotEmpty && !best!.hasProblems) return best!;
  await attempt(90);
  await attempt(270);
  if (best == null || _validRows(best!) == 0) await attempt(180);
  if (best == null) throw error ?? StateError('sin lectura');
  return best!;
}

int _validRows(PaymentPlan p) => p.rows.where((r) => r.isComplete && r.problems.isEmpty).length;

/// Positivo si [a] es mejor lectura que [b].
int comparePlans(PaymentPlan a, PaymentPlan b) {
  final scores = [
    _validRows(a) - _validRows(b),
    a.rows.where((r) => r.isComplete).length - b.rows.where((r) => r.isComplete).length,
    a.rows.length - b.rows.length,
    b.problems.length - a.problems.length,
  ];
  return scores.firstWhere((s) => s != 0, orElse: () => 0);
}

/// Borra una copia temporal; no falla si ya no está. Nunca toca el
/// almacenamiento compartido (donde están los originales de la galería).
Future<void> deleteTempImage(String path) async {
  final shared = path.startsWith('/storage/') || path.startsWith('/sdcard/');
  if (shared && !path.contains('/cache/')) return;
  try {
    final file = File(path);
    if (await file.exists()) await file.delete();
    // image_picker copia la de la galería en una carpeta propia: si quedó
    // vacía, también se va.
    final parent = file.parent;
    final name = parent.uri.pathSegments.where((s) => s.isNotEmpty).lastOrNull ?? '';
    if (RegExp(r'^[0-9a-f]{8}-[0-9a-f-]{27}$').hasMatch(name) && await parent.list().isEmpty) {
      await parent.delete();
    }
  } catch (_) {
    // Android limpia la caché igual.
  }
}

/// Mensaje en español según el código de error de image_picker.
String pickErrorMessage(String code, PhotoSource source) => switch (code) {
  'camera_access_denied' || 'camera_access_denied_without_prompt' || 'camera_access_restricted' =>
    'Remi no tiene permiso para usar la cámara. Actívalo en los ajustes de Android (Apps, Remi, Permisos) '
        'o elige la foto de la galería.',
  'photo_access_denied' || 'photo_access_denied_without_prompt' =>
    'Remi no tiene permiso para ver esa foto. Elige otra o usa la cámara.',
  'no_available_camera' => 'No hay una cámara disponible. Elige la foto de la galería.',
  _ => source == PhotoSource.camera ? 'No se pudo abrir la cámara.' : 'No se pudo abrir la galería.',
};

/// Gira la foto (respetando su orientación EXIF, que aplica el decodificador) y
/// la guarda como PNG en [target].
Future<void> rotateImageFile(String source, int degrees, String target) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(await File(source).readAsBytes());
  final codec = await ui.instantiateImageCodecWithSize(
    buffer,
    getTargetSize: (w, h) {
      final scale = math.min(1.0, kRotatedMaxSide / math.max(w, h));
      return ui.TargetImageSize(width: (w * scale).round(), height: (h * scale).round());
    },
  );
  final image = (await codec.getNextFrame()).image;
  codec.dispose();
  final w = image.width, h = image.height;
  final sideways = degrees == 90 || degrees == 270;
  final recorder = ui.PictureRecorder();
  final canvas = ui.Canvas(recorder);
  switch (degrees) {
    case 90:
      canvas.translate(h.toDouble(), 0);
    case 180:
      canvas.translate(w.toDouble(), h.toDouble());
    case 270:
      canvas.translate(0, w.toDouble());
  }
  canvas.rotate(degrees * math.pi / 180);
  canvas.drawImage(image, ui.Offset.zero, ui.Paint());
  final picture = recorder.endRecording();
  final rotated = await picture.toImage(sideways ? h : w, sideways ? w : h);
  picture.dispose();
  image.dispose();
  final data = await rotated.toByteData(format: ui.ImageByteFormat.png);
  rotated.dispose();
  await File(target).writeAsBytes(data!.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
}

// Sin maxWidth ni imageQuality: dejarían una segunda copia.
Future<String?> _pickWithPlugin(PhotoSource source) async {
  final file = await ImagePicker().pickImage(
    source: source == PhotoSource.camera ? ImageSource.camera : ImageSource.gallery,
    requestFullMetadata: false,
  );
  return file?.path;
}

Future<List<String>> _lostFromPlugin() async {
  if (!Platform.isAndroid) return const [];
  final lost = await ImagePicker().retrieveLostData();
  return {for (final f in lost.files ?? const <XFile>[]) f.path, if (lost.file != null) lost.file!.path}.toList();
}

Future<List<OcrWord>> _recognizeWithMlKit(String path) async {
  final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
  try {
    final result = await recognizer.processImage(InputImage.fromFilePath(path));
    return [
      for (final block in result.blocks)
        for (final line in block.lines)
          for (final e in line.elements)
            OcrWord(e.text, e.boundingBox.left, e.boundingBox.top, e.boundingBox.right, e.boundingBox.bottom),
    ];
  } finally {
    await recognizer.close();
  }
}
