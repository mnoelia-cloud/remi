// SyncStore: lo que deben cumplir los dos repositorios (drift y en memoria).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/repository_rules.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/sync/merge.dart' show kMaxFutureStampMs;

import 'money_contract.dart';
import 'repository_contract.dart';

/// Pasa lo que cada lado no tiene, en los dos sentidos (como hará el protocolo).
Future<void> exchange(SyncStore a, SyncStore b) async {
  await b.applyRows(await a.rowsNewerThan(await b.versionVector()));
  await a.applyRows(await b.rowsNewerThan(await a.versionVector()));
}

/// Sincroniza hasta que los dos quedan iguales (máximo 4 vueltas) y lo comprueba.
Future<void> converge(SyncStore a, SyncStore b) async {
  for (var i = 0; i < 4; i++) {
    await exchange(a, b);
    if (await dump(a) == await dump(b)) return;
  }
  expect(await dump(a), await dump(b), reason: 'no convergieron');
}

/// Todas las filas (con sellos y origen) en texto, ordenadas.
Future<String> dump(SyncStore s) async {
  final rows = [for (final r in await s.exportAll()) jsonEncode(r.toJson())]..sort();
  return rows.join('\n');
}

Future<SyncRow> rowOf(SyncStore s, SyncKind kind, String id) async =>
    (await s.exportAll()).singleWhere((r) => r.kind == kind && r.id == id);

int ms(DateTime t) => t.millisecondsSinceEpoch;

