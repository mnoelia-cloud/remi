import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/security/backup_store.dart';

void main() {
  late Directory dir;
  late FileBackupStore store;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('remi_backup_');
    store = FileBackupStore(
        () async => '${dir.path}${Platform.pathSeparator}sub${Platform.pathSeparator}r.json');
  });

  tearDown(() => dir.deleteSync(recursive: true));

  test('escribe, reemplaza, lee y borra el archivo de respaldo', () async {
    expect(await store.read(), isNull);
    await store.write('uno');
    expect(await store.read(), 'uno');
    await store.write('dos');
    expect(await store.read(), 'dos');
    expect(File('${dir.path}/sub/r.json.tmp').existsSync(), isFalse);
    await store.delete();
    expect(await store.read(), isNull);
  });
}
