import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/in_memory_repository.dart';
import 'package:remi/data/sample_data.dart';
import 'package:remi/domain/money.dart';

import 'money_contract.dart';
import 'repository_contract.dart';

void main() {
  InMemoryReminderRepository create({
    required String deviceId,
    required DateTime Function() clock,
    String Function()? localTimeZone,
  }) =>
      InMemoryReminderRepository(deviceId: deviceId, clock: clock, localTimeZone: localTimeZone);

  repositoryContract('InMemoryReminderRepository', create);
  moneyContract('InMemoryReminderRepository', create);

  test('arranca con las personas y los pagos de ejemplo', () async {
    final now = DateTime(2026, 12, 12, 10);
    final repo = InMemoryReminderRepository(
      initial: sampleReminders(now),
      people: samplePeople(),
      payments: samplePayments(now),
    );
    addTearDown(repo.close);
    expect((await repo.personById('ejemplo-persona-carla'))!.name, 'Carla');
    expect(await repo.watchPeople().first, hasLength(samplePeople().length));
    final carla = (await repo.byId('ejemplo-carla'))!;
    final pays = await repo.watchPayments(reminderId: carla.id).first;
    expect(balanceCents(carla, pays), 20000);
    // Un pago que salda la deuda de ejemplo la completa.
    final res = await repo.addPayment(pays.single.copyWith(id: '', amountCents: 20000));
    expect(res.completed, isTrue);
  });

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
