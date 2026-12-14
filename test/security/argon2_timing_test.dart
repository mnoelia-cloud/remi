// Mide los parámetros reales de Argon2id en la máquina donde corren las
// pruebas. En la PC de Remi la medición con la VM de Dart (sin `assert`) dio
// ~530 ms; aquí corre en modo depuración, así que el límite es holgado.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/key_crypto.dart';

void main() {
  test('Argon2id estándar (64 MiB, t=3, p=4): envolver y abrir', () async {
    final wrapper = KeyWrapper();
    final key = newDatabaseKey();
    final w = await wrapper.wrap(
        key: key, secret: '482913', kind: WrapKind.pin, kdf: KdfParams.standard);
    final times = <int>[];
    for (var i = 0; i < 3; i++) {
      final sw = Stopwatch()..start();
      final back = await wrapper.unwrap(wrapped: w, secret: '482913');
      sw.stop();
      expect(back, equals(key));
      times.add(sw.elapsedMilliseconds);
    }
    times.sort();
    // Solo tiempos: nada sensible.
    // ignore: avoid_print
    print('Argon2id ${KdfParams.standard}: ${times.join(' / ')} ms');
    expect(times[1], lessThan(5000));
  }, timeout: const Timeout(Duration(minutes: 2)));
}
