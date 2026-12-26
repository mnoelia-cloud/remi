// Errores de la sincronización. Los mensajes están en español, listos para la
// interfaz, y nunca incluyen datos de la persona (títulos, montos, claves).
library;

enum SyncErrorCode {
  /// No hay ningún dispositivo emparejado.
  notPaired,

  /// No se encontró el otro dispositivo en la red.
  peerNotFound,

  /// La dirección no es de una red privada (se rechaza).
  networkNotPrivate,

  /// El QR ya venció o no tiene el formato correcto.
  offerExpired,
  offerInvalid,

  /// Apretón de manos fallido (secreto, clave no emparejada o alteración).
  handshakeFailed,

  /// Mensaje alterado, repetido o fuera de orden.
  protocolError,

  /// Se pasó el tamaño máximo permitido.
  tooLarge,

  /// Se agotó el tiempo de espera.
  timeout,

  /// El otro lado cortó la conexión.
  connectionClosed,

  /// El otro lado tiene otra versión de Remi (protocolo distinto).
  updateRequired,

  /// La persona (o el otro lado) no confirmó el código.
  rejected,

  /// Ya hay una sincronización o un emparejamiento en curso.
  busy,

  /// Falló algo del lado de este dispositivo.
  failed,
}

class SyncException implements Exception {
  const SyncException(this.code, [String? message]) : _message = message;

  final SyncErrorCode code;
  final String? _message;

  /// Texto en español para mostrar.
  String get message => _message ?? _defaults[code]!;

  static const Map<SyncErrorCode, String> _defaults = {
    SyncErrorCode.notPaired: 'Todavía no hay un dispositivo emparejado.',
    SyncErrorCode.peerNotFound:
        'No encontré el otro dispositivo. Abre Remi allí y activa "Aceptar sincronización".',
    SyncErrorCode.networkNotPrivate: 'Solo se sincroniza dentro de una red privada (tu Wi-Fi de casa).',
    SyncErrorCode.offerExpired: 'El código QR venció. Genera uno nuevo.',
    SyncErrorCode.offerInvalid: 'Ese código QR no es válido.',
    SyncErrorCode.handshakeFailed: 'No se pudo establecer una conexión segura con el otro dispositivo.',
    SyncErrorCode.protocolError: 'El otro dispositivo envió algo inesperado. Se canceló la sincronización.',
    SyncErrorCode.tooLarge: 'Los datos recibidos son demasiado grandes. Se canceló la sincronización.',
    SyncErrorCode.timeout: 'El otro dispositivo tardó demasiado en responder.',
    SyncErrorCode.connectionClosed: 'Se cortó la conexión con el otro dispositivo.',
    SyncErrorCode.updateRequired:
        'Las versiones de Remi no coinciden: actualiza Remi en los dos equipos. No se cambió nada.',
    SyncErrorCode.rejected: 'El emparejamiento se canceló.',
    SyncErrorCode.busy: 'Ya hay una sincronización en curso.',
    SyncErrorCode.failed: 'No se pudo completar la sincronización.',
  };

  @override
  String toString() => 'SyncException(${code.name})';
}
