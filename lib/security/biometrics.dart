// Huella o rostro (solo Android) detrás de una interfaz pequeña.
// En la PC nunca se usa: Remi se abre solo con PIN (sin Windows Hello).
//
// Se usa directamente la implementación de Android (`local_auth_android`) a
// través de la interfaz de plataforma, sin el paquete `local_auth`, para que
// `local_auth_windows` (Windows Hello) no entre en la compilación de la PC.
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';

enum BiometricOutcome {
  /// La persona se identificó.
  success,

  /// Canceló, o el sistema canceló (por ejemplo, la app pasó a segundo plano).
  canceled,

  /// No se reconoció.
  failed,

  /// Demasiados intentos: el sistema la bloqueó por un rato.
  lockedOut,

  /// No hay huella/rostro configurado o no hay sensor.
  unavailable,
}

abstract interface class BiometricAuth {
  /// ¿Hay huella o rostro registrado y se puede usar?
  Future<bool> isAvailable();

  /// Pide la huella o el rostro (sin caer al PIN del celular).
  Future<BiometricOutcome> authenticate(String reason);
}

/// Para la PC y para plataformas sin biometría.
class NoBiometrics implements BiometricAuth {
  const NoBiometrics();

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<BiometricOutcome> authenticate(String reason) async =>
      BiometricOutcome.unavailable;
}

/// Implementación real para Android con `local_auth_android`.
///
/// Solo huella/rostro (`biometricOnly`). El "o PIN" es el PIN de Remi, no el
/// del celular; así, quien conozca el PIN del celular no abre Remi.
///
/// Solo debe llamarse en Android: en otras plataformas la instancia de
/// [LocalAuthPlatform] no tiene implementación nativa.
class LocalAuthBiometrics implements BiometricAuth {
  /// [platform] es para pruebas; por defecto, [LocalAuthPlatform.instance]
  /// (en Android lo registra `local_auth_android`).
  LocalAuthBiometrics([LocalAuthPlatform? platform]) : _platform = platform;

  final LocalAuthPlatform? _platform;

  LocalAuthPlatform get _auth => _platform ?? LocalAuthPlatform.instance;

  /// Textos del cuadro de Android.
  static const messages = AndroidAuthMessages(
    signInTitle: 'Desbloquea Remi',
    signInHint: 'Usa tu huella o tu rostro',
    cancelButton: 'Cancelar',
  );

  static const options = AuthenticationOptions(
    biometricOnly: true,
    // Si la app pasa a segundo plano se cancela; al volver se pide de nuevo.
    stickyAuth: false,
    sensitiveTransaction: true,
    // Opción antigua; las versiones actuales la ignoran.
    useErrorDialogs: false,
  );

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.isDeviceSupported()) return false;
      final enrolled = await _auth.getEnrolledBiometrics();
      return enrolled.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<BiometricOutcome> authenticate(String reason) async {
    try {
      final ok = await _auth.authenticate(
        localizedReason: reason,
        authMessages: const [messages],
        options: options,
      );
      return ok ? BiometricOutcome.success : BiometricOutcome.failed;
    } on LocalAuthException catch (e) {
      return outcomeFor(e.code);
    } catch (_) {
      return BiometricOutcome.failed;
    }
  }

  /// Traduce los errores de la plataforma a un resultado para la pantalla.
  static BiometricOutcome outcomeFor(LocalAuthExceptionCode code) =>
      switch (code) {
        LocalAuthExceptionCode.userCanceled ||
        LocalAuthExceptionCode.systemCanceled ||
        LocalAuthExceptionCode.timeout ||
        LocalAuthExceptionCode.userRequestedFallback ||
        LocalAuthExceptionCode.authInProgress =>
          BiometricOutcome.canceled,
        LocalAuthExceptionCode.temporaryLockout ||
        LocalAuthExceptionCode.biometricLockout =>
          BiometricOutcome.lockedOut,
        LocalAuthExceptionCode.noBiometricsEnrolled ||
        LocalAuthExceptionCode.noBiometricHardware ||
        LocalAuthExceptionCode.biometricHardwareTemporarilyUnavailable ||
        LocalAuthExceptionCode.noCredentialsSet ||
        LocalAuthExceptionCode.uiUnavailable =>
          BiometricOutcome.unavailable,
        LocalAuthExceptionCode.deviceError ||
        LocalAuthExceptionCode.unknownError =>
          BiometricOutcome.failed,
      };
}
