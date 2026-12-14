import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/data/sample_data.dart';

import 'repository_contract.dart';

void main() {
  repositoryContract(
    'InMemoryReminderRepository',
    ({required deviceId, required clock}) =>
        InMemoryReminderRepository(deviceId: deviceId, clock: clock),
  );

  test('arranca con los datos iniciales tal cual', () async {
    final now = DateTime(2026, 12, 12, 10);
    final items = sampleReminders(now);
    final repo = InMemoryReminderRepository(initial: items);
    final all = await repo.watchAll().first;
    expect(all, hasLength(items.length));
    expect(all.every((r) => r.originDevice == 'ejemplo'), isTrue);
    await repo.close();
  });

  test('después de close no acepta cambios y los streams terminan', () async {
    final repo = InMemoryReminderRepository();
    final done = expectLater(repo.watchActive(), emitsThrough(emitsDone));
    await repo.close();
    await done;
    expect(() => repo.save(draft('X', DateTime(2026, 12, 13))), throwsStateError);
  });
}
