import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:timezone/timezone.dart' as tz;

import 'fakes.dart';

void main() {
  // Antes de declarar los grupos: algunos usan zonas al armarse.
  initTimeZones();

  final now = DateTime(2026, 12, 13, 12);

  List<Notice> plan(
    List<Reminder> items, {
    int maxTotal = 150,
    Map<String, int> snoozed = const {},
    bool detailed = false,
    tz.Location? location,
  }) =>
      planNotices(
        reminders: items,
        now: now,
        location: location ?? buenosAires,
        maxTotal: maxTotal,
        snoozedAtMs: snoozed,
        detailed: detailed,
      );

  group('planNotices', () {
    test('una tarea dentro de 2 horas da un aviso a esa hora', () {
      final notices = plan([reminder('t1', due: DateTime(2026, 12, 13, 14))]);
      expect(notices, hasLength(1));
      final n = notices.single;
      expect(NotificationIds.isAlert(n.id), isTrue);
      expect(n.at, tz.TZDateTime(buenosAires, 2026, 12, 13, 14));
      expect(n.at!.toUtc(), DateTime.utc(2026, 12, 13, 17));
      expect(n.occurrence, DateTime(2026, 12, 13, 14));
      expect(n.payload, NotificationPayloads.view('t1', DateTime(2026, 12, 13, 14)));
      expect(parseNotificationResponse(payload: n.payload)!.occurrence, DateTime(2026, 12, 13, 14));
      expect(n.style, NoticeStyle.alert);
      expect(n.reminderId, 't1');
      expect(n.current, isTrue);
      expect(n.sensitive, isFalse);
      expect('${n.title}${n.body}', isNot(contains('Algo privado')));
    });

    test('ignora lo pasado, lo que falta muy poco y lo no activo', () {
      final notices = plan([
        reminder('pasado', due: DateTime(2026, 12, 13, 11)),
        reminder('yaCasi', due: now.add(const Duration(seconds: 2))),
        reminder('hecho', due: DateTime(2026, 12, 13, 15), status: ReminderStatus.hecho),
        reminder('ok', due: DateTime(2026, 12, 13, 15)),
      ]);
      expect([for (final n in notices) n.reminderId], ['ok']);
    });

    test('tope total: se queda con los más próximos, en orden', () {
      final items = [
        for (var i = 0; i < 30; i++) reminder('r$i', due: DateTime(2026, 12, 14 + i, 10)),
      ];
      final notices = plan(items, maxTotal: 5);
      expect(notices, hasLength(5));
      expect([for (final n in notices) n.reminderId], ['r0', 'r1', 'r2', 'r3', 'r4']);
      for (var i = 1; i < notices.length; i++) {
        expect(notices[i].at!.isAfter(notices[i - 1].at!), isTrue);
      }
    });

    test('ids estables entre llamadas y sin importar el orden', () {
      final items = [
        reminder('a', type: ReminderType.fecha, due: DateTime(2026, 12, 20, 15)),
        reminder('b', type: ReminderType.factura, due: DateTime(2026, 12, 18, 10)),
        reminder('c', due: DateTime(2026, 12, 13, 18)),
      ];
      final first = {for (final n in plan(items)) n.id: n.atMs};
      final second = {for (final n in plan(items.reversed.toList())) n.id: n.atMs};
      expect(second, first);
      expect(first.length, 5); // fecha 2 + factura 2 + tarea 1
    });

    test('no duplica un aviso que cae junto a uno pospuesto', () {
      final r = reminder('m', type: ReminderType.medicina, due: DateTime(2026, 12, 13, 14));
      final snoozeMs = tz.TZDateTime(buenosAires, 2026, 12, 13, 14).millisecondsSinceEpoch + 30000;
      expect(plan([r], snoozed: {'m': snoozeMs}), isEmpty);
      expect(plan([r], snoozed: {'otro': snoozeMs}), hasLength(1));
    });

    test('el pospuesto de una toma no tapa el aviso de otra a la misma hora', () {
      final r = reminder('m', type: ReminderType.medicina, due: DateTime(2026, 12, 13, 14));
      final at = tz.TZDateTime(buenosAires, 2026, 12, 13, 14).millisecondsSinceEpoch;
      List<Notice> withSnoozeOf(DateTime occurrence) => planNotices(
            reminders: [r],
            now: now,
            location: buenosAires,
            snoozedAtMs: {'m': at},
            snoozedOccurrences: {'m': occurrence},
          );
      expect(withSnoozeOf(DateTime(2026, 12, 13, 8)), hasLength(1));
      expect(withSnoozeOf(DateTime(2026, 12, 13, 14)), isEmpty);
    });

    test('toma pospuesta a la hora de otra: dos avisos con ids y tomas distintas', () {
      final r = reminder('m', type: ReminderType.medicina, due: DateTime(2026, 12, 13, 8))
          .copyWith(doseTimes: [480, 840], anchorDue: DateTime(2026, 12, 13, 8), due: DateTime(2026, 12, 13, 14));
      final at14 = [
        for (final n in plan([r]))
          if (n.at == tz.TZDateTime(buenosAires, 2026, 12, 13, 14)) n,
      ];
      expect([for (final n in at14) n.occurrence], [DateTime(2026, 12, 13, 8), DateTime(2026, 12, 13, 14)]);
      expect({for (final n in at14) n.id}, hasLength(2));
      expect([for (final n in at14) n.current], [true, false]);
      // El de la pospuesta conserva el id que tenía.
      expect(
        at14.first.id,
        NotificationIds.alertId(
            PlannedAlert(reminderId: 'm', at: DateTime(2026, 12, 13, 14), kind: AlertKind.vencimiento)),
      );
    });

    test('modo detallado: texto con título y marcado como sensible', () {
      final n = plan([reminder('t', title: 'Llamar al banco', due: DateTime(2026, 12, 13, 14))],
              detailed: true)
          .single;
      expect(n.title, 'Llamar al banco');
      expect(n.sensitive, isTrue);
    });

    test('hora de pared en la zona local, también con cambio de horario', () {
      final madrid = tz.getLocation('Europe/Madrid');
      final notices = plan([
        reminder('inv', due: DateTime(2027, 1, 10, 9)),
        reminder('ver', due: DateTime(2027, 7, 10, 9)),
      ], location: madrid);
      final byId = {for (final n in notices) n.reminderId: n.at!};
      expect(byId['inv']!.toUtc(), DateTime.utc(2027, 1, 10, 8));
      expect(byId['ver']!.toUtc(), DateTime.utc(2027, 7, 10, 7));
    });

    test('en algo que se repite, solo los del vencimiento actual son "current"', () {
      final r = reminder(
        'f',
        type: ReminderType.factura,
        due: DateTime(2026, 12, 20, 10),
        repeat: const RepeatRule(freq: RepeatFreq.mensual),
      );
      final notices = plan([r]);
      final current = notices.where((n) => n.current).map((n) => n.at!.day).toList();
      expect(current, [17, 20]);
      expect(notices.where((n) => !n.current), isNotEmpty);
      // El de 3 días antes del mes siguiente habla de ese vencimiento.
      final nextAntes = notices.firstWhere((n) => !n.current);
      expect(nextAntes.at!.month, 1);
      expect(nextAntes.body, 'Vence en 3 días');
      // Y lleva el vencimiento de enero en el payload (para "Hecho").
      expect(nextAntes.occurrence, DateTime(2027, 1, 20, 10));
      expect(parseNotificationResponse(actionId: 'hecho', payload: nextAntes.payload)!.occurrence,
          DateTime(2027, 1, 20, 10));
    });

    test('algo que se repite seguido avisa unas 2 semanas, no solo 8 veces', () {
      final diaria = reminder(
        'med',
        type: ReminderType.medicina,
        due: DateTime(2026, 12, 13, 20),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
      );
      // Hoy a las 12:00: del 13 al 26 a las 20:00 (el 27 a las 20:00 ya pasa
      // las 2 semanas).
      final notices = plan([diaria]);
      expect(notices, hasLength(14));
      final last = notices.last.at!;
      expect(DateTime(last.year, last.month, last.day), DateTime(2026, 12, 26));
      // Tres veces por día: también dos semanas, con su propio tope.
      final tresPorDia = reminder(
        'tres',
        type: ReminderType.medicina,
        due: DateTime(2026, 12, 13, 20),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
        offsets: const [0, -240, -480],
      );
      final many = plan([tresPorDia]);
      expect(many.length, lessThanOrEqualTo(45));
      expect(many.length, greaterThanOrEqualTo(40));
    });

    test('lo que avisa poco sigue con 8, y el tope total manda', () {
      final mensual = reminder(
        'f',
        type: ReminderType.factura,
        due: DateTime(2026, 12, 20, 10),
        repeat: const RepeatRule(freq: RepeatFreq.mensual),
      );
      expect(plan([mensual]), hasLength(8));
      final diarias = [
        for (var i = 0; i < 20; i++)
          reminder('d$i',
              type: ReminderType.medicina,
              due: DateTime(2026, 12, 13, 13 + i % 10),
              repeat: const RepeatRule(freq: RepeatFreq.diaria)),
      ];
      final notices = plan(diarias);
      expect(notices, hasLength(150));
      // Se quedan los más próximos.
      final first = notices.first.at!;
      expect(first, tz.TZDateTime(buenosAires, 2026, 12, 13, 13));
    });
  });

  group('occurrenceDueFor', () {
    test('insistir pertenece al vencimiento actual', () {
      final r = reminder('d', type: ReminderType.meDeben, due: DateTime(2026, 12, 1, 9));
      final a = PlannedAlert(reminderId: 'd', at: DateTime(2026, 12, 13, 9), kind: AlertKind.insistir);
      expect(occurrenceDueFor(r, a), r.due);
    });

    test('una medicina diaria: el aviso de mañana es de mañana', () {
      final r = reminder(
        'm',
        type: ReminderType.medicina,
        due: DateTime(2026, 12, 13, 8),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
      );
      final a = PlannedAlert(
        reminderId: 'm',
        at: DateTime(2026, 12, 14, 8),
        kind: AlertKind.vencimiento,
      );
      expect(occurrenceDueFor(r, a), DateTime(2026, 12, 14, 8));
    });

    test('medicina pospuesta: la actual es la toma del ancla y las siguientes salen de ella', () {
      final r = Reminder(
        id: 'p',
        type: ReminderType.medicina,
        title: '',
        due: DateTime(2026, 12, 13, 22), // pospuesta desde las 20:00
        anchorDue: DateTime(2026, 12, 13, 20),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
        updatedAt: DateTime.utc(2026),
      );
      PlannedAlert at(DateTime t) =>
          PlannedAlert(reminderId: 'p', at: t, kind: AlertKind.vencimiento);
      expect(occurrenceDueFor(r, at(DateTime(2026, 12, 13, 22))), DateTime(2026, 12, 13, 20));
      expect(occurrenceDueFor(r, at(DateTime(2026, 12, 14, 20))), DateTime(2026, 12, 14, 20));
      final notices = plan([r]);
      expect(notices.first.current, isTrue);
      expect(notices.first.occurrence, DateTime(2026, 12, 13, 20));
      expect(notices[1].occurrence, DateTime(2026, 12, 14, 20));
    });

    test('factura mensual pospuesta: el aviso de enero nombra el 15 (ancla), no el 18', () {
      final r = Reminder(
        id: 'luz',
        type: ReminderType.factura,
        title: '',
        due: DateTime(2026, 12, 18, 10), // pospuesta del 15 al 18
        anchorDue: DateTime(2026, 12, 15, 10),
        repeat: const RepeatRule(freq: RepeatFreq.mensual),
        updatedAt: DateTime.utc(2026),
      );
      final antesEnero = PlannedAlert(
          reminderId: 'luz', at: DateTime(2027, 1, 12, 10), kind: AlertKind.antes);
      expect(occurrenceDueFor(r, antesEnero), DateTime(2027, 1, 15, 10));
      final notices = plan([r]);
      final enero = notices.firstWhere((n) => n.at!.month == 1 && n.at!.day == 12);
      expect(enero.occurrence, DateTime(2027, 1, 15, 10));
      expect(enero.body, 'Vence en 3 días');
      expect(enero.current, isFalse);
      // La pospuesta sí es la actual, a su nueva hora.
      final actual = notices.firstWhere((n) => n.occurrence == DateTime(2026, 12, 18, 10));
      expect(actual.current, isTrue);
    });
  });

  group('reconcile', () {
    tz.TZDateTime at(int day, int hour) => tz.TZDateTime(buenosAires, 2026, 12, day, hour);
    final nowMs = tz.TZDateTime(buenosAires, 2026, 12, 13, 12).millisecondsSinceEpoch;

    Notice notice(int id, tz.TZDateTime when, {String body = 'Para ahora', String r = 'r1'}) =>
        Notice(
          id: id,
          at: when,
          title: 'Tienes un recordatorio',
          body: body,
          payload: 'remi:ver:$r',
          style: NoticeStyle.alert,
          reminderId: r,
          current: true,
        );

    test('registro vacío: programa todo y no cancela nada', () {
      final desired = [notice(0x10000001, at(13, 14)), notice(0x10000002, at(14, 9))];
      final p = reconcile(desired: desired, ledger: {}, nowMs: nowMs, activeIds: {'r1'});
      expect(p.schedule, desired);
      expect(p.cancel, isEmpty);
      expect(p.kept, 0);
    });

    test('lo que no cambió no se toca', () {
      final desired = [notice(0x10000001, at(13, 14))];
      final ledger = {for (final n in desired) n.id: LedgerEntry.of(n)};
      final p = reconcile(
        desired: desired,
        ledger: ledger,
        nowMs: nowMs,
        activeIds: {'r1'},
        pendingIds: {0x10000001},
      );
      expect(p.schedule, isEmpty);
      expect(p.cancel, isEmpty);
      expect(p.kept, 1);
      expect(p.ledger, ledger);
    });

    test('si cambió el texto, cancela y vuelve a programar', () {
      final old = notice(0x10000001, at(13, 14));
      final updated = notice(0x10000001, at(13, 14), body: 'Para hoy a las 14:00');
      final p = reconcile(
        desired: [updated],
        ledger: {old.id: LedgerEntry.of(old)},
        nowMs: nowMs,
        activeIds: {'r1'},
      );
      expect(p.cancel, [old.id]);
      expect(p.schedule, [updated]);
    });

    test('cancela lo futuro que ya no hace falta, pero no lo que ya sonó', () {
      final future = notice(0x10000003, at(14, 9));
      final past = notice(0x10000004, at(13, 8));
      final p = reconcile(
        desired: const [],
        ledger: {future.id: LedgerEntry.of(future), past.id: LedgerEntry.of(past)},
        nowMs: nowMs,
        activeIds: {},
      );
      expect(p.cancel, [future.id]);
      expect(p.ledger, isEmpty);
    });

    test('pospuestos: siguen si el recordatorio sigue activo', () {
      final snooze = LedgerEntry(
        reminderId: 'r1',
        atMs: at(13, 13).millisecondsSinceEpoch,
        snooze: true,
        current: true,
      );
      final id = NotificationIds.snoozeId('r1');
      final kept = reconcile(desired: const [], ledger: {id: snooze}, nowMs: nowMs, activeIds: {'r1'});
      expect(kept.cancel, isEmpty);
      expect(kept.ledger[id], snooze);
      final gone = reconcile(desired: const [], ledger: {id: snooze}, nowMs: nowMs, activeIds: {});
      expect(gone.cancel, [id]);
      expect(gone.ledger, isEmpty);
    });

    test('si el sistema perdió un aviso (reinicio), lo vuelve a programar', () {
      final n = notice(0x10000001, at(13, 14));
      final p = reconcile(
        desired: [n],
        ledger: {n.id: LedgerEntry.of(n)},
        nowMs: nowMs,
        activeIds: {'r1'},
        pendingIds: {},
      );
      expect(p.schedule, [n]);
      expect(p.cancel, [n.id]); // cancelar antes de programar (Windows duplica)
    });

    test('cancela ids huérfanos de Remi, pero no los fijos', () {
      final p = reconcile(
        desired: const [],
        ledger: {},
        nowMs: nowMs,
        activeIds: {},
        pendingIds: {0x10000099, NotificationIds.summaryLater, 77},
      );
      expect(p.cancel, [0x10000099]);
    });

    test('rescheduleAll vuelve a programar lo que ya estaba', () {
      final n = notice(0x10000001, at(13, 14));
      final p = reconcile(
        desired: [n],
        ledger: {n.id: LedgerEntry.of(n)},
        nowMs: nowMs,
        activeIds: {'r1'},
        rescheduleAll: true,
      );
      expect(p.schedule, [n]);
      expect(p.cancel, [n.id]);
    });

    test('currentOccurrenceIds: solo los futuros del vencimiento actual', () {
      final ledger = {
        1: LedgerEntry(reminderId: 'r1', atMs: nowMs + 1000, current: true),
        2: LedgerEntry(reminderId: 'r1', atMs: nowMs + 2000),
        3: LedgerEntry(reminderId: 'r1', atMs: nowMs - 1000, current: true),
        4: LedgerEntry(reminderId: 'r2', atMs: nowMs + 1000, current: true),
        5: LedgerEntry(reminderId: 'r1', atMs: nowMs + 5000, current: true, snooze: true),
      };
      expect(currentOccurrenceIds(ledger, 'r1', nowMs), [1, 5]);
    });
  });

  group('registro guardado', () {
    test('ida y vuelta', () {
      final ledger = {
        0x10000001: const LedgerEntry(reminderId: 'r1', atMs: 123, fingerprint: 9, current: true),
        0x70000001: const LedgerEntry(reminderId: 'r2', atMs: 456, snooze: true),
        0x10000002: const LedgerEntry(reminderId: 'r3', atMs: 789, type: ReminderType.meDeben),
      };
      expect(NoticeLedger.decode(NoticeLedger.encode(ledger)), ledger);
      expect(ledgerTypeOf(ledger, 'r3'), ReminderType.meDeben);
      expect(ledgerTypeOf(ledger, 'r1'), isNull);
      // Registro de antes (sin tipo): se sigue leyendo.
      expect(NoticeLedger.decode('{"v":1,"e":{"5":["r1",1,2,3]}}'),
          {5: const LedgerEntry(reminderId: 'r1', atMs: 1, fingerprint: 2, snooze: true, current: true)});
    });

    test('cada aviso sabe su tipo; si cambia el texto del botón, cambia la huella', () {
      final r = reminder('m', type: ReminderType.medicina, due: DateTime(2026, 12, 13, 14));
      final n = plan([r]).single;
      expect(n.reminderType, ReminderType.medicina);
      expect(n.doneLabel, 'Tomada');
      expect(LedgerEntry.of(n).type, ReminderType.medicina);
      // Tarea → fecha: mismo botón ("Hecho"), misma huella si el texto es igual.
      Notice withType(ReminderType t) => Notice(
            id: n.id,
            at: n.at,
            title: n.title,
            body: n.body,
            payload: n.payload,
            style: n.style,
            reminderId: n.reminderId,
            reminderType: t,
          );
      expect(withType(ReminderType.tarea).fingerprint, withType(ReminderType.fecha).fingerprint);
      expect(withType(ReminderType.tarea).fingerprint,
          isNot(withType(ReminderType.medicina).fingerprint));
    });

    test('dañado o vacío: registro vacío', () {
      expect(NoticeLedger.decode(null), isEmpty);
      expect(NoticeLedger.decode('{no es json'), isEmpty);
      expect(NoticeLedger.decode('{"v":1,"e":{"x":[1]}}'), isEmpty);
    });

    test('no guarda textos', () {
      final n = Notice(
        id: 0x10000001,
        at: tz.TZDateTime(buenosAires, 2026, 12, 13, 14),
        title: 'Pagar a Juan',
        body: r'$ 5000',
        payload: 'remi:ver:r1',
        style: NoticeStyle.alert,
        reminderId: 'r1',
      );
      final text = NoticeLedger.encode({n.id: LedgerEntry.of(n)});
      expect(text, isNot(contains('Juan')));
      expect(text, isNot(contains('5000')));
    });
  });

  group('zona local', () {
    test('nombre IANA válido', () {
      expect(resolveLocalLocation('Europe/Madrid', const Duration(hours: 1)).name, 'Europe/Madrid');
    });

    test('desconocida: desfase fijo con el signo de Etc/GMT', () {
      expect(resolveLocalLocation('Etc/Unknown', const Duration(hours: -3)).name, 'Etc/GMT+3');
      expect(resolveLocalLocation(null, const Duration(hours: 2)).name, 'Etc/GMT-2');
      final utc = resolveLocalLocation('No/Existe', Duration.zero);
      expect(tz.TZDateTime(utc, 2026, 6, 1).timeZoneOffset, Duration.zero);
    });

    test('desfase con media hora y sin nombre: UTC', () {
      expect(resolveLocalLocation('', const Duration(hours: 5, minutes: 30)), tz.UTC);
    });
  });
}
