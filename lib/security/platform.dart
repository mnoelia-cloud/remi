// Qué reglas de seguridad aplican en cada dispositivo.
import 'package:flutter/foundation.dart';

enum SecurityPlatform {
  /// S25: huella/rostro o PIN; la clave también vive en el Keystore.
  android,

  /// PC: solo PIN; la clave solo existe envuelta.
  windows,

  /// Otros (desarrollo): igual que la PC.
  other;

  static SecurityPlatform current() {
    if (kIsWeb) return other;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => android,
      TargetPlatform.windows => windows,
      _ => other,
    };
  }

  /// Solo Android usa huella o rostro.
  bool get allowsBiometrics => this == android;

  /// Solo Android guarda la clave de la base (sin envolver con el PIN) en el
  /// almacenamiento seguro, para abrir con huella. En la PC, nunca.
  bool get keepsKeyInKeystore => this == android;
}
