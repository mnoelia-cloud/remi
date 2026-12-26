// Medicinas (fase 5): varias tomas, "Tomada"/"Posponer 10 min", Remi
// bloqueado, tope de alarmas y aviso de compra.
import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/postpone.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:remi/notify/notification_platform.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/summary_cache.dart';
import 'package:remi/notify/widget_counts.dart';

import 'fakes.dart';

const _daily = RepeatRule(freq: RepeatFreq.diaria);
const _times = [8 * 60, 14 * 60, 20 * 60];

Reminder medicine(
  String id, {
  required DateTime due,
  RepeatRule repeat = _daily,
  List<int> times = _times,
  List<int>? offsets,
  int doseUnits = 1,
  DateTime? anchorDue,
  String title = 'Ibuprofeno',
}) =>
    Reminder(
      id: id,
      type: ReminderType.medicina,
      title: title,
      due: due,
      repeat: repeat,
      doseTimes: times,
      doseUnits: doseUnits,
      alertOffsetsMinutes: offsets,
      anchorDue: anchorDue,
      updatedAt: DateTime.utc(2026),
    );

DoseEntry stock(String id, int units) => DoseEntry(
      id: 'c-$id',
      reminderId: id,
      at: DateTime(2026, 12, 1),
      kind: DoseKind.carga,
      units: units,
      updatedAt: DateTime.utc(2026, 12, 1),
    );

