// Envuelve y abre la clave con los parámetros reales de Argon2id
// (KdfParams.standard) y mide cuánto tarda en esta máquina. En la PC de Remi la
// medición con la VM de Dart (sin `assert`) dio ~530 ms.
//
// El límite de tiempo solo se exige al pedirlo, con la prueba sola:
//   $env:REMI_TIMING = '1'; & .\tool\flutter.ps1 test test/security/argon2_timing_test.dart
// Dentro de la suite completa compite por CPU y memoria con las demás pruebas
// y los tiempos no dicen nada; ahí solo se comprueba que envolver y abrir con
// los parámetros reales funcione.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/key_crypto.dart';

void main() {
  final measure = Platform.environment['REMI_TIMING'] == '1';

  test('Argon2id estándar (64 MiB, t=3, p=4): envolver y abrir', () async {
    final wrapper = KeyWrapper();
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: KdfParams.standard);
    final times = <int>[];
    for (var i = 0; i < (measure ? 3 : 1); i++) {
      final sw = Stopwatch()..start();
      final back = await wrapper.unwrap(wrapped: w, secret: '482913');
      sw.stop();
      expect(back, equals(key));
      times.add(sw.elapsedMilliseconds);
    }
    if (!measure) return;
    times.sort();
    // Solo tiempos: nada sensible.
    // ignore: avoid_print
    print('Argon2id ${KdfParams.standard}: ${times.join(' / ')} ms');
    expect(times[1], lessThan(5000));
  }, timeout: const Timeout(Duration(minutes: 10)));
}
