// Lo que la pantalla del plan de pagos necesita para sacar o elegir una foto y
// leerla. La versión real (image_picker + ML Kit) está en mlkit_photo_reader.dart;
// las pruebas usan una falsa. Nada de lo leído se registra.
import '../../domain/payment_plan.dart';
import '../sync/sync_controller.dart' show UserMessageException;

enum PhotoSource { camera, gallery }

/// Foto temporal (copia de la cámara o de la galería). Sin la ruta en el texto.
class PickedPhoto {
  const PickedPhoto(this.path);

  final String path;

  @override
  String toString() => 'PickedPhoto';
}

/// Error que se muestra tal cual.
class PhotoReadException extends UserMessageException {
  const PhotoReadException(super.message);
}

abstract interface class PhotoReader {
  /// Abre la cámara o la galería. Null si se cancela.
  Future<PickedPhoto?> pick(PhotoSource source);

  /// Lee la tabla. Borra SIEMPRE la foto temporal, también si falla.
  Future<PaymentPlan> read(PickedPhoto photo, {required DateTime now});

  /// Borra la foto temporal sin leerla (por ejemplo, si Remi se bloqueó).
  Future<void> discard(PickedPhoto photo);

  /// Borra lo que haya quedado de una captura que Android interrumpió.
  Future<void> discardLost();
}
