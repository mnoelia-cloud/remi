// El corazón de la seguridad de Remi: crea la llave, la abre con PIN, huella o
// código de recuperación, y cuenta los fallos.
//
// Dónde vive cada cosa:
// - Almacenamiento seguro (DPAPI en la PC, Keystore en Android):
//   `remi.sec.vault` = clave de la base envuelta con el PIN y con el código.
//   `remi.sec.throttle` = fallos seguidos y hora del último.
//   `remi.sec.dbkey` = SOLO en Android, la clave para abrir con huella.
// - Archivo `remi_recovery.json` (carpeta de soporte de la app): solo la copia
//   envuelta con el código de recuperación, por si el almacenamiento seguro se
//   pierde.
//
// La clave de la base nunca se escribe sin envolver en la PC, ni el PIN ni el
// código en ningún lado.
import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'backup_store.dart';
import 'biometrics.dart';
import 'key_crypto.dart';
import 'key_vault.dart';
import 'pin_policy.dart';
import 'pin_throttle.dart';
import 'platform.dart';
import 'recovery_code.dart';
import 'secure_store.dart';

enum SecurityStatus {
  /// Primera vez: hay que crear el PIN.
  notSetUp,

  /// Hay llave: pedir PIN (o huella en Android).
  locked,

  /// Se perdió o dañó el almacenamiento seguro, pero hay respaldo: pedir el
  /// código de recuperación y un PIN nuevo.
  needsRecovery,
}

/// Resultado de un intento de desbloqueo.
sealed class UnlockResult {
  const UnlockResult();
}

/// Abierto: aquí está la clave de la base (32 bytes).
final class Unlocked extends UnlockResult {
  const Unlocked(this.key);

  final Uint8List key;
}

/// PIN incorrecto.
final class WrongPin extends UnlockResult {
  const WrongPin({
    required this.failures,
    required this.attemptsBeforeWait,
    required this.wait,
  });

  /// Fallos seguidos (incluido este).
  final int failures;

  /// Intentos que quedan antes de tener que esperar.
  final int attemptsBeforeWait;

  /// Espera obligatoria desde ahora (cero si no hay).
  final Duration wait;
}

/// Hay que esperar; el PIN ni siquiera se comprobó.
final class LockedOut extends UnlockResult {
  const LockedOut(this.remaining);

  final Duration remaining;
}

/// La huella o el rostro no abrió.
final class BiometricNotPassed extends UnlockResult {
  const BiometricNotPassed(this.outcome);

  final BiometricOutcome outcome;
}

/// El almacenamiento seguro tiene la llave dañada y no hay respaldo.
class VaultDamagedException implements Exception {
  const VaultDamagedException();

  @override
  String toString() => 'VaultDamagedException';
}

/// Configuración inicial a medio hacer: todo está en memoria hasta que la
/// persona confirma que anotó el código ([SecurityService.commitSetup]).
class PendingSetup {
  PendingSetup._(this._key, this._code, this._vault);

  final Uint8List _key;
  final String _code;
  final KeyVault _vault;
  bool _used = false;

  /// El código para mostrar UNA vez, en grupos (`ABCD-EFGH-…`).
  String get recoveryCode => RecoveryCode.format(_code);

  /// ¿Lo que escribió la persona es el código? (tiempo constante)
  bool matchesRecoveryCode(String typed) => RecoveryCode.matches(typed, _code);

  /// Se abandonó la configuración: borra la clave de la memoria (ceros).
  /// Después ya no se puede guardar.
  void discard() {
    _used = true;
    wipe(_key);
  }
}

class SecurityService {
  SecurityService({
    required SecureStore store,
    required this._backup,
    required this.platform,
    this._biometrics = const NoBiometrics(),
    DateTime Function()? clock,
    this.kdf = KdfParams.standard,
    ThrottlePolicy throttlePolicy = const ThrottlePolicy(),
    Random? random,
  })  : _store = store,
        clock = clock ?? DateTime.now,
        _random = random ?? Random.secure(),
        _wrapper = KeyWrapper(random: random) {
    throttle = PinThrottle(store: store, clock: this.clock, policy: throttlePolicy);
  }

  /// Con las piezas reales del dispositivo en que corre la app.
  factory SecurityService.forThisDevice({DateTime Function()? clock}) {
    final platform = SecurityPlatform.current();
    return SecurityService(
      store: const FlutterSecureStore(),
      backup: FileBackupStore.inAppSupportDir(),
      platform: platform,
      biometrics: platform.allowsBiometrics
          ? LocalAuthBiometrics()
          : const NoBiometrics(),
      clock: clock,
    );
  }

  static const vaultKey = 'remi.sec.vault';
  static const dbKeyKey = 'remi.sec.dbkey';

  final SecurityPlatform platform;
  final DateTime Function() clock;
  final KdfParams kdf;
  late final PinThrottle throttle;

