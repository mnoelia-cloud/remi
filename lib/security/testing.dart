// Piezas falsas para pruebas (de security y de quien una las piezas).
// No se usan en la app.
import 'biometrics.dart';
import 'backup_store.dart';
import 'key_crypto.dart';
import 'platform.dart';
import 'secure_store.dart';
import 'security_service.dart';

export 'backup_store.dart' show MemoryBackupStore;
export 'secure_store.dart' show MemorySecureStore;

/// Huella/rostro de mentira: devuelve [nextOutcome] y cuenta las llamadas.
class FakeBiometrics implements BiometricAuth {
  FakeBiometrics({
    this.available = true,
    this.nextOutcome = BiometricOutcome.success,
  });

  bool available;
  BiometricOutcome nextOutcome;
  int calls = 0;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<BiometricOutcome> authenticate(String reason) async {
    calls++;
    return nextOutcome;
  }
}

/// Reloj que solo avanza cuando se le pide.
class FakeClock {
  FakeClock([DateTime? start])
      : now = start ?? DateTime.utc(2026, 12, 12, 20);

  DateTime now;

  DateTime call() => now;

  void advance(Duration d) => now = now.add(d);
}

/// Servicio con almacenamiento en memoria y Argon2id rápido (solo pruebas).
SecurityService testSecurityService({
  SecurityPlatform platform = SecurityPlatform.windows,
  SecureStore? store,
  BackupStore? backup,
  BiometricAuth? biometrics,
  DateTime Function()? clock,
}) =>
    SecurityService(
      store: store ?? MemorySecureStore(),
      backup: backup ?? MemoryBackupStore(),
      platform: platform,
      biometrics: biometrics ?? const NoBiometrics(),
      clock: clock,
      kdf: KdfParams.testOnly,
    );
