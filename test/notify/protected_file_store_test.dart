// Archivo propio de los avisos en Windows: escritura de una sola vez, dañado
// = vacío, y DPAPI de verdad (solo en Windows; no cambia nada del sistema).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/protected_file_store.dart';
import 'package:remi/notify/win32_native.dart';

/// "Cifra" invirtiendo los bytes: alcanza para probar el archivo sin DPAPI.
class _FlipProtector implements DataProtector {
  int protects = 0;

  @override
  Uint8List protect(Uint8List plain) {
    protects++;
    return Uint8List.fromList([0x52, ...plain.map((b) => b ^ 0xFF)]);
  }

  @override
  Uint8List? unprotect(Uint8List sealed) {
    if (sealed.isEmpty || sealed[0] != 0x52) return null;
    return Uint8List.fromList(sealed.skip(1).map((b) => b ^ 0xFF).toList());
  }
}

void main() {
  late Directory dir;
  late String path;
  late _FlipProtector protector;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('remi_avisos_prueba_');
    path = '${dir.path}${Platform.pathSeparator}${ProtectedFileStore.fileName}';
    protector = _FlipProtector();
  });

  tearDown(() async {
    if (await dir.exists()) await dir.delete(recursive: true);
  });

  ProtectedFileStore open() => ProtectedFileStore(path: () async => path, protector: protector);

  test('guarda, borra y sobrevive a reabrir', () async {
    final store = open();
    expect(await store.read('a'), isNull);
    await store.write('a', '1');
    await store.write('b', 'dos');
    await store.delete('a');
    final reopened = open();
    expect(await reopened.read('a'), isNull);
    expect(await reopened.read('b'), 'dos');
    expect(File('$path.tmp').existsSync(), isFalse, reason: 'el temporal se renombró');
  });

  test('no reescribe si el valor no cambió', () async {
    final store = open();
    await store.write('a', '1');
    final before = protector.protects;
    await store.write('a', '1');
    await store.delete('no-estaba');
    expect(protector.protects, before);
  });

  test('escrituras simultáneas no se pisan', () async {
    final store = open();
    await Future.wait([for (var i = 0; i < 30; i++) store.write('k$i', '$i')]);
    final reopened = open();
    for (var i = 0; i < 30; i++) {
      expect(await reopened.read('k$i'), '$i');
    }
  });

  test('dañado o ilegible: empieza vacío y lo reemplaza al escribir', () async {
    await File(path).writeAsBytes([1, 2, 3]);
    final store = open();
    expect(await store.read('a'), isNull);
    await store.write('a', '1');
    expect(await open().read('a'), '1');

    // Se descifra pero no es JSON.
    await File(path).writeAsBytes(protector.protect(Uint8List.fromList(utf8.encode('{roto'))));
    expect(await open().read('a'), isNull);
  });

  test('si no se puede escribir, lo de memoria no cambia', () async {
    final store = ProtectedFileStore(
      path: () async => path,
      protector: protector,
      replace: (from, to) async => throw const FileSystemException('sin disco'),
    );
    await expectLater(store.write('a', '1'), throwsA(isA<FileSystemException>()));
    expect(await store.read('a'), isNull);
  });

  group('DPAPI de verdad', () {
    final skip = Platform.isWindows ? false : 'Solo en Windows';

    test('ida y vuelta; el archivo no tiene el texto', () async {
      final store = ProtectedFileStore(path: () async => path);
      await store.write('remi.notify.avisos', 'texto-que-no-debe-verse');
      final raw = await File(path).readAsBytes();
      expect(latin1.decode(raw, allowInvalid: true), isNot(contains('texto-que-no-debe-verse')));
      final reopened = ProtectedFileStore(path: () async => path);
      expect(await reopened.read('remi.notify.avisos'), 'texto-que-no-debe-verse');
    }, skip: skip);

    test('otra entropía, datos ajenos o vacíos: no se descifra', () {
      final data = Uint8List.fromList(utf8.encode('hola'));
      final sealed = dpapiProtect(data, entropy: Uint8List.fromList([1, 2, 3]));
      expect(dpapiUnprotect(sealed, entropy: Uint8List.fromList([1, 2, 3])), data);
      expect(dpapiUnprotect(sealed, entropy: Uint8List.fromList([9])), isNull);
      expect(dpapiUnprotect(Uint8List.fromList([1, 2, 3, 4])), isNull);
      expect(dpapiUnprotect(Uint8List(0)), isNull);
    }, skip: skip);

    test('reemplazar un archivo de una sola vez', () async {
      final from = File('${dir.path}${Platform.pathSeparator}nuevo');
      final to = File('${dir.path}${Platform.pathSeparator}viejo');
      await from.writeAsString('nuevo');
      await to.writeAsString('viejo');
      expect(replaceFileAtomically(from.path, to.path), isTrue);
      expect(await to.readAsString(), 'nuevo');
      expect(from.existsSync(), isFalse);
      expect(replaceFileAtomically(from.path, to.path), isFalse);
    }, skip: skip);
  });
}
