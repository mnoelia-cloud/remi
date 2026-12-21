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
    expect(bytes[8], 1);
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
    final big = Uint8List(140 * 1024 * 1024)..fillRange(0, 140 * 1024 * 1024, 0x20);
    final bytes = await _forge(big);
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.invalidContent));
  });

  test('contenido descifrado que no es un respaldo válido', () async {
    final bytes = await _forge(utf8.encode('{"v":1,"rows":"no"}'));
    await expectLater(restore(source, bytes, _pw), hasBackupCode(BackupErrorCode.invalidContent));
  });
  test('restaurar exige exactamente los parámetros estándar (sin kdf de pruebas)', () async {
    final weak = await make(); // hecho con testOnly
    await expectLater(restoreBackup(source, weak, _pw), hasBackupCode(BackupErrorCode.notABackup));
  });

  test('archivos de más de 64 MiB se rechazan antes de leerlos', () async {
    final huge = Uint8List(kMaxBackupFileBytes + 1);
    await expectLater(restore(source, huge, _pw), hasBackupCode(BackupErrorCode.notABackup));
  });
}

/// Arma un `.remibak` con el mismo formato pero contenido a elección (para
/// probar contenido hostil con la contraseña correcta).
Future<List<int>> _forge(List<int> content) async {
  final salt = List.filled(16, 1), nonce = List.filled(12, 2);
  final header = BytesBuilder()
    ..add(ascii.encode('REMIBAK1'))
    ..addByte(1);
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


