// De dónde salen las fotos de un documento. La real está en
// device_photo_source.dart; las pruebas usan una falsa. Nada de esto se registra.
import 'dart:typed_data';

enum DocumentPhotoOrigin {
  camera('Sacar una foto'),
  gallery('Elegir de la galería'),
  file('Elegir un archivo');

  const DocumentPhotoOrigin(this.label);

  final String label;
}

/// Lo elegido, todavía sin preparar. Sin ruta ni contenido en el texto.
class PickedDocument {
  const PickedDocument({this.path, this.bytes});

  /// Copia temporal de la cámara o la galería (se borra siempre).
  final String? path;

  /// Contenido ya leído (archivo elegido en la PC; el original no se toca).
  final Uint8List? bytes;

  @override
  String toString() => 'PickedDocument';
}

abstract interface class DocumentPhotoSource {
  List<DocumentPhotoOrigin> get origins;

  /// Abre la cámara, la galería o el selector. Null si se cancela. Lanza
  /// `UserMessageException` si no se pudo.
  Future<PickedDocument?> pick(DocumentPhotoOrigin origin);

  /// Devuelve el JPEG listo para guardar (tamaño acotado y sin metadatos) y
  /// borra el temporal, también si falla. Lanza `UserMessageException`.
  Future<Uint8List> prepare(PickedDocument picked);

  /// Borra el temporal sin usarlo (por ejemplo, si Remi se bloqueó).
  Future<void> discard(PickedDocument picked);
}
