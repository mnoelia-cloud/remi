import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/security/key_crypto.dart' show KdfParams;
import 'package:remi/data/sync_store.dart';
import 'package:remi/sync/backup.dart';

import '../data/repository_contract.dart' show draft;
import '../data/sync_contract.dart' show dump;

const _pw = 'una contraseña larga';

Matcher hasBackupCode(BackupErrorCode c) =>
    throwsA(isA<BackupException>().having((e) => e.code, 'code', c));

Future<RestoreReport> restore(SyncStore s, List<int> b, String pw, {KdfParams kdf = KdfParams.testOnly}) =>
    restoreBackup(s, b, pw, kdf: kdf);

void main() {
  late DateTime clock;
  late InMemoryReminderRepository source;
  final due = DateTime(2026, 12, 25, 9);

  setUp(() async {
    clock = DateTime(2026, 12, 12, 10);
    source = InMemoryReminderRepository(deviceId: 'pc', clock: () => clock);
    await source.save(draft('Llamar al dentista', due));
    await source.save(draft('Pagar internet', due.add(const Duration(days: 3)), type: ReminderType.factura));
  });

  tearDown(() => source.close());

  Future<List<int>> make([String pw = _pw]) =>
      createBackup(source, pw, kdf: KdfParams.testOnly, random: Random(3));

  test('ida y vuelta: restaurar en un dispositivo vacío deja lo mismo', () async {
    final bytes = await make();
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    final report = await restore(target, bytes, _pw);
    expect(report.rows, 2);
    expect(report.applied, 2);
    expect(await dump(target), await dump(source));
    await target.close();
  });

  test('cabecera: magia, versión y parámetros de Argon2id', () async {
    final bytes = Uint8List.fromList(await make());
    expect(ascii.decode(bytes.sublist(0, 8)), 'REMIBAK1');
    expect(bytes[8], 2);
    final bd = ByteData.sublistView(bytes);
    expect(bd.getUint32(9), KdfParams.testOnly.memoryKiB);
    expect(bytes[13], KdfParams.testOnly.iterations);
    expect(bytes[14], KdfParams.testOnly.parallelism);
  });

  test('con los parámetros reales (64 MiB, t=3, p=4) también va y vuelve', () async {
    final bytes = await createBackup(source, _pw);
    final bd = ByteData.sublistView(Uint8List.fromList(bytes));
    expect(bd.getUint32(9), 64 * 1024);
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    expect((await restoreBackup(target, bytes, _pw)).applied, 2);
    await target.close();
  });

  test('el archivo no contiene los textos en claro', () async {
    final bytes = await make();
    final text = latin1.decode(bytes);
    expect(text, isNot(contains('dentista')));
    expect(text, isNot(contains('internet')));
  });

  test('dos respaldos iguales no dan el mismo archivo (sal y nonce nuevos)', () async {
    final a = await createBackup(source, _pw, kdf: KdfParams.testOnly);
    final b = await createBackup(source, _pw, kdf: KdfParams.testOnly);
    expect(a, isNot(b));
  });

  test('contraseña mala: error claro y no se toca nada', () async {
    final bytes = await make();
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    await expectLater(
      restore(target, bytes, 'otra contraseña distinta'),
      hasBackupCode(BackupErrorCode.wrongPasswordOrCorrupt),
    );
    expect(await target.exportAll(), isEmpty);
    await target.close();
  });

  test('contraseña de menos de 10 caracteres: se rechaza al crear y al restaurar', () async {
    await expectLater(createBackup(source, 'corta'), hasBackupCode(BackupErrorCode.passwordTooShort));
    final bytes = await make();
    await expectLater(restore(source, bytes, '123456789'), hasBackupCode(BackupErrorCode.passwordTooShort));
    // Exactamente 10 caracteres sí.
    expect((await createBackup(source, '1234567890', kdf: KdfParams.testOnly)).isNotEmpty, isTrue);
  });

  test('archivo alterado (cabecera, cuerpo o etiqueta): no se restaura nada', () async {
    final bytes = Uint8List.fromList(await make());
    for (final i in [9, 12, 14, 20, 35, 50, bytes.length ~/ 2, bytes.length - 1]) {
      final bad = Uint8List.fromList(bytes)..[i] ^= 0x01;
      final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
      await expectLater(restore(target, bad, _pw), throwsA(isA<BackupException>()), reason: 'byte $i');
      expect(await target.exportAll(), isEmpty, reason: 'byte $i');
      await target.close();
    }
  });

  test('archivo cortado o que no es un respaldo', () async {
    final bytes = await make();
    await expectLater(restore(source, bytes.sublist(0, 30), _pw), hasBackupCode(BackupErrorCode.notABackup));
    await expectLater(restore(source, utf8.encode('hola ' * 30), _pw), hasBackupCode(BackupErrorCode.notABackup));
    await expectLater(
      restore(source, bytes.sublist(0, bytes.length - 5), _pw),
      hasBackupCode(BackupErrorCode.wrongPasswordOrCorrupt),
    );
  });

  test('parámetros absurdos en la cabecera se rechazan antes de gastar memoria', () async {
    final bytes = Uint8List.fromList(await make());
    ByteData.sublistView(bytes).setUint32(9, 4 * 1024 * 1024); // 4 GiB
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.notABackup));
  });

  test('restaurar FUSIONA: lo más nuevo del dispositivo no se pisa y lo borrado queda borrado', () async {
    final bytes = await make();
    // El respaldo es de hoy; después este dispositivo edita y borra.
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    await restore(target, bytes, _pw);
    clock = clock.add(const Duration(hours: 1));
    final all = await target.watchAll().first;
    final dentist = all.firstWhere((r) => r.title == 'Llamar al dentista');
    final internet = all.firstWhere((r) => r.title == 'Pagar internet');
    await target.save(dentist.copyWith(title: 'Dentista (movido)'));
    await target.delete(internet.id);
    final before = await dump(target);

    final report = await restore(target, bytes, _pw);
    expect(report.applied, 0);
    expect(await dump(target), before);
    final now = await target.watchAll().first;
    expect(now.single.title, 'Dentista (movido)');
    await target.close();
  });

  test('restaurar en un dispositivo con otros datos suma sin borrar', () async {
    final bytes = await make();
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    await target.save(draft('Solo en el celular', due));
    await restore(target, bytes, _pw);
    final titles = [for (final r in await target.watchAll().first) r.title]..sort();
    expect(titles, ['Llamar al dentista', 'Pagar internet', 'Solo en el celular']);
    await target.close();
  });

  test('restaurar dos veces es idempotente', () async {
    final bytes = await make();
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    await restore(target, bytes, _pw);
    final once = await dump(target);
    expect((await restore(target, bytes, _pw)).applied, 0);
    expect(await dump(target), once);
    await target.close();
  });

  test('bomba gzip: contenido descomprimido enorme se rechaza', () async {
    // Se arma un respaldo válido por fuera, con 200 MiB de ceros comprimidos.
    final big = Uint8List(kMaxBackupPlainBytes + 1024)..fillRange(0, kMaxBackupPlainBytes + 1024, 0x20);
    final bytes = await _forge(big);
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.invalidContent));
  });

  test('respaldo de la fase 3/4 (versión 1) se sigue restaurando', () async {
    // Filas como las escribía la versión anterior: sin los campos de la fase 5.
    const newFields = ['doseTimes', 'doseUnits', 'stockWarnDays', 'lentOn'];
    final rows = [
      for (final r in await source.exportAll())
        {
          ...r.toJson(),
          'f': {...r.toJson()['f'] as Map}..removeWhere((k, _) => newFields.contains(k)),
          's': {...r.toJson()['s'] as Map}..removeWhere((k, _) => newFields.contains(k)),
        },
    ];
    final bytes = await _forge(utf8.encode(jsonEncode({'v': 1, 'created': 0, 'rows': rows})), version: 1);
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    final report = await restore(target, bytes, _pw);
    expect((report.rows, report.applied), (2, 2));
    final titles = [for (final r in await target.watchAll().first) r.title]..sort();
    expect(titles, ['Llamar al dentista', 'Pagar internet']);
    await target.close();
  });

  test('versión de la cabecera distinta de la del contenido: se rechaza', () async {
    final bytes = await _forge(utf8.encode('{"v":1,"rows":[]}'), version: 2);
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.invalidContent));
  });

  group('con fotos (fase 5)', () {
    late Reminder doc;

    setUp(() async {
      doc = await source.save(draft('Pasaporte', due, type: ReminderType.documento));
    });

    /// Bytes que gzip no puede achicar, como un JPEG.
    List<int> noise(int n, int seed) {
      final r = Random(seed);
      return List.generate(n, (_) => r.nextInt(256));
    }

    test('ida y vuelta: las fotos llegan iguales y restaurar dos veces no cambia nada', () async {
      final a = await source.addAttachment(reminderId: doc.id, bytes: noise(kMaxPhotoBytes, 1));
      final b = await source.addAttachment(reminderId: doc.id, bytes: noise(5000, 2));
      final bytes = await make();
      final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
      await restore(target, bytes, _pw);
      expect(await dump(target), await dump(source));
      final photos = await target.watchAttachments(reminderId: doc.id).first;
      expect({for (final p in photos) p.id: p.bytes.length}, {a.id: kMaxPhotoBytes, b.id: 5000});
      expect((await restore(target, bytes, _pw)).applied, 0);
      await target.close();
    });

    test('más de 32 MiB (el tope viejo) se crea y se restaura', () async {
      for (var i = 0; i < 40; i++) {
        final d = await source.save(draft('Documento $i', due, type: ReminderType.documento));
        await source.addAttachment(reminderId: d.id, bytes: noise(kMaxPhotoBytes, i));
      }
      final clockMake = Stopwatch()..start();
      final bytes = await make();
      final made = clockMake.elapsedMilliseconds;
      expect(bytes.length, greaterThan(27 * 1024 * 1024));
      final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
      clockMake.reset();
      await restore(target, bytes, _pw);
      // ignore: avoid_print
      print('40 fotos: ${bytes.length ~/ 1024} KiB, crear ${made}ms, restaurar ${clockMake.elapsedMilliseconds}ms');
      expect(await target.photoIds(), await source.photoIds());
      await target.close();
    }, timeout: const Timeout(Duration(minutes: 5)));

    test('si no entraría en el tope de restauración, falla al crear con un mensaje claro', () async {
      await source.addAttachment(reminderId: doc.id, bytes: noise(100000, 1));
      await expectLater(
        createBackup(source, _pw, kdf: KdfParams.testOnly, maxPlainBytes: 100000),
        throwsA(isA<BackupException>()
            .having((e) => e.code, 'code', BackupErrorCode.tooLarge)
            .having((e) => e.message, 'message', contains('demasiadas fotos'))),
      );
    });

    test('lo que se pudo crear con un tope se puede restaurar con el mismo', () async {
      await source.addAttachment(reminderId: doc.id, bytes: noise(100000, 1));
      var limit = 100000;
      List<int>? bytes;
      while (bytes == null) {
        try {
          bytes = await createBackup(source, _pw, kdf: KdfParams.testOnly, maxPlainBytes: limit);
        } on BackupException {
          limit += 500;
        }
      }
      final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
      await restoreBackup(target, bytes, _pw, kdf: KdfParams.testOnly, maxPlainBytes: limit);
      await expectLater(
        restoreBackup(target, bytes, _pw, kdf: KdfParams.testOnly, maxPlainBytes: limit - 1000),
        hasBackupCode(BackupErrorCode.invalidContent),
      );
      await target.close();
    });

    test('el respaldo de un documento borrado no lleva sus fotos', () async {
      await source.addAttachment(reminderId: doc.id, bytes: noise(200000, 1));
      await source.delete(doc.id);
      final bytes = await make();
      expect(bytes.length, lessThan(20000));
      final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
      await restore(target, bytes, _pw);
      expect(await target.photoIds(), isEmpty);
      await target.close();
    });
  });

  test('cifrar y descifrar no frenan el hilo principal', () async {
    final doc = await source.save(draft('Pasaporte', due, type: ReminderType.documento));
    final r = Random(7);
    for (var i = 0; i < 6; i++) {
      final d = await source.save(draft('Documento $i', due, type: ReminderType.documento));
      await source.addAttachment(
          reminderId: i == 0 ? doc.id : d.id, bytes: List.generate(kMaxPhotoBytes, (_) => r.nextInt(256)));
    }

    // Cuenta los latidos de un reloj del hilo principal mientras se trabaja.
    Future<int> ticksDuring(Future<void> Function() body) async {
      var ticks = 0;
      final timer = Timer.periodic(const Duration(milliseconds: 10), (_) => ticks++);
      await body();
      timer.cancel();
      return ticks;
    }

    late List<int> bytes;
    expect(await ticksDuring(() async => bytes = await make()), greaterThan(5));
    final target = InMemoryReminderRepository(deviceId: 'cel', clock: () => clock);
    expect(await ticksDuring(() => restore(target, bytes, _pw)), greaterThan(5));
    await target.close();
  });

  test('contenido descifrado que no es un respaldo válido', () async {
    final bytes = await _forge(utf8.encode('{"v":1,"rows":"no"}'));
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.invalidContent));
  });
  test('restaurar exige exactamente los parámetros estándar (sin kdf de pruebas)', () async {
    final weak = await make(); // hecho con testOnly
    await expectLater(restoreBackup(source, weak, _pw), hasBackupCode(BackupErrorCode.notABackup));
  });

  test('archivos más grandes que el tope se rechazan antes de leerlos', () async {
    final huge = Uint8List(kMaxBackupFileBytes + 1);
    await expectLater(restore(source, huge, _pw), hasBackupCode(BackupErrorCode.notABackup));
  });
}

/// Arma un `.remibak` con el mismo formato pero contenido a elección (para
/// probar contenido hostil con la contraseña correcta).
Future<List<int>> _forge(List<int> content, {int version = 1}) async {
  final salt = List.filled(16, 1), nonce = List.filled(12, 2);
  final header = BytesBuilder()
    ..add(ascii.encode('REMIBAK1'))
    ..addByte(version);
  final p = ByteData(6)
    ..setUint32(0, 64)
    ..setUint8(4, 1)
    ..setUint8(5, 1);
  header
    ..add(p.buffer.asUint8List())
    ..add(salt)
    ..add(nonce);
  final headerBytes = header.toBytes();
  final key = await Argon2id(parallelism: 1, memory: 64, iterations: 1, hashLength: 32)
      .deriveKey(secretKey: SecretKey(utf8.encode(_pw)), nonce: salt);
  final box = await AesGcm.with256bits()
      .encrypt(gzip.encode(content), secretKey: key, nonce: nonce, aad: headerBytes);
  return [...headerBytes, ...box.cipherText, ...box.mac.bytes];
}