  final SecureStore _store;
  final BackupStore _backup;
  final BiometricAuth _biometrics;
  final Random _random;
  final KeyWrapper _wrapper;

  Future<void> _last = Future.value();

  /// Una operación a la vez (evita dos desbloqueos cruzados).
  Future<T> _serial<T>(Future<T> Function() action) {
    final next = _last.then((_) => action());
    _last = next.then<void>((_) {}, onError: (_) {});
    return next;
  }

  // ---------------------------------------------------------------- estado

  Future<SecurityStatus> status() => _serial(() async {
        final raw = await _store.read(vaultKey);
        if (raw != null) {
          try {
            KeyVault.decode(raw);
            return SecurityStatus.locked;
          } on FormatException {
            if (await _readBackup() != null) return SecurityStatus.needsRecovery;
            throw const VaultDamagedException();
          }
        }
        if (await _readBackup() != null) return SecurityStatus.needsRecovery;
        return SecurityStatus.notSetUp;
      });

  /// Cuánto falta para poder probar el PIN (cero si ya se puede).
  Future<Duration> lockoutRemaining() => throttle.remaining();

  /// ¿Se puede ofrecer el botón de huella/rostro?
  Future<bool> biometricsReady() async {
    if (!platform.allowsBiometrics) return false;
    if (!await _store.contains(dbKeyKey)) return false;
    return _biometrics.isAvailable();
  }

  // ------------------------------------------------- configuración inicial

  /// Valida el PIN, crea la clave de la base y el código de recuperación, y
  /// envuelve la clave con los dos. No guarda nada todavía.
  ///
  /// Lanza [PinRejectedException] si el PIN no cumple las reglas.
  Future<PendingSetup> prepareSetup(String pin) async {
    PinPolicy.check(pin);
    final key = newDatabaseKey(_random);
    final code = RecoveryCode.generate(_random);
    final pinWrap = await _wrapper.wrap(
        key: key, secret: pin, kind: WrapKind.pin, kdf: kdf);
    final recWrap = await _wrapper.wrap(
        key: key, secret: code, kind: WrapKind.recovery, kdf: kdf);
    return PendingSetup._(key, code, KeyVault(pin: pinWrap, recovery: recWrap));
  }

  /// Guarda la llave (después de que la persona confirmó el código) y
  /// devuelve la clave de la base. Falla si ya había una llave.
  Future<Uint8List> commitSetup(PendingSetup pending) => _serial(() async {
        if (pending._used) throw StateError('configuración ya usada');
        // Copia propia antes de esperar nada: si la pantalla se cierra a mitad
        // y llama a discard(), aquí no se guardan ceros.
        final key = Uint8List.fromList(pending._key);
        try {
          if (await _store.contains(vaultKey)) {
            throw StateError('Remi ya tiene una llave');
          }
          // Primero el respaldo: si la app se cierra entre las dos escrituras,
          // el código de recuperación (ya confirmado) sigue sirviendo.
          await _backup.write(RecoveryBackup(pending._vault.recovery).encode());
          await _store.write(vaultKey, pending._vault.encode());
          await throttle.reset();
          if (platform.keepsKeyInKeystore) {
            await _store.write(dbKeyKey, base64Encode(key));
          }
        } catch (_) {
          wipe(key);
          rethrow;
        }
        pending._used = true;
        wipe(pending._key);
        return key;
      });

  // ------------------------------------------------------------ desbloqueo

  /// Comprueba el PIN (con espera creciente tras fallos).
  ///
  /// Escrituras (en Windows cada una reescribe el archivo DPAPI entero):
  /// - Sin fallos guardados, abrir con el PIN correcto no escribe nada. Si
  ///   el PIN es incorrecto, el fallo se anota apenas termina la comprobación,
  ///   antes de avisar en pantalla.
  /// - Con fallos guardados, el intento se anota ANTES de comprobar (así
  ///   cerrar la app a mitad no lo borra) y se limpia si acierta.
  ///
  /// Cerrar la app a mitad de la primera comprobación no sirve para probar
  /// PINs sin dejar rastro: hasta que termina no se sabe si acertó, y en
  /// cuanto queda un fallo anotado, los intentos siguientes son de la segunda
  /// forma hasta que alguien abra con el PIN correcto.
  Future<UnlockResult> unlockWithPin(String pin) => _serial(() async {
        final vault = await _readVault();
        if (vault == null) throw StateError('Remi no tiene llave');
        final wait = await throttle.remaining();
        if (wait > Duration.zero) return LockedOut(wait);

        final before = await throttle.failures();
        final recordFirst = before > 0;
        var failures = before;
        if (recordFirst) failures = await throttle.recordAttempt();

        final key = await _wrapper.unwrap(wrapped: vault.pin, secret: pin);
        if (key == null) {
          if (!recordFirst) failures = await throttle.recordAttempt();
          return WrongPin(
            failures: failures,
            attemptsBeforeWait: throttle.policy.attemptsBeforeWait(failures),
            wait: throttle.policy.delayAfter(failures),
          );
        }
        if (recordFirst) await throttle.reset();
        await _ensureKeystoreCopy(key);
        return Unlocked(key);
      });

