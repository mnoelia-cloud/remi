// Mide Argon2id con los parámetros de Remi en la VM de Dart (sin `assert`).
// No es una prueba (no termina en _test). Úsalo con la PC tranquila:
//
//   & .\tool\flutter.ps1 dart run test/security/argon2_bench.dart
//
// Meta del plan: entre 0,3 y 1 s. Si pasa de 1 s, baja `iterations` en
// KdfParams.standard (las llaves ya guardadas conservan sus parámetros).
import 'dart:io';

import 'package:remi/security/key_crypto.dart';

Future<void> main() async {
  const kdf = KdfParams.standard;
  final wrapper = KeyWrapper();
  final key = newDatabaseKey();
  final wrapped = await wrapper.wrap(
      key: key, secret: '482913', kind: WrapKind.pin, kdf: kdf);
  final times = <int>[];
  for (var i = 0; i < 6; i++) {
    final sw = Stopwatch()..start();
    await wrapper.unwrap(wrapped: wrapped, secret: '482913');
    sw.stop();
    if (i > 0) times.add(sw.elapsedMilliseconds); // la primera calienta
  }
  times.sort();
  stdout.writeln('$kdf: mediana ${times[times.length ~/ 2]} ms '
      '(mín ${times.first}, máx ${times.last}) en ${times.length} corridas');
}
