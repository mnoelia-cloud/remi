// Pruebas comunes: DriftReminderRepository e InMemoryReminderRepository deben
// comportarse igual. Lo usan drift_repository_test.dart e in_memory_repository_test.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/repository_rules.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';
import 'package:remi/domain/repository.dart';

typedef StoreFactory = RemiStore Function({
  required String deviceId,
  required DateTime Function() clock,
  String Function()? localTimeZone,
});

DateTime utcMs(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch, isUtc: true);

Reminder draft(
  String title,
  DateTime due, {
  String id = '',
  ReminderType type = ReminderType.tarea,
  RepeatRule repeat = RepeatRule.none,
  bool allDay = false,
}) =>
    Reminder(
      id: id,
      type: type,
      title: title,
      due: due,
      allDay: allDay,
      repeat: repeat,
      updatedAt: DateTime.utc(2000),
      originDevice: 'otro',
    );

List<String> titles(List<Reminder> l) => [for (final r in l) r.title];

void repositoryContract(String name, StoreFactory create) {
  group(name, () {
    late DateTime now;
    late RemiStore repo;

    setUp(() {
      now = DateTime(2026, 12, 12, 10);
      repo = create(deviceId: 'pc-1', clock: () => now);
    });

    tearDown(() => repo.close());

    group('saveAll', () {
      BatchReminderRepository batch() => repo as BatchReminderRepository;

      test('guarda todos en orden y avisa una vez con todos', () async {
        final seen = <int>[];
        final sub = repo.watchAll().listen((l) => seen.add(l.length));
        await pumpEventQueue();
        final saved = await batch().saveAll([
          draft('Uno', DateTime(2027, 1, 5)),
          draft('Dos', DateTime(2027, 2, 5)),
          draft('Tres', DateTime(2027, 3, 5)),
        ]);
        await pumpEventQueue();
        expect(titles(saved), ['Uno', 'Dos', 'Tres']);
        expect(saved.map((r) => r.id).toSet().length, 3);
        expect(saved.every((r) => r.originDevice == 'pc-1'), isTrue);
        expect(titles(await repo.watchAll().first), ['Uno', 'Dos', 'Tres']);
        expect(seen, [0, 3]);
        await sub.cancel();
      });

      test('lista vacía no hace nada', () async {
        expect(await batch().saveAll(const []), isEmpty);
      });

      test('si uno falla no queda ninguno, ni cambia el que ya estaba', () async {
        var calls = 0;
        var failAt = 0; // 0: no falla
        final other = create(
          deviceId: 'pc-2',
          clock: () {
            if (failAt > 0 && ++calls == failAt) throw StateError('falla inventada');
            return now;
          },
        );
        addTearDown(other.close);
        final old = await other.save(draft('Viejo', DateTime(2027, 1, 1)));
        failAt = 3;
        await expectLater(
          (other as BatchReminderRepository).saveAll([
            old.copyWith(title: 'Cambiado'),
            draft('Nuevo', DateTime(2027, 1, 2)),
            draft('Falla', DateTime(2027, 1, 3)),
          ]),
          throwsStateError,
        );
        failAt = 0;
        expect(titles(await other.watchAll().first), ['Viejo']);
        expect((await other.allIncludingDeleted()).length, 1);
        expect((await other.exportAll()).length, 1);

        // Sigue funcionando después.
        await (other as BatchReminderRepository).saveAll([draft('Otro', DateTime(2027, 1, 4))]);
        expect(titles(await other.watchAll().first), ['Viejo', 'Otro']);
      });
    });

    group('save', () {
      test('pone updatedAt (UTC), originDevice y un id nuevo', () async {
        final saved = await repo.save(draft('Luz', DateTime(2026, 12, 19)));
        expect(saved.id, isNotEmpty);
        expect(saved.updatedAt, utcMs(now));
        expect(saved.updatedAt.isUtc, isTrue);
        expect(saved.originDevice, 'pc-1');

        final read = await repo.byId(saved.id);
        expect(read, isNotNull);
        expect(read!.title, 'Luz');
        expect(read.updatedAt, saved.updatedAt);
        expect(read.originDevice, 'pc-1');
      });

      test('ids nuevos distintos', () async {
        final a = await repo.save(draft('A', DateTime(2026, 12, 13)));
        final b = await repo.save(draft('B', DateTime(2026, 12, 13)));
        expect(a.id, isNot(b.id));
      });

      test('conserva todos los campos', () async {
        final original = Reminder(
          id: 'r-1',
          type: ReminderType.factura,
          title: 'Alquiler',
          notes: 'Transferir al dueño',
          listName: 'Casa',
          due: DateTime(2027, 1, 31, 18, 45),
          timeZone: 'America/Argentina/Buenos_Aires',
          allDay: false,
          repeat: RepeatRule(
            freq: RepeatFreq.mensual,
            interval: 2,
            dayOfMonth: 31,
            until: DateTime(2027, 12, 31),
          ),
          alertOffsetsMinutes: const [4320, 0, -60],
          personId: 'p-1',
          amountCents: 3000050,
          currency: 'USD',
          updatedAt: DateTime.utc(2000),
        );
        await repo.save(original);
        final r = (await repo.byId('r-1'))!;
        expect(r.type, ReminderType.factura);
        expect(r.title, 'Alquiler');
        expect(r.notes, 'Transferir al dueño');
        expect(r.listName, 'Casa');
        expect(r.due, DateTime(2027, 1, 31, 18, 45));
        expect(r.due.isUtc, isFalse);
        expect(r.timeZone, 'America/Argentina/Buenos_Aires');
        expect(r.allDay, isFalse);
        expect(r.repeat, original.repeat);
        expect(r.alertOffsetsMinutes, [4320, 0, -60]);
        expect(r.status, ReminderStatus.activo);
        expect(r.personId, 'p-1');
        expect(r.amountCents, 3000050);
        expect(r.currency, 'USD');
        expect(r.deleted, isFalse);
      });

      test('semanal con días', () async {
        const rule = RepeatRule(freq: RepeatFreq.semanal, weekdays: [1, 3, 5]);
        await repo.save(draft('Gimnasio', DateTime(2026, 12, 14, 7), id: 'g', repeat: rule));
        expect((await repo.byId('g'))!.repeat, rule);
      });

      test('avisos: null (por defecto) y lista vacía (sin avisos) se distinguen', () async {
        await repo.save(draft('Por defecto', DateTime(2026, 12, 13), id: 'a'));
        await repo.save(draft('Sin avisos', DateTime(2026, 12, 13), id: 'b')
            .copyWith(alertOffsetsMinutes: const []));
        expect((await repo.byId('a'))!.alertOffsetsMinutes, isNull);
        expect((await repo.byId('b'))!.alertOffsetsMinutes, isEmpty);
      });

      test('con el mismo id actualiza', () async {
        final a = await repo.save(draft('Antes', DateTime(2026, 12, 13)));
        now = DateTime(2026, 12, 12, 11);
        final b = await repo.save(a.copyWith(title: 'Después'));
        expect(b.id, a.id);
        expect(b.updatedAt, utcMs(now));
        expect(titles(await repo.watchAll().first), ['Después']);
      });
    });

    group('watch', () {
      test('watchAll y watchActive ordenan por vencimiento y filtran', () async {
        await repo.save(draft('Tercero', DateTime(2026, 12, 20), id: 'c'));
        await repo.save(draft('Primero', DateTime(2026, 12, 1), id: 'a'));
        await repo.save(draft('Segundo', DateTime(2026, 12, 12, 9), id: 'b'));
        await repo.save(draft('Hecho', DateTime(2026, 12, 5), id: 'h')
            .copyWith(status: ReminderStatus.hecho));
        await repo.save(draft('Archivado', DateTime(2026, 12, 6), id: 'x')
            .copyWith(status: ReminderStatus.archivado));
        await repo.save(draft('Borrado', DateTime(2026, 12, 7), id: 'd'));
        await repo.delete('d');

        expect(titles(await repo.watchAll().first), ['Primero', 'Hecho', 'Archivado', 'Segundo', 'Tercero']);
        expect(titles(await repo.watchActive().first), ['Primero', 'Segundo', 'Tercero']);
      });

      test('watchActive avisa los cambios', () async {
        final seen = expectLater(
          repo.watchActive().map(titles),
          emitsThrough(equals(['Nuevo'])),
        );
        await repo.save(draft('Nuevo', DateTime(2026, 12, 13)));
        await seen;
      });

      test('watchAll avisa el borrado', () async {
        final r = await repo.save(draft('Se va', DateTime(2026, 12, 13)));
        final seen = expectLater(repo.watchAll().map(titles), emitsThrough(isEmpty));
        await repo.delete(r.id);
        await seen;
      });
    });

    group('delete', () {
      test('es lógico: deja una lápida con updatedAt y originDevice', () async {
        final r = await repo.save(draft('Basura', DateTime(2026, 12, 13)));
        now = DateTime(2026, 12, 12, 12);
        await repo.delete(r.id);

        expect(await repo.byId(r.id), isNull);
        expect(await repo.watchAll().first, isEmpty);
        final all = await repo.allIncludingDeleted();
        expect(all, hasLength(1));
        expect(all.single.deleted, isTrue);
        expect(all.single.updatedAt, utcMs(now));
        expect(all.single.originDevice, 'pc-1');
      });

      test('"Deshacer": guardar el original lo restaura', () async {
        final r = await repo.save(draft('Vuelve', DateTime(2026, 12, 13)));
        await repo.delete(r.id);
        await repo.save(r);
        expect((await repo.byId(r.id))?.title, 'Vuelve');
      });

      test('id desconocido o ya borrado no falla', () async {
        await repo.delete('no-existe');
        final r = await repo.save(draft('X', DateTime(2026, 12, 13)));
        await repo.delete(r.id);
        await repo.delete(r.id);
        expect(await repo.allIncludingDeleted(), hasLength(1));
      });
    });

    group('complete', () {
      test('sin repetición: marca hecho y devuelve null', () async {
        final r = await repo.save(draft('Dentista', DateTime(2026, 12, 12, 10, 30)));
        now = DateTime(2026, 12, 12, 11);
        expect(await repo.complete(r.id), isNull);

        final done = (await repo.byId(r.id))!;
        expect(done.status, ReminderStatus.hecho);
        expect(done.updatedAt, utcMs(now));
        expect(await repo.watchActive().first, isEmpty);
        expect(titles(await repo.watchAll().first), ['Dentista']);
      });

      test('factura mensual: crea la del mes siguiente', () async {
        final r = await repo.save(Reminder(
          id: 'luz',
          type: ReminderType.factura,
          title: 'Luz',
          due: DateTime(2026, 12, 19),
          allDay: true,
          amountCents: 4000,
          listName: 'Casa',
          repeat: const RepeatRule(freq: RepeatFreq.mensual),
          updatedAt: DateTime.utc(2000),
        ));
        final next = await repo.complete(r.id);
        expect(next, isNotNull);
        expect(next!.id, isNot(r.id));
        expect(next.due, DateTime(2027, 1, 19));
        expect(next.status, ReminderStatus.activo);
        expect(next.title, 'Luz');
        expect(next.amountCents, 4000);
        expect(next.listName, 'Casa');
        expect(next.allDay, isTrue);
        expect(next.repeat.freq, RepeatFreq.mensual);
        expect(next.repeat.dayOfMonth, 19);
        expect(next.originDevice, 'pc-1');
        expect(next.updatedAt, utcMs(now));

        expect((await repo.byId('luz'))!.status, ReminderStatus.hecho);
        expect(await repo.byId(next.id), isNotNull);
        final active = await repo.watchActive().first;
        expect([for (final a in active) a.id], [next.id]);
      });

      test('mensual del 31: 31 ene → 28 feb → 31 mar', () async {
        var r = await repo.save(draft('Expensas', DateTime(2027, 1, 31, 9),
            type: ReminderType.factura, repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final dues = <DateTime>[];
        for (var i = 0; i < 3; i++) {
          r = (await repo.complete(r.id))!;
          dues.add(r.due);
        }
        expect(dues, [DateTime(2027, 2, 28, 9), DateTime(2027, 3, 31, 9), DateTime(2027, 4, 30, 9)]);
      });

      test('cumpleaños del 29 de febrero vuelve al 29 en el bisiesto', () async {
        var r = await repo.save(draft('Cumple de Leo', DateTime(2028, 2, 29),
            type: ReminderType.fecha, allDay: true, repeat: const RepeatRule(freq: RepeatFreq.anual)));
        now = DateTime(2028, 2, 29, 10);
        final dues = <DateTime>[];
        for (var i = 0; i < 4; i++) {
          r = (await repo.complete(r.id))!;
          dues.add(r.due);
        }
        expect(dues, [DateTime(2029, 2, 28), DateTime(2030, 2, 28), DateTime(2031, 2, 28), DateTime(2032, 2, 29)]);
      });

      test('medicina diaria atrasada: anota la de hoy y sigue mañana, sin crear otra', () async {
        final r = await repo.save(draft('Pastillas', DateTime(2026, 12, 8, 8),
            type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        expect(await repo.complete(r.id), isNull);
        expect((await repo.byId(r.id))!.due, DateTime(2026, 12, 13, 8));
        expect((await repo.watchDoses().first).single.at, DateTime(2026, 12, 12, 8));
        expect(await repo.allIncludingDeleted(), hasLength(1));
      });

      test('factura atrasada no saltea meses', () async {
        final r = await repo.save(draft('Gas', DateTime(2026, 10, 5),
            type: ReminderType.factura, allDay: true, repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final next = await repo.complete(r.id);
        expect(next!.due, DateTime(2026, 11, 5));
      });

      test('pasado el until: marca hecho y no crea otro', () async {
        final r = await repo.save(draft('Curso', DateTime(2026, 12, 12, 18),
            repeat: RepeatRule(freq: RepeatFreq.semanal, until: DateTime(2026, 12, 15))));
        expect(await repo.complete(r.id), isNull);
        expect((await repo.byId(r.id))!.status, ReminderStatus.hecho);
        expect(await repo.watchActive().first, isEmpty);
      });

      test('completar dos veces no duplica', () async {
        final r = await repo.save(draft('Regar', DateTime(2026, 12, 12, 9),
            repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        expect(await repo.complete(r.id), isNotNull);
        expect(await repo.complete(r.id), isNull);
        expect(await repo.watchActive().first, hasLength(1));
      });

      test('id desconocido o borrado devuelve null', () async {
        expect(await repo.complete('no-existe'), isNull);
        final r = await repo.save(draft('X', DateTime(2026, 12, 13)));
        await repo.delete(r.id);
        expect(await repo.complete(r.id), isNull);
      });
    });

    group('posponer', () {
      test('el ancla se guarda y se lee, y editar sin tocar la fecha la conserva', () async {
        final r = await repo.save(draft('Pastillas', DateTime(2026, 12, 13, 8),
            type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 9)));
        final read = (await repo.byId(r.id))!;
        expect(read.due, DateTime(2026, 12, 13, 9));
        expect(read.anchorDue, DateTime(2026, 12, 13, 8));
        expect(read.anchorAllDay, isFalse);
        await repo.save(read.copyWith(title: 'Pastillas azules'));
        expect((await repo.byId(r.id))!.anchorDue, DateTime(2026, 12, 13, 8));
        await repo.save(read.copyWith(due: DateTime(2026, 12, 13, 10), clearAnchor: true));
        expect((await repo.byId(r.id))!.anchorDue, isNull);
      });

      test('diaria de las 08:00 pospuesta 1 h y "Hecho": mañana a las 08:00', () async {
        now = DateTime(2026, 12, 13, 8, 5);
        final r = await repo.save(draft('Pastillas', DateTime(2026, 12, 13, 8),
            type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 9)));
        expect(await repo.complete(p.id), isNull);
        final next = (await repo.byId(p.id))!;
        expect(next.due, DateTime(2026, 12, 14, 8));
        expect(next.allDay, isFalse);
        expect(next.anchorDue, isNull);
        // Y la serie sigue a las 08:00.
        await repo.complete(p.id);
        expect((await repo.byId(p.id))!.due, DateTime(2026, 12, 15, 8));
      });

      test('varios pospuestos seguidos: el siguiente sale de la primera ancla', () async {
        now = DateTime(2026, 12, 13, 8, 5);
        var r = await repo.save(draft('Pastillas', DateTime(2026, 12, 13, 8),
            type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        r = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 9)));
        r = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 20)));
        await repo.complete(r.id);
        expect((await repo.byId(r.id))!.due, DateTime(2026, 12, 14, 8));
      });

      test('anual del 13/12 pospuesta a mañana: el siguiente es el 13/12 del año próximo', () async {
        now = DateTime(2026, 12, 13, 10);
        final r = await repo.save(draft('Cumple de mamá', DateTime(2026, 12, 13),
            type: ReminderType.fecha, allDay: true, repeat: const RepeatRule(freq: RepeatFreq.anual)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 14, 9)));
        now = DateTime(2026, 12, 14, 9, 30);
        final next = (await repo.complete(p.id))!;
        expect(next.due, DateTime(2027, 12, 13));
        expect(next.allDay, isTrue);
        expect(next.anchorDue, isNull);
      });

      test('"todo el día" pospuesto a una hora: el siguiente vuelve a ser de todo el día', () async {
        final r = await repo.save(draft('Luz', DateTime(2026, 12, 19),
            type: ReminderType.factura, allDay: true, repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 19, 20)));
        expect(p.allDay, isFalse);
        expect(p.anchorAllDay, isTrue);
        final next = (await repo.complete(p.id))!;
        expect(next.due, DateTime(2027, 1, 19));
        expect(next.allDay, isTrue);
        expect(next.repeat.dayOfMonth, 19);
      });

      test('semanal pospuesta al día siguiente sigue en su día', () async {
        // 2026-12-14 es lunes.
        final r = await repo.save(draft('Gimnasio', DateTime(2026, 12, 14, 19),
            repeat: const RepeatRule(freq: RepeatFreq.semanal)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 15, 19)));
        expect((await repo.complete(p.id))!.due, DateTime(2026, 12, 21, 19));
      });

      test('"Deshacer" de "Hecho" con ancla: vuelve pospuesto y completar de nuevo da lo mismo', () async {
        now = DateTime(2026, 12, 13, 8, 5);
        final r = await repo.save(draft('Pastillas', DateTime(2026, 12, 13, 8),
            type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 9)));
        await repo.complete(p.id);
        await repo.undoComplete(p.id);

        final back = (await repo.byId(p.id))!;
        expect(back.status, ReminderStatus.activo);
        expect(back.due, DateTime(2026, 12, 13, 9));
        expect(back.anchorDue, DateTime(2026, 12, 13, 8));
        expect(await repo.watchDoses().first, isEmpty);
        expect(await repo.watchActive().first, hasLength(1));

        await repo.complete(p.id);
        expect((await repo.byId(p.id))!.due, DateTime(2026, 12, 14, 8));
      });

      test('algo que no se repite: posponer solo mueve la fecha', () async {
        final r = await repo.save(draft('Llamar', DateTime(2026, 12, 13, 10)));
        final p = await repo.save(postponeOccurrence(r, DateTime(2026, 12, 13, 11)));
        expect(p.anchorDue, isNull);
        expect(await repo.complete(p.id), isNull);
        expect((await repo.byId(p.id))!.due, DateTime(2026, 12, 13, 11));
      });
    });

    group('undoComplete', () {
      Future<(Reminder, Reminder)> completedBill() async {
        final r = await repo.save(draft('Internet', DateTime(2026, 12, 28),
            id: 'net', type: ReminderType.factura, allDay: true,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final next = (await repo.complete(r.id))!;
        return (r, next);
      }

      Future<(Reminder, Reminder)> completedBill2() async {
        final r = await repo.save(draft('Luz', DateTime(2026, 12, 19),
            id: 'luz', type: ReminderType.factura, allDay: true,
            repeat: const RepeatRule(freq: RepeatFreq.mensual)));
        final next = (await repo.complete(r.id))!;
        return (r, next);
      }

      test('con createdNextId: vuelve a activo y borra el siguiente', () async {
        final (r, next) = await completedBill();
        now = DateTime(2026, 12, 12, 10, 1);
        await repo.undoComplete(r.id, createdNextId: next.id);

        final back = (await repo.byId(r.id))!;
        expect(back.status, ReminderStatus.activo);
        expect(back.updatedAt, utcMs(now));
        expect(await repo.byId(next.id), isNull);
        final active = await repo.watchActive().first;
        expect([for (final a in active) a.id], [r.id]);
        // El siguiente queda como lápida (la sincronización no lo revive).
        final tomb = (await repo.allIncludingDeleted()).firstWhere((x) => x.id == next.id);
        expect(tomb.deleted, isTrue);
      });

      test('sin createdNextId también encuentra el siguiente', () async {
        final (r, next) = await completedBill();
        await repo.undoComplete(r.id);
        expect((await repo.byId(r.id))!.status, ReminderStatus.activo);
        expect(await repo.byId(next.id), isNull);
        expect(await repo.watchActive().first, hasLength(1));
      });

      test('si el siguiente se editó, lo deja (con o sin createdNextId)', () async {
        final (r, next) = await completedBill();
        now = DateTime(2026, 12, 12, 10, 5);
        await repo.save(next.copyWith(title: 'Internet (fibra)'));
        await repo.undoComplete(r.id, createdNextId: next.id);
        expect((await repo.byId(r.id))!.status, ReminderStatus.activo);
        expect((await repo.byId(next.id))!.title, 'Internet (fibra)');
      });

      test('si el siguiente se pospuso o se completó, lo deja', () async {
        final (r, next) = await completedBill();
        now = DateTime(2026, 12, 12, 10, 5);
        await repo.save(postponeOccurrence(next, DateTime(2027, 1, 2)));
        await repo.undoComplete(r.id);
        expect(await repo.byId(next.id), isNotNull);

        final (r2, next2) = await completedBill2();
        await repo.complete(next2.id);
        await repo.undoComplete(r2.id);
        expect((await repo.byId(next2.id))!.status, ReminderStatus.hecho);
      });

      test('"Hecho" de nuevo no duplica el siguiente que quedó vivo', () async {
        final (r, next) = await completedBill();
        now = DateTime(2026, 12, 12, 10, 5);
        await repo.save(next.copyWith(title: 'Internet (fibra)'));
        await repo.undoComplete(r.id);
        expect(await repo.complete(r.id), isNull, reason: 'ya existe el de enero');
        final active = await repo.watchActive().first;
        expect([for (final a in active) a.id], [next.id]);
      });

      test('sin repetición: solo vuelve a activo', () async {
        final r = await repo.save(draft('Llamar', DateTime(2026, 12, 12, 15)));
        await repo.complete(r.id);
        await repo.undoComplete(r.id);
        expect((await repo.byId(r.id))!.status, ReminderStatus.activo);
        expect(await repo.watchAll().first, hasLength(1));
      });

      test('no borra un recordatorio ajeno pasado por error', () async {
        final other = await repo.save(draft('Ajeno', DateTime(2026, 12, 20)));
        final (r, _) = await completedBill();
        await repo.undoComplete(r.id, createdNextId: other.id);
        expect(await repo.byId(other.id), isNotNull);
      });

      test('completar, deshacer y completar de nuevo deja uno solo activo', () async {
        final (r, _) = await completedBill();
        await repo.undoComplete(r.id);
        final again = await repo.complete(r.id);
        expect(again, isNotNull);
        final active = await repo.watchActive().first;
        expect([for (final a in active) a.id], [again!.id]);
      });

      test('id desconocido no falla', () async {
        await repo.undoComplete('no-existe');
        await repo.undoComplete('no-existe', createdNextId: 'tampoco');
      });
    });
  });
}
