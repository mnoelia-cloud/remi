// Pruebas comunes de dinero, preferencias y zona horaria: DriftReminderRepository
// e InMemoryReminderRepository deben comportarse igual. Lo usan
// drift_repository_test.dart e in_memory_repository_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/repository_rules.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';

import 'repository_contract.dart';

Reminder debt(
  String id, {
  int? amount = 30000,
  ReminderType type = ReminderType.meDeben,
  String currency = 'ARS',
  String? person,
  RepeatRule repeat = RepeatRule.none,
  DateTime? due,
}) =>
    Reminder(
      id: id,
      type: type,
      title: id,
      due: due ?? DateTime(2026, 12, 10),
      allDay: true,
      amountCents: amount,
      currency: currency,
      personId: person,
      repeat: repeat,
      listName: 'Dinero',
      updatedAt: DateTime.utc(2000),
    );

Payment payment(String reminderId, int cents, {String id = '', DateTime? date, String note = ''}) => Payment(
      id: id,
      reminderId: reminderId,
      amountCents: cents,
      date: date ?? DateTime(2026, 12, 12, 9, 30),
      note: note,
    );

void moneyContract(String name, StoreFactory create) {
  group('$name · dinero', () {
    late DateTime now;
    late RemiStore repo;

    setUp(() {
      now = DateTime(2026, 12, 12, 10);
      repo = create(deviceId: 'pc-1', clock: () => now);
    });

    tearDown(() => repo.close());

    Future<int> balanceOf(String id) async {
      final r = (await repo.byId(id))!;
      return balanceCents(r, await repo.watchPayments(reminderId: id).first);
    }

    group('personas', () {
      test('guardar: id nuevo, nombre recortado y sellos', () async {
        final p = await repo.savePerson(const Person(id: '', name: '  Carla ', phone: ' 11 5555-0100 ', notes: 'vecina'));
        expect(p.id, isNotEmpty);
        expect(p.name, 'Carla');
        expect(p.phone, '11 5555-0100');
        expect(p.notes, 'vecina');
        expect(p.updatedAt, utcMs(now));
        expect(p.originDevice, 'pc-1');
        expect(p.deleted, isFalse);

        final read = (await repo.personById(p.id))!;
        expect(read.name, 'Carla');
        expect(read.phone, '11 5555-0100');
        expect(read.notes, 'vecina');
        expect(read.updatedAt, utcMs(now));
        expect(read.originDevice, 'pc-1');
      });

      test('el nombre es obligatorio', () async {
        expect(() => repo.savePerson(const Person(id: '', name: '   ')), throwsArgumentError);
        expect(await repo.watchPeople().first, isEmpty);
      });

      test('con el mismo id actualiza', () async {
        final p = await repo.savePerson(const Person(id: 'c', name: 'Carla'));
        now = DateTime(2026, 12, 12, 11);
        await repo.savePerson(p.copyWith(phone: '1155550100'));
        final people = await repo.watchPeople().first;
        expect(people, hasLength(1));
        expect(people.single.phone, '1155550100');
        expect(people.single.updatedAt, utcMs(now));
      });

      test('watchPeople ordena por nombre, sin mayúsculas ni tildes', () async {
        for (final n in ['Oscar', 'Ñandú', 'Bruno', 'ángel', 'Nora', 'Ana']) {
          await repo.savePerson(Person(id: '', name: n));
        }
        final people = await repo.watchPeople().first;
        expect([for (final p in people) p.name], ['Ana', 'ángel', 'Bruno', 'Nora', 'Ñandú', 'Oscar']);
      });

      test('watchPeople avisa los cambios', () async {
        final seen = expectLater(
          repo.watchPeople().map((l) => [for (final p in l) p.name]),
          emitsThrough(['Juan']),
        );
        await repo.savePerson(const Person(id: '', name: 'Juan'));
        await seen;
      });

      test('borrar: lápida con sellos y las deudas que la nombran quedan sin persona', () async {
        final carla = await repo.savePerson(const Person(id: 'carla', name: 'Carla'));
        await repo.savePerson(const Person(id: 'juan', name: 'Juan'));
        await repo.save(debt('d1', person: 'carla'));
        await repo.save(debt('d2', person: 'juan'));
        await repo.save(debt('hecha', person: 'carla'));
        await repo.complete('hecha');
        now = DateTime(2026, 12, 12, 12);

        await repo.deletePerson(carla.id);

        expect(await repo.personById('carla'), isNull);
        expect([for (final p in await repo.watchPeople().first) p.id], ['juan']);
        final tomb = (await repo.allPeopleIncludingDeleted()).firstWhere((p) => p.id == 'carla');
        expect(tomb.deleted, isTrue);
        expect(tomb.updatedAt, utcMs(now));
        expect(tomb.originDevice, 'pc-1');

        final d1 = (await repo.byId('d1'))!;
        expect(d1.personId, isNull);
        expect(d1.updatedAt, utcMs(now), reason: 'el cambio se sella para sincronizar');
        expect((await repo.byId('hecha'))!.personId, isNull);
        expect((await repo.byId('d2'))!.personId, 'juan');
      });

      test('borrar una desconocida o ya borrada no falla', () async {
        await repo.deletePerson('no-existe');
        await repo.savePerson(const Person(id: 'x', name: 'X'));
        await repo.deletePerson('x');
        await repo.deletePerson('x');
        expect(await repo.allPeopleIncludingDeleted(), hasLength(1));
      });

      test('"Deshacer" el borrado: guardarla de nuevo la revive', () async {
        final p = await repo.savePerson(const Person(id: 'x', name: 'X'));
        await repo.deletePerson('x');
        await repo.savePerson(p);
        expect((await repo.personById('x'))!.deleted, isFalse);
      });
    });

    group('pagos', () {
      test('pago parcial: sellos, fecha local, saldo y no completa', () async {
        await repo.save(debt('carla'));
        final res = await repo.addPayment(payment('carla', 10000, date: DateTime.utc(2026, 12, 12, 12, 30), note: 'Pagó'));
        expect(res.completed, isFalse);
        expect(res.createdNextId, isNull);
        expect(res.payment.id, isNotEmpty);
        expect(res.payment.updatedAt, utcMs(now));
        expect(res.payment.originDevice, 'pc-1');
        expect(res.payment.date.isUtc, isFalse);
        expect(res.payment.date, DateTime.utc(2026, 12, 12, 12, 30).toLocal());

        final list = await repo.watchPayments(reminderId: 'carla').first;
        expect(list, hasLength(1));
        expect(list.single.id, res.payment.id);
        expect(list.single.amountCents, 10000);
        expect(list.single.note, 'Pagó');
        expect(list.single.date, res.payment.date);
        expect(await balanceOf('carla'), 20000);
        expect((await repo.byId('carla'))!.status, ReminderStatus.activo);
      });

      test('el monto debe ser positivo', () async {
        await repo.save(debt('carla'));
        expect(() => repo.addPayment(payment('carla', 0)), throwsArgumentError);
        expect(() => repo.addPayment(payment('carla', -500)), throwsArgumentError);
        expect(await repo.watchPayments().first, isEmpty);
      });

      test('la deuda debe existir y no estar borrada', () async {
        expect(() => repo.addPayment(payment('no-existe', 100)), throwsArgumentError);
        await repo.save(debt('borrada'));
        await repo.delete('borrada');
        expect(() => repo.addPayment(payment('borrada', 100)), throwsArgumentError);
        expect(await repo.allPaymentsIncludingDeleted(), isEmpty);
      });

      test('el pago que deja el saldo en cero completa la deuda', () async {
        await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 10000));
        final res = await repo.addPayment(payment('carla', 20000));
        expect(res.completed, isTrue);
        expect(res.createdNextId, isNull);
        final carla = (await repo.byId('carla'))!;
        expect(carla.status, ReminderStatus.hecho);
        expect(carla.updatedAt, utcMs(now));
        expect(await repo.watchActive().first, isEmpty);
        expect(await balanceOf('carla'), 0);
      });

      test('un pago de más también la completa (saldo 0, nunca negativo)', () async {
        await repo.save(debt('carla', type: ReminderType.debo));
        final res = await repo.addPayment(payment('carla', 50000));
        expect(res.completed, isTrue);
        expect(await balanceOf('carla'), 0);
      });

      test('borrar el pago que la completó la vuelve a activa', () async {
        await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 10000));
        final res = await repo.addPayment(payment('carla', 20000));
        now = DateTime(2026, 12, 12, 11);

        await repo.deletePayment(res.payment.id);

        final carla = (await repo.byId('carla'))!;
        expect(carla.status, ReminderStatus.activo);
        expect(carla.updatedAt, utcMs(now));
        expect(await balanceOf('carla'), 20000);
        final tomb = (await repo.allPaymentsIncludingDeleted()).firstWhere((p) => p.id == res.payment.id);
        expect(tomb.deleted, isTrue);
        expect(tomb.updatedAt, utcMs(now));
        expect(tomb.originDevice, 'pc-1');
      });

      test('borrar un pago de una deuda activa no cambia su estado', () async {
        await repo.save(debt('carla'));
        final res = await repo.addPayment(payment('carla', 10000));
        await repo.deletePayment(res.payment.id);
        expect((await repo.byId('carla'))!.status, ReminderStatus.activo);
        expect(await balanceOf('carla'), 30000);
        expect(await repo.watchPayments(reminderId: 'carla').first, isEmpty);
      });

      test('borrar un pago de una deuda hecha que no estaba saldada no la reabre', () async {
        // Como una deuda marcada hecha antes de la fase 2, sin pagos que la salden.
        await repo.save(debt('vieja').copyWith(status: ReminderStatus.hecho));
        final res = await repo.addPayment(payment('vieja', 1000));
        expect(res.completed, isFalse);
        await repo.deletePayment(res.payment.id);
        expect((await repo.byId('vieja'))!.status, ReminderStatus.hecho);
      });

      test('si borrar un pago la deja todavía saldada, sigue hecha', () async {
        await repo.save(debt('carla'));
        final a = await repo.addPayment(payment('carla', 30000));
        expect(a.completed, isTrue);
        final extra = await repo.addPayment(payment('carla', 5000)); // de más, ya estaba hecha
        expect(extra.completed, isFalse);
        await repo.deletePayment(extra.payment.id);
        expect((await repo.byId('carla'))!.status, ReminderStatus.hecho);
        await repo.deletePayment(a.payment.id);
        expect((await repo.byId('carla'))!.status, ReminderStatus.activo);
      });

      test('borrar un pago desconocido o ya borrado no falla', () async {
        await repo.deletePayment('no-existe');
        await repo.save(debt('carla'));
        final res = await repo.addPayment(payment('carla', 100));
        await repo.deletePayment(res.payment.id);
        await repo.deletePayment(res.payment.id);
      });

      test('watchPayments: por fecha, sin los borrados, de una deuda o de todas', () async {
        await repo.save(debt('a'));
        await repo.save(debt('b'));
        await repo.addPayment(payment('a', 300, id: 'p3', date: DateTime(2026, 12, 3)));
        await repo.addPayment(payment('b', 100, id: 'p1', date: DateTime(2026, 12, 1)));
        await repo.addPayment(payment('a', 200, id: 'p2', date: DateTime(2026, 12, 2)));
        await repo.addPayment(payment('a', 400, id: 'p4', date: DateTime(2026, 12, 4)));
        await repo.deletePayment('p4');
        expect([for (final p in await repo.watchPayments().first) p.id], ['p1', 'p2', 'p3']);
        expect([for (final p in await repo.watchPayments(reminderId: 'a').first) p.id], ['p2', 'p3']);
        expect(await repo.allPaymentsIncludingDeleted(), hasLength(4));
      });

      test('watchPayments avisa los pagos nuevos y los borrados', () async {
        await repo.save(debt('carla'));
        final stream = repo.watchPayments(reminderId: 'carla').map((l) => l.length);
        final seen = expectLater(stream, emitsInOrder([0, emitsThrough(1), emitsThrough(0)]));
        // Deja que el stream emita el estado inicial antes de cambiar nada.
        await Future<void>.delayed(const Duration(milliseconds: 50));
        final res = await repo.addPayment(payment('carla', 100));
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await repo.deletePayment(res.payment.id);
        await seen;
      });

      test('una deuda que se repite: el pago que la salda crea la siguiente y borrarlo la quita', () async {
        await repo.save(debt('cuota', type: ReminderType.debo, amount: 5000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final res = await repo.addPayment(payment('cuota', 5000));
        expect(res.completed, isTrue);
        final next = (await repo.byId(res.createdNextId!))!;
        expect(next.status, ReminderStatus.activo);
        expect(next.due, DateTime(2027, 1, 10));
        expect(next.amountCents, 5000);
        expect(await balanceOf(next.id), 5000, reason: 'la siguiente empieza sin pagos');

        await repo.deletePayment(res.payment.id);
        expect((await repo.byId('cuota'))!.status, ReminderStatus.activo);
        expect(await repo.byId(next.id), isNull);
        expect([for (final r in await repo.watchActive().first) r.id], ['cuota']);
      });

      test('reabrir una deuda mensual no borra la siguiente si ya tiene pagos, y Deshacer no duplica', () async {
        // "Debo" mensual de $ 100: el pago de diciembre la salda y crea enero.
        await repo.save(debt('cuota', type: ReminderType.debo, amount: 10000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final dec = await repo.addPayment(payment('cuota', 10000, id: 'dic'));
        final jan = dec.createdNextId!;
        // En enero se registra un pago de $ 40.
        now = DateTime(2027, 1, 5, 10);
        await repo.addPayment(payment(jan, 4000, id: 'ene', date: now));

        // Se borra el pago de diciembre: diciembre vuelve a activa y enero queda con sus $ 40.
        now = DateTime(2027, 1, 6, 10);
        await repo.deletePayment('dic');
        expect((await repo.byId('cuota'))!.status, ReminderStatus.activo);
        expect((await repo.byId(jan))!.status, ReminderStatus.activo);
        expect(await balanceOf(jan), 6000);

        // "Deshacer" del borrado (la UI vuelve a registrar el pago): no crea otra enero.
        final again = await repo.addPayment(payment('cuota', 10000, date: DateTime(2026, 12, 12, 9, 30)));
        expect(again.completed, isTrue);
        expect(again.createdNextId, isNull);
        final active = await repo.watchActive().first;
        expect([for (final r in active) r.id], [jan]);
        expect(await balanceOf(jan), 6000);
      });

      test('reabrir una deuda mensual no borra la siguiente si se editó', () async {
        await repo.save(debt('cuota', type: ReminderType.debo, amount: 10000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final dec = await repo.addPayment(payment('cuota', 10000, id: 'dic'));
        final jan = (await repo.byId(dec.createdNextId!))!;
        now = DateTime(2026, 12, 20, 10);
        await repo.save(jan.copyWith(notes: 'Pagar por transferencia'));
        await repo.deletePayment('dic');
        expect((await repo.byId(jan.id))!.notes, 'Pagar por transferencia');
        expect(await repo.watchActive().first, hasLength(2));
      });

      test('al reabrir, el pago "Pagado" que queda deja de ser "de Hecho" y se sella', () async {
        await repo.save(debt('carla'));
        final first = await repo.addPayment(payment('carla', 10000));
        await repo.complete('carla');
        final settle = (await repo.watchPayments(reminderId: 'carla').first).firstWhere((p) => p.fromComplete);
        expect(settle.note, kSettlementNote);
        now = DateTime(2026, 12, 12, 11);
        await repo.deletePayment(first.payment.id);
        final kept = (await repo.allPaymentsIncludingDeleted()).firstWhere((p) => p.id == settle.id);
        expect(kept.fromComplete, isFalse);
        expect(kept.deleted, isFalse);
        expect(kept.updatedAt, utcMs(now), reason: 'el cambio se sincroniza');
        expect(kept.originDevice, 'pc-1');
      });

      test('una factura no se completa con pagos (usa "Pagado")', () async {
        await repo.save(debt('luz', type: ReminderType.factura, amount: 4000));
        final res = await repo.addPayment(payment('luz', 4000));
        expect(res.completed, isFalse);
        expect((await repo.byId('luz'))!.status, ReminderStatus.activo);
      });

      test('con el mismo id actualiza el pago', () async {
        await repo.save(debt('carla'));
        final res = await repo.addPayment(payment('carla', 1000, id: 'p'));
        final again = await repo.addPayment(res.payment.copyWith(amountCents: 30000));
        expect(again.completed, isTrue);
        expect(await repo.watchPayments().first, hasLength(1));
      });
    });

    group('"Hecho" en una deuda', () {
      test('con saldo: registra un pago "Pagado" por lo que falta', () async {
        await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 10000, date: DateTime(2026, 11, 25)));
        expect(await repo.complete('carla'), isNull);

        expect((await repo.byId('carla'))!.status, ReminderStatus.hecho);
        final pays = await repo.watchPayments(reminderId: 'carla').first;
        expect(pays, hasLength(2));
        final settle = pays.last;
        expect(settle.amountCents, 20000);
        expect(settle.note, kSettlementNote);
        expect(settle.note, 'Pagado');
        expect(settle.date, now);
        expect(settle.updatedAt, utcMs(now));
        expect(settle.originDevice, 'pc-1');
        expect(await balanceOf('carla'), 0);
      });

      test('"Deshacer" quita ese pago y la deja como estaba', () async {
        await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 10000));
        await repo.complete('carla');
        now = DateTime(2026, 12, 12, 10, 1);

        await repo.undoComplete('carla');

        expect((await repo.byId('carla'))!.status, ReminderStatus.activo);
        expect(await balanceOf('carla'), 20000);
        final pays = await repo.watchPayments(reminderId: 'carla').first;
        expect([for (final p in pays) p.amountCents], [10000]);
        final tomb = (await repo.allPaymentsIncludingDeleted()).firstWhere((p) => p.deleted);
        expect(tomb.amountCents, 0, reason: 'la lápida no guarda el monto');
        expect(tomb.deleted, isTrue);
        expect(tomb.updatedAt, utcMs(now));
      });

      test('"Hecho", "Deshacer" y "Hecho" de nuevo deja un solo pago "Pagado"', () async {
        await repo.save(debt('carla'));
        await repo.complete('carla');
        await repo.undoComplete('carla');
        await repo.complete('carla');
        final pays = await repo.watchPayments(reminderId: 'carla').first;
        expect([for (final p in pays) p.amountCents], [30000]);
      });

      test('sin monto o ya saldada: no registra pagos', () async {
        await repo.save(debt('sin', amount: null));
        await repo.complete('sin');
        await repo.save(debt('saldada'));
        await repo.addPayment(payment('saldada', 30000)); // la completa
        await repo.complete('saldada'); // ya hecha: no hace nada
        expect([for (final p in await repo.watchPayments().first) p.reminderId], ['saldada']);
      });

      test('"Pagado" en una factura no registra pagos y crea la del mes siguiente', () async {
        await repo.save(debt('luz', type: ReminderType.factura, amount: 4000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final next = await repo.complete('luz');
        expect(next, isNotNull);
        expect(next!.due, DateTime(2027, 1, 10));
        expect(await repo.watchPayments().first, isEmpty);
      });

      test('"Deshacer" después de reabrirla por borrar un pago solo quita el último "Pagado"', () async {
        await repo.save(debt('carla'));
        final first = await repo.addPayment(payment('carla', 10000));
        await repo.complete('carla'); // "Pagado" por 200
        await repo.deletePayment(first.payment.id); // la reabre con 100 de saldo
        expect((await repo.byId('carla'))!.status, ReminderStatus.activo);
        expect(await balanceOf('carla'), 10000);
        await repo.complete('carla'); // "Pagado" por 100
        await repo.undoComplete('carla');
        expect(await balanceOf('carla'), 10000);
        expect([for (final p in await repo.watchPayments(reminderId: 'carla').first) p.amountCents], [20000]);
      });

      test('una deuda mensual con saldo: "Hecho" salda esta y la siguiente empieza entera', () async {
        await repo.save(debt('cuota', type: ReminderType.debo, amount: 5000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        await repo.addPayment(payment('cuota', 2000));
        final next = (await repo.complete('cuota'))!;
        expect(await balanceOf(next.id), 5000);
        await repo.undoComplete('cuota', createdNextId: next.id);
        expect(await repo.byId(next.id), isNull);
        expect(await balanceOf('cuota'), 3000);
      });
    });

    group('guardar una deuda ya pagada', () {
      test('bajar el monto a lo ya pagado la completa, sin agregar pagos', () async {
        final d = await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 10000));
        now = DateTime(2026, 12, 12, 11);
        final saved = await repo.save(d.copyWith(amountCents: 10000));
        expect(saved.status, ReminderStatus.hecho, reason: 'save devuelve el estado final');
        expect(saved.amountCents, 10000);
        expect(saved.updatedAt, utcMs(now));
        final read = (await repo.byId('carla'))!;
        expect(read.status, ReminderStatus.hecho);
        expect(read.amountCents, 10000);
        expect(await repo.watchPayments(reminderId: 'carla').first, hasLength(1));
        expect(await balanceOf('carla'), 0);
        expect(await repo.watchActive().first, isEmpty);
      });

      test('si se repite crea la siguiente, y "Deshacer" la quita', () async {
        final d = await repo.save(debt('cuota', type: ReminderType.debo, amount: 10000,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        await repo.addPayment(payment('cuota', 6000));
        final saved = await repo.save(d.copyWith(amountCents: 6000));
        expect(saved.status, ReminderStatus.hecho);
        final active = await repo.watchActive().first;
        expect(active, hasLength(1));
        final next = active.single;
        expect(next.due, DateTime(2027, 1, 10));
        expect(next.amountCents, 6000);
        await repo.undoComplete('cuota');
        expect(await repo.byId(next.id), isNull);
        expect(await repo.watchPayments(reminderId: 'cuota').first, hasLength(1), reason: 'no era un pago "de Hecho"');
      });

      test('subir el monto de una hecha no la reactiva; sin pagos o sin monto sigue activa', () async {
        await repo.save(debt('carla'));
        await repo.addPayment(payment('carla', 30000)); // la completa
        final done = (await repo.byId('carla'))!;
        final raised = await repo.save(done.copyWith(amountCents: 50000));
        expect(raised.status, ReminderStatus.hecho);

        expect((await repo.save(debt('nueva'))).status, ReminderStatus.activo);
        expect((await repo.save(debt('sin', amount: null))).status, ReminderStatus.activo);
      });

      test('una factura pagada de más al guardarla sigue activa', () async {
        final f = await repo.save(debt('luz', type: ReminderType.factura, amount: 4000));
        await repo.addPayment(payment('luz', 4000));
        expect((await repo.save(f.copyWith(notes: 'x'))).status, ReminderStatus.activo);
      });
    });

    group('preferencias de este dispositivo', () {
      test('sin guardar, null; guardar y leer; pisar', () async {
        expect(await repo.readSetting(kSettingHideAmounts), isNull);
        await repo.writeSetting(kSettingHideAmounts, 'si');
        expect(await repo.readSetting(kSettingHideAmounts), 'si');
        await repo.writeSetting(kSettingHideAmounts, 'no');
        expect(await repo.readSetting(kSettingHideAmounts), 'no');
        expect(await repo.readSetting('otra'), isNull);
      });
    });
  });

  group('$name · zona horaria', () {
    test('completa la zona vacía al guardar y respeta la que ya tiene', () async {
      final repo = create(deviceId: 'pc-1', clock: () => DateTime(2026, 12, 12), localTimeZone: () => 'America/Argentina/Buenos_Aires');
      addTearDown(repo.close);
      final a = await repo.save(draft('Nueva', DateTime(2026, 12, 20)));
      expect(a.timeZone, 'America/Argentina/Buenos_Aires');
      expect((await repo.byId(a.id))!.timeZone, 'America/Argentina/Buenos_Aires');
      final b = await repo.save(draft('De viaje', DateTime(2026, 12, 20)).copyWith(timeZone: 'Europe/Madrid'));
      expect((await repo.byId(b.id))!.timeZone, 'Europe/Madrid');
    });

    test('el siguiente de "Hecho" conserva la zona', () async {
      final repo = create(deviceId: 'pc-1', clock: () => DateTime(2026, 12, 12), localTimeZone: () => 'America/Argentina/Buenos_Aires');
      addTearDown(repo.close);
      final r = await repo.save(draft('Luz', DateTime(2026, 12, 19), type: ReminderType.factura,
          repeat: const RepeatRule(freq: RepeatFreq.mensual)));
      final next = (await repo.complete(r.id))!;
      expect(next.timeZone, 'America/Argentina/Buenos_Aires');
    });

    test('sin localTimeZone, o si falla o da vacío, queda vacía', () async {
      for (final zone in <String Function()?>[null, () => throw StateError('sin zona'), () => '  ']) {
        final repo = create(deviceId: 'pc-1', clock: () => DateTime(2026, 12, 12), localTimeZone: zone);
        final r = await repo.save(draft('X', DateTime(2026, 12, 20)));
        expect((await repo.byId(r.id))!.timeZone, '');
        await repo.close();
      }
    });
  });
}
