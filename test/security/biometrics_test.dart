import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth_android/local_auth_android.dart';
import 'package:local_auth_platform_interface/local_auth_platform_interface.dart';
import 'package:remi/security/biometrics.dart';

/// Plataforma falsa: guarda lo que se le pide y responde lo indicado.
class _FakePlatform extends LocalAuthPlatform {
  bool supported = true;
  List<BiometricType> enrolled = [BiometricType.fingerprint];
  Object? error;
  bool result = true;

  String? reason;
  List<AuthMessages>? messages;
  AuthenticationOptions? options;

  @override
  Future<bool> authenticate({
    required String localizedReason,
    required Iterable<AuthMessages> authMessages,
    AuthenticationOptions options = const AuthenticationOptions(),
  }) async {
    reason = localizedReason;
    messages = authMessages.toList();
    this.options = options;
    if (error != null) throw error!;
    return result;
  }

  @override
  Future<bool> isDeviceSupported() async => supported;

  @override
  Future<List<BiometricType>> getEnrolledBiometrics() async => enrolled;
}

void main() {
  late _FakePlatform platform;
  late LocalAuthBiometrics bio;

  setUp(() {
    platform = _FakePlatform();
    bio = LocalAuthBiometrics(platform);
  });

  test('pide solo huella o rostro, con textos en español', () async {
    expect(await bio.authenticate('Desbloquea Remi'), BiometricOutcome.success);
    expect(platform.reason, 'Desbloquea Remi');
    expect(platform.options!.biometricOnly, isTrue,
        reason: 'el "o PIN" es el PIN de Remi, no el del celular');
    expect(platform.options!.stickyAuth, isFalse);
    final android = platform.messages!.whereType<AndroidAuthMessages>().single;
    expect(android.signInTitle, 'Desbloquea Remi');
    expect(android.cancelButton, 'Cancelar');
    expect(android.signInHint, isNotNull);
  });

  test('isAvailable exige soporte y algo registrado', () async {
    expect(await bio.isAvailable(), isTrue);
    platform.enrolled = [];
    expect(await bio.isAvailable(), isFalse);
    platform
      ..enrolled = [BiometricType.face]
      ..supported = false;
    expect(await bio.isAvailable(), isFalse);
  });

  test('traduce los errores de la plataforma', () async {
    Future<BiometricOutcome> withError(LocalAuthExceptionCode code) {
      platform.error = LocalAuthException(code: code);
      return bio.authenticate('Desbloquea Remi');
    }

    expect(await withError(LocalAuthExceptionCode.userCanceled),
        BiometricOutcome.canceled);
    expect(await withError(LocalAuthExceptionCode.systemCanceled),
        BiometricOutcome.canceled);
    expect(await withError(LocalAuthExceptionCode.biometricLockout),
        BiometricOutcome.lockedOut);
    expect(await withError(LocalAuthExceptionCode.temporaryLockout),
        BiometricOutcome.lockedOut);
    expect(await withError(LocalAuthExceptionCode.noBiometricsEnrolled),
        BiometricOutcome.unavailable);
    expect(await withError(LocalAuthExceptionCode.uiUnavailable),
        BiometricOutcome.unavailable);
    expect(await withError(LocalAuthExceptionCode.unknownError),
        BiometricOutcome.failed);

    platform.error = StateError('otro');
    expect(await bio.authenticate('Desbloquea Remi'), BiometricOutcome.failed);

    platform
      ..error = null
      ..result = false;
    expect(await bio.authenticate('Desbloquea Remi'), BiometricOutcome.failed);
  });
}