void syncStoreContract(String name, StoreFactory create) {
  group('$name · sincronización', () {
    late DateTime ta, tb;
    late RemiStore a, b;
    final due = DateTime(2026, 12, 20, 9);

    setUp(() {
      ta = DateTime(2026, 12, 12, 10);
      tb = DateTime(2026, 12, 12, 10);
      a = create(deviceId: 'pc', clock: () => ta);
      b = create(deviceId: 'cel', clock: () => tb);
    });

    tearDown(() async {
      await a.close();
      await b.close();
    });

    Future<Reminder> reminder(RemiStore s, String id) async => (await s.byId(id))!;

    /// Los dos relojes se ponen en el más adelantado antes de sincronizar (en la
    /// vida real difieren menos de 5 minutos; con más, la fusión recorta los
    /// sellos del otro, como debe) y se sincroniza hasta que quedan iguales.
    Future<void> sync() async {
      final t = ta.isAfter(tb) ? ta : tb;
      ta = t;
      tb = t;
      await converge(a, b);
    }
    group('sellado por campo al guardar', () {
      test('solo los campos que cambiaron llevan el sello nuevo', () async {
        final r = await a.save(draft('Reunión', due, id: 'r1'));
        final t1 = ms(ta);
        ta = DateTime(2026, 12, 12, 10, 5);
        await a.save(r.copyWith(title: 'Reunión larga'));
        var row = await rowOf(a, SyncKind.reminder, 'r1');
        expect(row.stamps['title'], ms(ta));
        expect(row.stamps['due'], t1);
        expect(row.stamps['notes'], t1);
        expect(row.stamps['deleted'], t1);
        expect(row.updatedAt, ms(ta));
        expect(row.originDevice, 'pc');

        ta = DateTime(2026, 12, 12, 10, 9);
        await a.delete('r1');
        row = await rowOf(a, SyncKind.reminder, 'r1');
        expect(row.stamps['deleted'], ms(ta));
        expect(row.fields['deleted'], isTrue);
        expect(row.stamps['title'], ms(ta), reason: 'el borrado vació el título');
        expect(row.stamps['due'], t1, reason: 'lo que no es contenido no se toca');
      });

      test('guardar sin cambios no mueve ningún sello de campo', () async {
        final r = await a.save(draft('Igual', due, id: 'r1'));
        final before = (await rowOf(a, SyncKind.reminder, 'r1')).stamps;
        ta = DateTime(2026, 12, 12, 11);
        await a.save(r);
        expect((await rowOf(a, SyncKind.reminder, 'r1')).stamps, before);
      });

      test('dos cambios del mismo campo en el mismo milisegundo: el último sigue ganando', () async {
        final r = await a.save(draft('Uno', due, id: 'r1'));
        await a.save(r.copyWith(title: 'Dos'));
        await a.save(r.copyWith(title: 'Tres'));
        final row = await rowOf(a, SyncKind.reminder, 'r1');
        expect(row.fields['title'], 'Tres');
        expect(row.stamps['title']!, greaterThan(ms(ta)));
        // Un dispositivo con lo viejo (mismo ms) no lo pisa.
        await b.applyRows([await rowOf(a, SyncKind.reminder, 'r1')]);
        await a.applyRows(await b.exportAll());
        expect((await reminder(a, 'r1')).title, 'Tres');
      });

      test('personas y pagos también se sellan por campo', () async {
        await a.savePerson(const Person(id: 'c', name: 'Carla', phone: '1'));
        await a.save(debt('d', person: 'c'));
        final t1 = ms(ta);
        ta = DateTime(2026, 12, 12, 11);
        await a.savePerson(const Person(id: 'c', name: 'Carla', phone: '2'));
        var p = await rowOf(a, SyncKind.person, 'c');
        expect(p.stamps['phone'], ms(ta));
        expect(p.stamps['name'], t1);

        await a.addPayment(payment('d', 5000, id: 'p1'));
        ta = DateTime(2026, 12, 12, 12);
        await a.deletePayment('p1');
        final pay = await rowOf(a, SyncKind.payment, 'p1');
        expect(pay.stamps['deleted'], ms(ta));
        expect(pay.stamps['reminderId'], ms(DateTime(2026, 12, 12, 11)));
      });
    });

    group('fusión entre dos dispositivos', () {
      test('campos distintos se juntan; el mismo campo gana el más reciente', () async {
        await a.save(draft('Reunión', due, id: 'r1'));
        await sync();
        expect((await reminder(b, 'r1')).title, 'Reunión');

        ta = DateTime(2026, 12, 12, 10, 5);
        await a.save((await reminder(a, 'r1')).copyWith(title: 'Reunión 2'));
        tb = DateTime(2026, 12, 12, 10, 6);
        await b.save((await reminder(b, 'r1')).copyWith(notes: 'sala 3'));
        await sync();
        for (final s in [a, b]) {
          final r = await reminder(s, 'r1');
          expect(r.title, 'Reunión 2');
          expect(r.notes, 'sala 3');
        }

        ta = DateTime(2026, 12, 12, 10, 10);
        await a.save((await reminder(a, 'r1')).copyWith(title: 'Desde la PC'));
        tb = DateTime(2026, 12, 12, 10, 11);
        await b.save((await reminder(b, 'r1')).copyWith(title: 'Desde el cel'));
        await sync();
        expect((await reminder(a, 'r1')).title, 'Desde el cel');
        expect((await reminder(b, 'r1')).title, 'Desde el cel');
      });

      test('el que edita antes pero sincroniza después no pisa lo más nuevo', () async {
        await a.save(draft('Base', due, id: 'r1'));
        await sync();
        tb = DateTime(2026, 12, 12, 10, 1);
        await b.save((await reminder(b, 'r1')).copyWith(title: 'Viejo'));
        ta = DateTime(2026, 12, 12, 10, 30);
        await a.save((await reminder(a, 'r1')).copyWith(title: 'Nuevo'));
        await sync();
        expect((await reminder(b, 'r1')).title, 'Nuevo');
      });

      test('borrar en uno y editar en otro: el borrado se mantiene; el contenido lo decide el sello', () async {
        await a.save(draft('Base', due, id: 'r1'));
        await a.save(draft('Otro', due, id: 'r2'));
        await sync();
        ta = DateTime(2026, 12, 12, 11);
        await a.delete('r1');
        tb = DateTime(2026, 12, 12, 11, 5);
        await b.save((await reminder(b, 'r1')).copyWith(title: 'Editado'));
        // Al revés en el otro: edita la PC, borra el celular.
        ta = DateTime(2026, 12, 12, 11, 6);
        await a.save((await reminder(a, 'r2')).copyWith(title: 'Editado 2'));
        tb = DateTime(2026, 12, 12, 11, 10);
        await b.delete('r2');
        await sync();
        for (final s in [a, b]) {
          expect(await s.byId('r1'), isNull);
          expect(await s.byId('r2'), isNull);
          final all = await s.allIncludingDeleted();
          expect(all.firstWhere((r) => r.id == 'r1').title, 'Editado');
          expect(all.firstWhere((r) => r.id == 'r2').title, '', reason: 'el borrado más nuevo vació el título');
          expect(all.every((r) => r.deleted), isTrue);
        }
      });

      test('borrar una persona viaja y desvincula sus deudas en los dos', () async {
        await a.savePerson(const Person(id: 'c', name: 'Carla'));
        await a.save(debt('d', person: 'c'));
        await sync();
        expect((await b.personById('c'))!.name, 'Carla');
        tb = DateTime(2026, 12, 12, 12);
        await b.deletePerson('c');
        await sync();
        expect(await a.personById('c'), isNull);
        expect((await reminder(a, 'd')).personId, isNull);
      });

      test('"Hecho" en los dos lados no duplica el siguiente', () async {
        await a.save(draft('Regar', DateTime(2026, 12, 12, 9), id: 'r1', repeat: const RepeatRule(freq: RepeatFreq.diaria)));
        await sync();
        ta = DateTime(2026, 12, 12, 11);
        await a.complete('r1');
        await sync();
        tb = DateTime(2026, 12, 12, 12);
        expect(await b.complete('r1'), isNull, reason: 'ya está hecho');
        await sync();
        expect((await a.allIncludingDeleted()), hasLength(2));
        expect((await b.allIncludingDeleted()), hasLength(2));
      });

      test('las preferencias locales y los dispositivos no se sincronizan', () async {
        await a.writeSetting(kSettingHideAmounts, 'si');
        await a.save(draft('X', due, id: 'r1'));
        await sync();
        expect(await b.readSetting(kSettingHideAmounts), isNull);
        expect((await a.exportAll()).map((r) => r.kind).toSet(), {SyncKind.reminder});
        expect(await b.readSetting(kSettingHideAmounts), isNull);
      });
    });

    group('aplicar filas', () {
      test('cuenta enviadas y aplicadas; repetir no aplica nada', () async {
        await a.save(draft('X', due, id: 'r1'));
        await a.savePerson(const Person(id: 'c', name: 'Carla'));
        final rows = await a.exportAll();
        final first = await b.applyRows(rows);
        expect((first.sent, first.applied), (2, 2));
        final again = await b.applyRows(rows);
        expect((again.sent, again.applied), (2, 0));
        expect(await dump(a), await dump(b));
        // La misma fila dos veces en el lote cuenta una sola vez.
        final c = create(deviceId: 'otro', clock: () => ta);
        final dup = await c.applyRows([rows.first, rows.first]);
        expect((dup.sent, dup.applied), (2, 1));
        await c.close();
      });

      test('una fila inválida no deja nada guardado (todo o nada)', () async {
        await a.save(draft('Bien', due, id: 'r1'));
        final good = await rowOf(a, SyncKind.reminder, 'r1');
        final bad = SyncRow(
          kind: SyncKind.reminder,
          id: 'r2',
          fields: {...good.fields, 'due': 'no es una fecha'},
          stamps: good.stamps,
          originDevice: 'x',
        );
        final missing = SyncRow(kind: SyncKind.payment, id: 'p', fields: const {}, stamps: const {}, originDevice: 'x');
        await expectLater(b.applyRows([good, bad]), throwsFormatException);
        await expectLater(b.applyRows([good, missing]), throwsFormatException);
        expect(await b.exportAll(), isEmpty);
      });

      test('avisa a los watch', () async {
        await a.save(draft('X', due, id: 'r1'));
        await a.savePerson(const Person(id: 'c', name: 'Carla'));
        final counts = <int>[];
        final people = <int>[];
        final s1 = b.watchAll().listen((l) => counts.add(l.length));
        final s2 = b.watchPeople().listen((l) => people.add(l.length));
        await pumpEventQueue(times: 50);
        expect((counts.last, people.last), (0, 0));
        await b.applyRows(await a.exportAll());
        await pumpEventQueue(times: 200);
        expect((counts.last, people.last), (1, 1));
        await s1.cancel();
        await s2.cancel();
      });

      test('un sello en el futuro (reloj mal puesto) se recorta a 5 minutos', () async {
        await a.save(draft('X', due, id: 'r1'));
        final row = await rowOf(a, SyncKind.reminder, 'r1');
        final future = ms(tb) + const Duration(days: 30).inMilliseconds;
        await b.applyRows([
          SyncRow(kind: row.kind, id: row.id, fields: row.fields, stamps: {for (final f in row.fields.keys) f: future}, originDevice: 'loco'),
        ]);
        final stored = await rowOf(b, SyncKind.reminder, 'r1');
        expect(stored.updatedAt, ms(tb) + kMaxFutureStampMs);
        // Un cambio real hecho después de ese margen lo supera.
        tb = tb.add(const Duration(minutes: 6));
        await b.save((await reminder(b, 'r1')).copyWith(title: 'Real'));
        final after = await rowOf(b, SyncKind.reminder, 'r1');
        expect(after.stamps['title']!, greaterThan(stored.stamps['title']!));
      });

      test('un pago que llega sin su deuda se guarda y se completa cuando llega la deuda', () async {
        await a.save(debt('d', amount: 30000));
        await a.addPayment(payment('d', 10000, id: 'p1'));
        final rows = await a.exportAll();
        await b.applyRows(rows.where((r) => r.kind == SyncKind.payment).toList());
        expect(await b.byId('d'), isNull);
        expect((await b.exportAll()).single.id, 'p1');
        await b.applyRows(rows.where((r) => r.kind == SyncKind.reminder).toList());
        expect(balanceCents(await reminder(b, 'd'), await b.watchPayments(reminderId: 'd').first), 20000);
      });
    });

    group('relojes desfasados y respaldo (el vector no pierde cambios)', () {
      test('el reloj de uno va 2 minutos adelantado: nada queda sin mandar', () async {
        await a.save(draft('R', due, id: 'r'));
        await a.save(draft('S', due, id: 's'));
        await sync();
        ta = DateTime(2026, 12, 12, 10);
        tb = DateTime(2026, 12, 12, 10, 2); // B va 2 minutos adelantado
        await b.save((await reminder(b, 'r')).copyWith(notes: 'y de B'));
        await exchange(a, b);
        ta = DateTime(2026, 12, 12, 10, 0, 30);
        await a.save((await reminder(a, 'r')).copyWith(title: 'x de A'));
        ta = DateTime(2026, 12, 12, 10, 1);
        await a.save((await reminder(a, 's')).copyWith(title: 'S editada en A'));
        await exchange(a, b);
        expect((await reminder(b, 's')).title, 'S editada en A');
        expect((await reminder(b, 'r')).title, 'x de A');
        expect((await reminder(a, 'r')).notes, 'y de B');
        await exchange(a, b);
        expect(await dump(a), await dump(b));
      });

      test('restaurar un respaldo (fusión) con ediciones locales pendientes y luego sincronizar', () async {
        await a.save(draft('R', due, id: 'r'));
        await sync();
        ta = DateTime(2026, 12, 12, 10, 1);
        await a.save((await reminder(a, 'r')).copyWith(title: 'pendiente en A'));
        tb = DateTime(2026, 12, 12, 10, 2);
        await b.save((await reminder(b, 'r')).copyWith(notes: 'de B'));
        for (var i = 0; i < 5; i++) {
          tb = DateTime(2026, 12, 12, 10, 3 + i);
          await b.save(draft('Otra $i', due, id: 'o$i'));
        }
        // El respaldo es lo que B exportó; A lo restaura por fusión.
        await a.applyRows(await b.exportAll());
        expect((await reminder(a, 'r')).notes, 'de B');
        expect((await reminder(a, 'r')).title, 'pendiente en A');
        await exchange(a, b);
        expect((await reminder(b, 'r')).title, 'pendiente en A');
        await sync();
        expect(await dump(a), await dump(b));
      });

      test('un sello propio en el futuro no se exporta ni gana: se recorta a 5 minutos', () async {
        ta = DateTime(2026, 12, 12, 12);
        await a.save(draft('X', due, id: 'r'));
        ta = DateTime(2026, 12, 12, 10);
        final row = (await a.exportAll()).single;
        expect(row.stamps.values.every((s) => s <= ms(ta) + kMaxFutureStampMs), isTrue);
        // Y un cambio local nuevo no queda atrás del sello futuro anterior.
        await a.save((await reminder(a, 'r')).copyWith(title: 'Hoy'));
        expect((await rowOf(a, SyncKind.reminder, 'r')).stamps['title'], ms(ta));
      });
    });

    group('las lápidas no guardan contenido', () {
      test('borrar vacía título, notas, monto, persona y nombres, con sello', () async {
        await a.savePerson(const Person(id: 'c', name: 'Carla', phone: '1155', notes: 'amiga'));
        await a.save(debt('d', person: 'c', amount: 30000).copyWith(notes: 'secreto'));
        await a.addPayment(payment('d', 5000, id: 'p1', note: 'cuota'));
        ta = DateTime(2026, 12, 12, 11);
        await a.deletePayment('p1');
        await a.delete('d');
        await a.deletePerson('c');
        final rows = await a.exportAll();
        final text = jsonEncode([for (final r in rows) r.toJson()]);
        for (final secret in ['Carla', '1155', 'amiga', 'secreto', 'cuota', '30000', '5000']) {
          expect(text.contains(secret), isFalse, reason: secret);
        }
        final d = rows.singleWhere((r) => r.id == 'd');
        expect(d.fields['deleted'], isTrue);
        expect(d.fields['title'], '');
        expect(d.stamps['title'], ms(ta));
        expect(d.stamps['amountCents'], ms(ta));
        final other = create(deviceId: 'x', clock: () => ta);
        await other.applyRows(rows);
        expect(await dump(other), await dump(a));
        await other.close();
      });

      test('"Deshacer" de borrar guarda de nuevo lo que tenía quien llama', () async {
        final r = await a.save(debt('d', amount: 30000));
        await a.delete('d');
        ta = DateTime(2026, 12, 12, 11);
        await a.save(r.copyWith(deleted: false));
        final back = (await reminder(a, 'd'));
        expect((back.title, back.amountCents, back.deleted), ('d', 30000, false));
      });
    });

    group('versión y filas nuevas', () {
      test('versionVector: sello más alto por dispositivo, con borrados', () async {
        ta = DateTime(2026, 12, 12, 10);
        await a.save(draft('X', due, id: 'r1'));
        ta = DateTime(2026, 12, 12, 11);
        await a.save(draft('Y', due, id: 'r2'));
        ta = DateTime(2026, 12, 12, 11, 30);
        await a.delete('r2');
        tb = DateTime(2026, 12, 12, 9);
        await b.save(draft('Z', due, id: 'r3'));
        ta = tb = DateTime(2026, 12, 12, 11, 31);
        await exchange(a, b);
        expect(await a.versionVector(), {'pc': ms(DateTime(2026, 12, 12, 11, 30)), 'cel': ms(DateTime(2026, 12, 12, 9))});
        expect(await a.versionVector(), await b.versionVector());
      });

      test('rowsNewerThan manda todo (el vector no filtra) y aplicar solo cambia lo nuevo', () async {
        await a.save(draft('X', due, id: 'r1'));
        expect(await a.rowsNewerThan({}), hasLength(1));
        await sync();
        ta = DateTime(2026, 12, 12, 11);
        await a.save(draft('Y', due, id: 'r2'));
        final news = await a.rowsNewerThan(await b.versionVector());
        expect(news.map((r) => r.id), contains('r2'));
        expect(news, hasLength(2));
        final applied = await b.applyRows(news);
        expect(applied.applied, 1);
      });
    });

    group('el saldo manda sobre el estado de la deuda', () {
      test('pagos que llegan sin el estado: la deuda activa se completa', () async {
        await a.save(debt('d', amount: 30000));
        await sync();
        ta = DateTime(2026, 12, 12, 11);
        await a.addPayment(payment('d', 30000, id: 'p1'));
        final rows = await a.exportAll();
        await b.applyRows(rows.where((r) => r.kind == SyncKind.payment).toList());
        expect((await reminder(b, 'd')).status, ReminderStatus.hecho);
        await sync();
        expect((await reminder(a, 'd')).status, ReminderStatus.hecho);
      });

      test('el monto sube en un lado mientras en el otro se salda: queda activa con saldo', () async {
        await a.save(debt('d', amount: 30000));
        await a.addPayment(payment('d', 10000, id: 'p1'));
        await sync();
        ta = DateTime(2026, 12, 12, 10, 10);
        await a.addPayment(payment('d', 20000, id: 'p2'));
        expect((await reminder(a, 'd')).status, ReminderStatus.hecho);
        tb = DateTime(2026, 12, 12, 10, 11);
        await b.save((await reminder(b, 'd')).copyWith(amountCents: 50000));
        await sync();
        for (final s in [a, b]) {
          final d = await reminder(s, 'd');
          expect(d.amountCents, 50000);
          expect(d.status, ReminderStatus.activo);
          expect(balanceCents(d, await s.watchPayments(reminderId: 'd').first), 20000);
        }
      });

      test('borrar el pago que saldó la deuda la reabre en el otro lado', () async {
        await a.save(debt('d', amount: 30000));
        await a.addPayment(payment('d', 30000, id: 'p1'));
        await sync();
        expect((await reminder(b, 'd')).status, ReminderStatus.hecho);
        // Solo viaja el borrado del pago, no la reapertura.
        tb = DateTime(2026, 12, 12, 12);
        await b.deletePayment('p1');
        final onlyPayment = (await b.exportAll()).where((r) => r.kind == SyncKind.payment).toList();
        await a.applyRows(onlyPayment);
        expect((await reminder(a, 'd')).status, ReminderStatus.activo);
        await sync();
      });

      test('subir el monto de una deuda hecha no la reabre (igual que al guardar)', () async {
        await a.save(debt('d', amount: 30000));
        await a.addPayment(payment('d', 30000, id: 'p1'));
        await sync();
        tb = DateTime(2026, 12, 12, 11);
        await b.save((await reminder(b, 'd')).copyWith(amountCents: 60000));
        await sync();
        expect((await reminder(a, 'd')).status, ReminderStatus.hecho);
      });
    });

    group('Payment.fromComplete viaja con el pago', () {
      test('"Hecho" en uno y "Deshacer" en el otro', () async {
        await a.save(debt('d', amount: 30000));
        await a.addPayment(payment('d', 10000, id: 'p1'));
        await sync();

        ta = DateTime(2026, 12, 12, 11);
        await a.complete('d');
        await sync();
        final settled = (await b.watchPayments(reminderId: 'd').first).singleWhere((p) => p.fromComplete);
        expect(settled.amountCents, 20000);
        expect((await reminder(b, 'd')).status, ReminderStatus.hecho);

        tb = DateTime(2026, 12, 12, 12);
        await b.undoComplete('d');
        await sync();
        expect((await reminder(a, 'd')).status, ReminderStatus.activo);
        final left = await a.watchPayments(reminderId: 'd').first;
        expect(left.map((p) => p.id), ['p1']);
        expect(balanceCents(await reminder(a, 'd'), left), 20000);
      });
    });
  });
}
