// Fotos reales: cámara o galería (image_picker) en Android; un archivo
// (file_picker) en la PC. La cámara y la galería dejan copias temporales que se
// borran siempre; el archivo elegido en la PC se lee y no se toca. Si Android
// cierra Remi a mitad de camino, el barrido del lector del plan de pagos
// (MlKitPhotoReader.discardLost) limpia la caché al volver.
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show TargetPlatform, Uint8List, defaultTargetPlatform;
import 'package:flutter/services.dart' show PlatformException;
import 'package:image_picker/image_picker.dart';

import '../plan/mlkit_photo_reader.dart' show deleteTempImage, pickErrorMessage;
import '../plan/photo_reader.dart';
import 'photo_processing.dart';
import 'photo_source.dart';

const String _unreadable = 'No se pudo leer esa imagen. Prueba con otra foto.';

class DeviceDocumentPhotoSource implements DocumentPhotoSource {
  /// Los parámetros solo se cambian en las pruebas.
  DeviceDocumentPhotoSource({
    Future<String?> Function(DocumentPhotoOrigin origin)? pickImage,
    Future<Uint8List?> Function()? pickFile,
    Future<Uint8List?> Function(Uint8List input)? process,
  }) : _pickImage = pickImage ?? _pickWithPlugin,
       _pickFile = pickFile ?? _pickFileWithPlugin,
       _process = process ?? processDocumentPhoto;

  final Future<String?> Function(DocumentPhotoOrigin origin) _pickImage;
  final Future<Uint8List?> Function() _pickFile;
  final Future<Uint8List?> Function(Uint8List input) _process;

  @override
  List<DocumentPhotoOrigin> get origins => defaultTargetPlatform == TargetPlatform.android
      ? const [DocumentPhotoOrigin.camera, DocumentPhotoOrigin.gallery]
      : const [DocumentPhotoOrigin.file];

  @override
  Future<PickedDocument?> pick(DocumentPhotoOrigin origin) async {
    try {
      if (origin == DocumentPhotoOrigin.file) {
        final bytes = await _pickFile();
        return bytes == null ? null : PickedDocument(bytes: bytes);
      }
      final path = await _pickImage(origin);
      return path == null ? null : PickedDocument(path: path);
    } on PlatformException catch (e) {
      throw PhotoReadException(
        pickErrorMessage(
          e.code,
          origin == DocumentPhotoOrigin.camera ? PhotoSource.camera : PhotoSource.gallery,
        ),
      );
    } on PhotoReadException {
      rethrow;
    } catch (_) {
      throw const PhotoReadException('No se pudo abrir la imagen.');
    }
  }

  @override
  Future<Uint8List> prepare(PickedDocument picked) async {
    try {
      final path = picked.path;
      var input = picked.bytes;
      if (input == null && path != null) {
        final file = File(path);
        if (await file.length() > kDocumentInputMaxBytes) throw const PhotoReadException(_unreadable);
        input = await file.readAsBytes();
      }
      final out = input == null ? null : await _process(input);
      if (out == null) throw const PhotoReadException(_unreadable);
      return out;
    } on PhotoReadException {
      rethrow;
    } catch (_) {
      throw const PhotoReadException(_unreadable);
    } finally {
      await discard(picked);
    }
  }

  @override
  Future<void> discard(PickedDocument picked) async {
    final path = picked.path;
    if (path != null) await deleteTempImage(path);
  }
}

// Sin maxWidth ni imageQuality: dejarían una segunda copia.
Future<String?> _pickWithPlugin(DocumentPhotoOrigin origin) async {
  final file = await ImagePicker().pickImage(
    source: origin == DocumentPhotoOrigin.camera ? ImageSource.camera : ImageSource.gallery,
    requestFullMetadata: false,
  );
  return file?.path;
}

Future<Uint8List?> _pickFileWithPlugin() async {
  final file = await FilePicker.pickFile(type: FileType.image, dialogTitle: 'Elegir la foto del documento');
  if (file == null) return null;
  final size = await file.length();
  if (size == null || size > kDocumentInputMaxBytes) {
    throw const PhotoReadException('Ese archivo es demasiado grande.');
  }
  return file.readAsBytes();
}
