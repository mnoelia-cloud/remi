// Lo que la interfaz necesita de la sincronización y del respaldo, con tipos
// propios y simples: así lib/ui no depende de la red ni de la criptografía.
// El líder escribe los adaptadores que los conectan con SyncService y backup.dart.
//
// Reglas para quien implemente:
// - Los textos de error de las excepciones van en español y NUNCA llevan datos
//   de la persona (títulos, montos, claves, direcciones).
// - La interfaz no registra nada de lo que pasa por aquí.
import 'package:flutter/foundation.dart' show Listenable;

/// Error que se le puede mostrar tal cual a la persona.
class UserMessageException implements Exception {
  const UserMessageException(this.message);

  /// Texto en español, sin datos sensibles.
  final String message;

  @override
  String toString() => 'UserMessageException';
}

/// Falla de la sincronización o del emparejamiento.
class SyncUiException extends UserMessageException {
  const SyncUiException(super.message);
}

/// Falla al crear o restaurar un respaldo (contraseña mala, archivo alterado…).
class BackupUiException extends UserMessageException {
  const BackupUiException(super.message);
}

/// Dispositivo emparejado.
class SyncDevice {
  const SyncDevice({required this.id, required this.name, required this.platform, this.lastSync});

  final String id;
  final String name;

  /// "Windows", "Android"…
  final String platform;

  /// Null = todavía no se sincronizaron.
  final DateTime? lastSync;
}

/// Resultado de la última sincronización.
class SyncOutcome {
  const SyncOutcome({required this.sent, required this.received, required this.at, this.pendingPhotos = 0});

  /// Fotos que no entraron esta vez: viajan al volver a sincronizar.
  final int pendingPhotos;

  /// Cambios que aplicaron los otros dispositivos.
  final int sent;

  /// Cambios que se aplicaron aquí.
  final int received;
  final DateTime at;
}

/// Lo que se muestra en Ajustes.
class SyncState {
  const SyncState({
    this.listening = false,
    this.pairing = false,
    this.syncing = false,
    this.lastResult,
    this.lastError,
    this.devices = const [],
  });

  /// "Aceptar sincronización" está activo (solo PC).
  final bool listening;

  /// Hay un emparejamiento en curso.
  final bool pairing;
  final bool syncing;
  final SyncOutcome? lastResult;

  /// Último error en español (se borra al siguiente éxito).
  final String? lastError;
  final List<SyncDevice> devices;
}

/// Pide confirmar el código de 4 dígitos: true = coincide, false = no coincide.
typedef PairingConfirm = Future<bool> Function(String code);

/// Emparejamiento abierto en la PC: el contenido del QR y cuándo vence.
class PairingInvite {
  const PairingInvite({required this.qr, required this.expiresAt, required this.result});

  /// Texto que se dibuja como QR.
  final String qr;
  final DateTime expiresAt;

  /// Termina con el dispositivo emparejado, o con un [SyncUiException] (se
  /// canceló, no coincidió el código, venció…).
  final Future<SyncDevice> result;
}

abstract interface class SyncController implements Listenable {
  SyncState get state;

  /// true en la PC: puede aceptar conexiones y mostrar el QR. false en el
  /// celular: escanea el QR de la PC.
  bool get isHost;

  /// Sincroniza con los dispositivos emparejados. No lanza: el resultado o el
  /// error quedan en [state].
  Future<void> syncNow();

  /// "Aceptar sincronización" (solo PC).
  Future<void> setListening(bool on);

  /// PC: abre el emparejamiento. [confirm] se llama cuando el otro lado ya se
  /// conectó y hay código para comparar.
  Future<PairingInvite> startPairing({required PairingConfirm confirm});

  /// PC: cierra el emparejamiento abierto (también si venció).
  Future<void> cancelPairing();

  /// Celular: se empareja con lo que leyó el escáner. Lanza [SyncUiException]
  /// si el QR no es válido o venció.
  Future<SyncDevice> pairWith(String qr, {required PairingConfirm confirm});

  /// Quita el dispositivo de este lado.
  Future<void> unpair(String id);
}

/// Lo que dijo el respaldo al restaurarse.
class RestoreSummary {
  const RestoreSummary({required this.rows, required this.applied});

  /// Elementos que traía el archivo.
  final int rows;

  /// Los que cambiaron algo aquí (el resto ya estaba igual o más nuevo).
  final int applied;
}

abstract interface class BackupController {
  /// Crea el respaldo cifrado con [password] (mínimo 10 caracteres) y devuelve
  /// los bytes del archivo. Lanza [BackupUiException] si falla.
  Future<List<int>> create(String password);

  /// Fusiona el respaldo con lo que hay aquí; nunca pisa lo más nuevo. Lanza
  /// [BackupUiException] si la contraseña no es la correcta o el archivo está
  /// alterado; en ese caso no se toca nada.
  Future<RestoreSummary> restore(List<int> bytes, String password);
}

/// Mínimo de caracteres de la contraseña del respaldo.
const int kMinBackupPassword = 10;