void main() {
  setUpAll(initTimeZones);

  late TestClock clock;
  late FakeNotificationPlatform platform;
  late MemoryKeyValueStore store;

  NotificationService service({int maxScheduled = 150}) => NotificationService(
        platform: platform,
        store: store,
        clock: clock.call,
        maxScheduled: maxScheduled,
        listenToBackground: false,
      );

  setUp(() {
    clock = TestClock(DateTime(2026, 12, 13, 7));
    platform = FakeNotificationPlatform(clock: clock.call);
    store = MemoryKeyValueStore();
  });

  List<Notice> scheduledFor(String id) => platform.scheduled.values
      .where((n) => n.reminderId == id)
      .toList()
    ..sort((a, b) => a.atMs.compareTo(b.atMs));

  final med = medicine('m1', due: DateTime(2026, 12, 13, 8));

  group('tomas por día', () {
    test('avisa cada toma, con la hora de la toma y botones de medicina', () async {
      final s = service();
      await s.init();
      await s.reschedule([med]);
      final notices = scheduledFor('m1');
      expect([for (final n in notices.take(4)) n.occurrence], [
        DateTime(2026, 12, 13, 8),
        DateTime(2026, 12, 13, 14),
        DateTime(2026, 12, 13, 20),
        DateTime(2026, 12, 14, 8),
      ]);
      expect(notices.length, greaterThanOrEqualTo(40)); // unas dos semanas
      final first = notices.first;
      expect(first.doneLabel, 'Tomada');
      expect(first.snoozeLabel, 'Posponer 10 min');
      expect('${first.title} ${first.body}', isNot(contains('Ibuprofeno')));
      final parsed = parseNotificationResponse(actionId: 'hecho', payload: first.payload)!;
      expect(parsed.medicine, isTrue);
      expect(parsed.occurrence, DateTime(2026, 12, 13, 8));

      final details = FlutterNotificationPlatform.detailsFor(first);
      expect([for (final a in details.android!.actions!) (a.id, a.title)],
          [('hecho', 'Tomada'), ('posponer', 'Posponer 10 min')]);
      expect([for (final a in details.windows!.actions) a.content], ['Tomada', 'Posponer 10 min']);
    });

    test('los demás tipos siguen con 1 h', () async {
      final s = service();
      await s.init();
      await s.reschedule([reminder('t', due: DateTime(2026, 12, 13, 9))]);
      final n = scheduledFor('t').single;
      expect(n.snoozeLabel, 'Posponer 1 h');
      expect(n.payload, isNot(endsWith(':m')));
    });

    test('con aviso previo, la toma es la de 15 minutos después', () async {
      final s = service();
      await s.init();
      await s.reschedule([medicine('m1', due: DateTime(2026, 12, 13, 8), offsets: [15, 0])]);
      final early = platform.scheduled.values
          .singleWhere((n) => n.at!.day == 13 && n.at!.hour == 13 && n.at!.minute == 45);
      expect(early.occurrence, DateTime(2026, 12, 13, 14));
    });

    test('sin repetición, solo las tomas de ese día', () async {
      final s = service();
      await s.init();
      await s.reschedule(
          [medicine('m1', due: DateTime(2026, 12, 13, 8), repeat: RepeatRule.none)]);
      expect([for (final n in scheduledFor('m1')) n.occurrence!.hour], [8, 14, 20]);
    });

    test('una pospuesta avisa a su hora y la serie sigue', () async {
      final s = service();
      await s.init();
      await s.reschedule([
        medicine('m1', due: DateTime(2026, 12, 13, 9, 30), anchorDue: DateTime(2026, 12, 13, 8)),
      ]);
      expect([for (final n in scheduledFor('m1').take(2)) n.occurrence],
          [DateTime(2026, 12, 13, 8), DateTime(2026, 12, 13, 14)]);
    });

    test('pospuesta: el aviso lleva la hora de la toma y el texto la pospuesta', () async {
      final s = service()..detailed = true;
      await s.init();
      await s.reschedule([
        medicine('m1', due: DateTime(2026, 12, 13, 9, 30), anchorDue: DateTime(2026, 12, 13, 8)),
      ]);
      final first = scheduledFor('m1').first;
      expect((first.at!.hour, first.at!.minute), (9, 30));
      expect(first.occurrence, DateTime(2026, 12, 13, 8));
      expect(first.current, isTrue);
      expect(first.body, endsWith('ahora'));
      expect(parseNotificationResponse(actionId: 'hecho', payload: first.payload)!.occurrence,
          DateTime(2026, 12, 13, 8));
      expect(scheduledFor('m1')[1].current, isFalse);
    });

    test('pospuesta dos veces: sigue siendo la toma original', () async {
      final s = service();
      await s.init();
      final once = postponeOccurrence(med, DateTime(2026, 12, 13, 9));
      await s.reschedule([once]);
      await s.reschedule([postponeOccurrence(once, DateTime(2026, 12, 13, 10, 15))]);
      final first = scheduledFor('m1').first;
      expect((first.at!.hour, first.at!.minute), (10, 15));
      expect(first.occurrence, DateTime(2026, 12, 13, 8));
      expect(scheduledFor('m1').where((n) => n.occurrence == DateTime(2026, 12, 13, 8)),
          hasLength(1));
    });

    test('pospuesta para después de la toma siguiente: cada aviso su toma', () async {
      final s = service();
      await s.init();
      await s.reschedule([
        medicine('m1',
            due: DateTime(2026, 12, 13, 15),
            anchorDue: DateTime(2026, 12, 13, 8),
            offsets: [15, 0]),
      ]);
      expect([for (final n in scheduledFor('m1').take(4)) (n.at!.hour, n.occurrence!.hour)],
          [(13, 14), (14, 14), (15, 8), (19, 20)]);
    });

    test('pospuesta justo a la hora de la toma siguiente', () async {
      final s = service();
      await s.init();
      await s.reschedule([
        medicine('m1',
            due: DateTime(2026, 12, 13, 14),
            anchorDue: DateTime(2026, 12, 13, 8),
            offsets: [15, 0]),
      ]);
      final notices = scheduledFor('m1');
      expect([for (final n in notices.take(2)) (n.at!.hour, n.occurrence!.hour, n.current)],
          [(13, 14, false), (14, 8, true)]);
    });

    test('pospuesta de una toma diaria: avisa con la hora de la serie', () async {
      final s = service();
      await s.init();
      await s.reschedule([
        medicine('m1',
            due: DateTime(2026, 12, 13, 9, 30),
            anchorDue: DateTime(2026, 12, 13, 8),
            times: const []),
      ]);
      expect([for (final n in scheduledFor('m1').take(2)) n.occurrence],
          [DateTime(2026, 12, 13, 8), DateTime(2026, 12, 14, 8)]);
    });

    test('pospuesta: "Posponer 10 min" dos veces y "Tomada" cancelan esa toma', () async {
      final s = service();
      await s.init();
      await s.reschedule([
        medicine('m1', due: DateTime(2026, 12, 13, 9, 30), anchorDue: DateTime(2026, 12, 13, 8)),
      ]);
      final actions = <NotificationAction>[];
      s.onAction.listen(actions.add);
      var payload = scheduledFor('m1').first.payload;
      for (final minute in [31, 42]) {
        clock.now = DateTime(2026, 12, 13, 9, minute);
        platform.tap(parseNotificationResponse(actionId: 'posponer', payload: payload)!);
        await settle();
        final snooze = platform.scheduled[NotificationIds.snoozeId('m1')]!;
        expect(snooze.occurrence, DateTime(2026, 12, 13, 8));
        payload = snooze.payload;
      }
      platform.tap(parseNotificationResponse(actionId: 'hecho', payload: payload)!);
      await settle();
      expect(actions.last.occurrence, DateTime(2026, 12, 13, 8));
      expect(platform.scheduled, isNot(contains(NotificationIds.snoozeId('m1'))));
      expect(await SummaryCache(store).load(), [CachedDue(DateTime(2026, 12, 13, 14))]);
      final future = scheduledFor('m1').where((n) => n.at!.hour != 9);
      expect(future.first.occurrence, DateTime(2026, 12, 13, 14));
    });

    test('una medicina frecuente no deja sin avisos al resto', () async {
      final hourly = [for (var h = 0; h < 24; h++) h * 60];
      final meds = [
        for (var i = 0; i < 4; i++) medicine('m$i', due: DateTime(2026, 12, 13, 8), times: hourly),
      ];
      final far = reminder('doc', type: ReminderType.documento, due: DateTime(2027, 3, 1));
      final later = reminder('cumple', type: ReminderType.fecha, due: DateTime(2027, 1, 20));
      final s = service();
      await s.init();
      await s.reschedule([...meds, far, later]);
      expect(platform.scheduled.length, 150);
      expect(scheduledFor('doc'), hasLength(2));
      expect(scheduledFor('cumple'), hasLength(2));
      for (var i = 0; i < 4; i++) {
        expect(scheduledFor('m$i').length, greaterThan(25));
      }
    });
  });

  group('Tomada y Posponer', () {
    test('"Tomada" entrega la hora de la toma y cancela solo los avisos de esa toma', () async {
      final s = service();
      await s.init();
      await s.reschedule([medicine('m1', due: DateTime(2026, 12, 13, 8), offsets: [0, -30])]);
      final actions = <NotificationAction>[];
      s.onAction.listen(actions.add);
      // 14:00: la de las 8:00 quedó sin anotar; contesta la de las 14:00.
      clock.now = DateTime(2026, 12, 13, 14, 5);
      final n = platform.scheduled.values.firstWhere(
          (n) => n.occurrence == DateTime(2026, 12, 13, 14) && n.at!.minute == 0);
      platform.cancelled.clear();
      platform.tap(parseNotificationResponse(actionId: 'hecho', payload: n.payload)!);
      await settle();
      expect(actions.single.kind, NotificationActionKind.hecho);
      expect(actions.single.occurrence, DateTime(2026, 12, 13, 14));
      final gone = platform.cancelled.toSet();
      expect(gone, hasLength(1)); // solo el de 14:30
      expect(scheduledFor('m1').where((x) => x.occurrence!.hour == 20 && x.occurrence!.day == 13),
          hasLength(2));
    });

    test('con la app sin anotarla todavía, no vuelve a programar esa toma', () async {
      final s = service();
      await s.init();
      await s.reschedule([med]);
      platform.tap(ParsedResponse(ResponseKind.hecho, 'm1', DateTime(2026, 12, 13, 8), true));
      await settle();
      await s.reschedule([med]);
      expect(scheduledFor('m1').first.occurrence, DateTime(2026, 12, 13, 14));
    });

    test('posponer una medicina: 10 minutos; el resto, 1 hora', () async {
      final s = service();
      await s.init();
      final tarea = reminder('t', due: DateTime(2026, 12, 13, 9));
      await s.reschedule([med, tarea]);
      clock.now = DateTime(2026, 12, 13, 9, 0);
      platform.tap(ParsedResponse(ResponseKind.posponer, 'm1', DateTime(2026, 12, 13, 8), true));
      platform.tap(ParsedResponse(ResponseKind.posponer, 't', DateTime(2026, 12, 13, 9)));
      await settle();
      final m = platform.scheduled[NotificationIds.snoozeId('m1')]!;
      expect((m.at!.hour, m.at!.minute), (9, 10));
      expect(m.snoozeLabel, 'Posponer 10 min');
      expect(m.doneLabel, 'Tomada');
      expect(m.body, 'Lo pospusiste hace 10 minutos');
      expect(platform.scheduled[NotificationIds.snoozeId('t')]!.at!.hour, 10);
    });

    test('si la toma se anota en la app, su pospuesto se cancela', () async {
      final s = service();
      await s.init();
      await s.reschedule([med]);
      clock.now = DateTime(2026, 12, 13, 8, 1);
      platform.tap(ParsedResponse(ResponseKind.posponer, 'm1', DateTime(2026, 12, 13, 8), true));
      await settle();
      await s.reschedule([med]);
      expect(platform.scheduled, contains(NotificationIds.snoozeId('m1')));
      await s.reschedule([med.copyWith(due: DateTime(2026, 12, 13, 14))]);
      expect(platform.scheduled, isNot(contains(NotificationIds.snoozeId('m1'))));
    });

    test('con Remi cerrado: guarda la toma, pospone 10 min sin registro y descuenta', () async {
      final s = service();
      await s.init();
      await s.reschedule([med]);
      final widget = FakeWidgetPort();
      await store.delete(NotificationService.ledgerKey);
      clock.now = DateTime(2026, 12, 13, 8, 2);
      final snooze = parseNotificationResponse(
          actionId: 'posponer',
          payload: NotificationPayloads.view('m1', DateTime(2026, 12, 13, 8), true))!;
      // Viaja entre isolates sin perder que es una medicina.
      expect(ParsedResponse.decode(snooze.encode()), snooze);
      await NotificationService.handleInBackground(snooze,
          platform: platform, store: store, clock: clock.call);
      final n = platform.scheduled[NotificationIds.snoozeId('m1')]!;
      expect(n.at!.millisecondsSinceEpoch,
          clock.now.add(const Duration(minutes: 10)).millisecondsSinceEpoch);
      expect(n.doneLabel, 'Tomada');

      for (final hour in [8, 14, 20]) {
        await NotificationService.handleInBackground(
          ParsedResponse(ResponseKind.hecho, 'm1', DateTime(2026, 12, 13, hour), true),
          platform: platform,
          store: store,
          clock: clock.call,
          widget: widget,
        );
      }
      expect(await SummaryCache(store).load(), [CachedDue(DateTime(2026, 12, 14, 8))]);
      expect(platform.scheduled, isNot(contains(NotificationIds.snoozeId('m1'))));
      expect(widget.published.last, contains('"2026-12-13":[0,0]'));
    });
  });

  group('resumen con tomas', () {
    test('cuenta una vez, avanza a la toma siguiente y no se aplica dos veces', () async {
      final cache = SummaryCache(store);
      await cache.save([med]);
      final now = DateTime(2026, 12, 13, 8, 5);
      expect(widgetCounts((await cache.load())!, now, days: 1).values.single, [1, 0]);
      final at = DateTime(2026, 12, 13, 8);
      expect(await cache.markDone('m1', occurrence: at, now: now), isTrue);
      expect(await cache.markDone('m1', occurrence: at, now: now), isFalse);
      expect(await cache.load(), [CachedDue(DateTime(2026, 12, 13, 14))]);
    });

    test('sin repetición, la última toma la quita', () async {
      final cache = SummaryCache(store);
      await cache.save([medicine('m1', due: DateTime(2026, 12, 13, 8), repeat: RepeatRule.none)]);
      await cache.markDone('m1', occurrence: DateTime(2026, 12, 13, 20));
      expect(await cache.load(), isEmpty);
    });

    test('pospuesta: la hora pospuesta es la toma original', () async {
      final cache = SummaryCache(store);
      await cache.save([
        medicine('m1', due: DateTime(2026, 12, 13, 9, 30), anchorDue: DateTime(2026, 12, 13, 8)),
      ]);
      await cache.markDone('m1',
          occurrence: DateTime(2026, 12, 13, 9, 30), now: DateTime(2026, 12, 13, 9, 31));
      expect(await cache.load(), [CachedDue(DateTime(2026, 12, 13, 14))]);
    });

    test('pospuesta: la hora original descuenta una sola vez', () async {
      for (final times in [_times, const <int>[]]) {
        final cache = SummaryCache(MemoryKeyValueStore());
        await cache.save([
          medicine('m1',
              due: DateTime(2026, 12, 13, 9, 30),
              anchorDue: DateTime(2026, 12, 13, 8),
              times: times),
        ]);
        final at = DateTime(2026, 12, 13, 8);
        final now = DateTime(2026, 12, 13, 9, 31);
        expect(await cache.markDone('m1', occurrence: at, now: now), isTrue);
        expect(await cache.markDone('m1', occurrence: at, now: now), isFalse);
        expect(await cache.load(), [
          CachedDue(times.isEmpty ? DateTime(2026, 12, 14, 8) : DateTime(2026, 12, 13, 14)),
        ]);
      }
    });

    test('no guarda el nombre de la medicina', () async {
      await SummaryCache(store).save([med]);
      expect(await store.read(SummaryCache.dueKey), isNot(contains('Ibuprofeno')));
    });
  });

  group('aviso de compra', () {
    List<Notice> restocks() =>
        platform.shown.where((n) => n.id == NotificationIds.restock).toList();

    test('discreto y como mucho uno por día', () async {
      final s = service()..detailed = true;
      await s.init();
      await s.reschedule([med], doses: [stock('m1', 9)]);
      await s.reschedule([med], doses: [stock('m1', 8)]);
      await s.reschedule([med]); // sin tomas: se mantiene lo sabido
      final n = restocks().single;
      expect(n.title, 'Revisa tu stock');
      expect('${n.title} ${n.body}', isNot(contains('Ibuprofeno')));
      expect('${n.title} ${n.body}', isNot(matches(r'\d')));
      expect(n.hasReminderButtons, isFalse);
      clock.now = DateTime(2026, 12, 14, 7);
      await s.reschedule([med]);
      expect(restocks(), hasLength(2));
    });

    test('con stock de sobra, sin stock anotado o sin tomas, no avisa', () async {
      final s = service();
      await s.init();
      await s.reschedule([med], doses: [stock('m1', 300)]);
      await s.reschedule([med], doses: const []);
      await s.reschedule([med]);
      expect(restocks(), isEmpty);
    });
  });
}