  /// Huella o rostro (solo Android). En la PC devuelve
  /// [BiometricNotPassed] sin llamar a nada.
  Future<UnlockResult> unlockWithBiometrics({
    String reason = 'Desbloquea Remi',
  }) =>
      _serial(() async {
        if (!platform.allowsBiometrics) {
          return const BiometricNotPassed(BiometricOutcome.unavailable);
        }
        if (!await _store.contains(dbKeyKey)) {
          return const BiometricNotPassed(BiometricOutcome.unavailable);
        }
        final outcome = await _biometrics.authenticate(reason);
        if (outcome != BiometricOutcome.success) {
          return BiometricNotPassed(outcome);
        }
        final raw = await _store.read(dbKeyKey);
        final key = raw == null ? null : _decodeKey(raw);
        if (key == null) {
          return const BiometricNotPassed(BiometricOutcome.unavailable);
        }
        await throttle.reset();
        return Unlocked(key);
      });

  // ------------------------------------------------------------ recuperación

  /// Abre la llave con el código de recuperación y pone [newPin]. Devuelve la
  /// clave de la base, o `null` si el código no es el correcto.
  ///
  /// Lanza [PinRejectedException] si [newPin] no cumple las reglas.
  Future<Uint8List?> recover(String code, String newPin) => _serial(() async {
        PinPolicy.check(newPin);
        final normalized = RecoveryCode.normalize(code);
        if (normalized == null) return null;

        WrappedKey? rec;
        try {
          rec = (await _readVault())?.recovery;
        } on FormatException {
          rec = null; // dañado: se usa el respaldo
        }
        rec ??= (await _readBackup())?.recovery;
        if (rec == null) throw StateError('no hay copia de recuperación');

        final key = await _wrapper.unwrap(wrapped: rec, secret: normalized);
        if (key == null) return null;

        final pinWrap = await _wrapper.wrap(
            key: key, secret: newPin, kind: WrapKind.pin, kdf: kdf);
        // El respaldo solo se reescribe si falta, está dañado o cambió.
        final backup = RecoveryBackup(rec).encode();
        if (await _readBackupRaw() != backup) await _backup.write(backup);
        await _store.write(vaultKey, KeyVault(pin: pinWrap, recovery: rec).encode());
        await throttle.reset();
        await _ensureKeystoreCopy(key);
        return key;
      });

  /// Cambia el PIN sabiendo el actual. Cuenta como intento de PIN.
  Future<UnlockResult> changePin(String oldPin, String newPin) =>
      _serial(() async {
        PinPolicy.check(newPin);
        final vault = await _readVault();
        if (vault == null) throw StateError('Remi no tiene llave');
        final wait = await throttle.remaining();
        if (wait > Duration.zero) return LockedOut(wait);
        final failures = await throttle.recordAttempt();
        final key = await _wrapper.unwrap(wrapped: vault.pin, secret: oldPin);
        if (key == null) {
          return WrongPin(
            failures: failures,
            attemptsBeforeWait: throttle.policy.attemptsBeforeWait(failures),
            wait: throttle.policy.delayAfter(failures),
          );
        }
        final pinWrap = await _wrapper.wrap(
            key: key, secret: newPin, kind: WrapKind.pin, kdf: kdf);
        await _store.write(vaultKey, vault.withPin(pinWrap).encode());
        await throttle.reset();
        return Unlocked(key);
      });

  // ---------------------------------------------------------------- ayudas

  Future<KeyVault?> _readVault() async {
    final raw = await _store.read(vaultKey);
    return raw == null ? null : KeyVault.decode(raw);
  }

  Future<String?> _readBackupRaw() async {
    try {
      return await _backup.read();
    } catch (_) {
      return null; // ilegible: se vuelve a escribir
    }
  }

  Future<RecoveryBackup?> _readBackup() async {
    try {
      final raw = await _backup.read();
      return raw == null ? null : RecoveryBackup.decode(raw);
    } on FormatException {
      return null;
    }
  }

  /// En Android deja la clave en el Keystore para la huella (si faltaba).
  Future<void> _ensureKeystoreCopy(Uint8List key) async {
    if (!platform.keepsKeyInKeystore) return;
    final raw = await _store.read(dbKeyKey);
    final current = raw == null ? null : _decodeKey(raw);
    if (current == null || !sameSecret(base64Encode(current), base64Encode(key))) {
      await _store.write(dbKeyKey, base64Encode(key));
    }
    wipe(current);
  }

  static Uint8List? _decodeKey(String raw) {
    try {
      final b = base64Decode(raw);
      return b.length == dbKeyLength ? b : null;
    } on FormatException {
      return null;
    }
  }
}
