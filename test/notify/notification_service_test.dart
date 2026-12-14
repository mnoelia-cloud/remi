import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:remi/notify/notification_platform.dart';
import 'package:remi/notify/notification_service.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/summary_cache.dart';
import 'package:timezone/timezone.dart' as tz;

import 'fakes.dart';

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
    clock = TestClock(DateTime(2026, 12, 13, 12));
    platform = FakeNotificationPlatform(clock: clock.call);
    store = MemoryKeyValueStore();
  });

  final tarea = reminder('t1', title: 'Pagarle a Juan', due: DateTime(2026, 12, 13, 15));
  final factura = reminder('f1', type: ReminderType.factura, title: 'Luz', due: DateTime(2026, 12, 20, 10));

  test('programa los avisos con texto discreto', () async {
    final s = service();
    await s.init();
    final result = await s.reschedule([tarea, factura]);
    expect(result.scheduled, 3);
    expect(result.failed, 0);
    expect(platform.scheduled, hasLength(3));
    for (final n in platform.scheduled.values) {
      expect('${n.title} ${n.body}', isNot(contains('Juan')));
      expect('${n.title} ${n.body}', isNot(contains('Luz')));
      expect(n.at!.location.name, buenosAires.name);
    }
    expect(platform.duplicateSchedules, 0);
  });

  test('reprogramar lo mismo no toca nada', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea, factura]);
    platform.cancelled.clear();
    final again = await s.reschedule([factura, tarea]);
    expect(again.scheduled, 0);
    expect(again.cancelled, 0);
    expect(again.kept, 3);
    expect(platform.cancelled, isEmpty);
  });

  test('cambios: mueve lo editado y cancela lo borrado', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea, factura]);
    final oldTareaIds = platform.scheduled.values
        .where((n) => n.reminderId == 't1')
        .map((n) => n.id)
        .toList();
    final moved = tarea.copyWith(due: DateTime(2026, 12, 13, 17));
    final result = await s.reschedule([moved]);
    expect(platform.cancelled, containsAll(oldTareaIds));
    expect(platform.scheduled.values.map((n) => n.reminderId), ['t1']);
    expect(platform.scheduled.values.single.at!.hour, 17);
    expect(result.cancelled, 3);
    expect(platform.duplicateSchedules, 0);
  });

  test('ignora los no activos', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea.copyWith(status: ReminderStatus.hecho)]);
    expect(platform.scheduled, isEmpty);
  });

  test('respeta el tope de avisos', () async {
    final s = service(maxScheduled: 10);
    await s.init();
    final many = [
      for (var i = 0; i < 40; i++) reminder('m$i', due: DateTime(2026, 12, 14 + i, 9)),
    ];
    final result = await s.reschedule(many);
    expect(result.total, 10);
    expect(platform.scheduled, hasLength(10));
  });

  test('si el sistema perdió los avisos, los vuelve a programar', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea]);
    platform.scheduled.clear(); // como tras reinstalar o borrar datos
    final result = await s.reschedule([tarea]);
    expect(result.scheduled, 1);
    expect(platform.scheduled, hasLength(1));
  });

  test('un fallo al programar se reintenta la próxima vez', () async {
    final s = service();
    await s.init();
    final id = planNotices(reminders: [tarea], now: clock.now, location: buenosAires).single.id;
    platform.failOnSchedule.add(id);
    expect((await s.reschedule([tarea])).failed, 1);
    platform.failOnSchedule.clear();
    expect((await s.reschedule([tarea])).scheduled, 1);
  });

  test('varias llamadas seguidas se juntan y gana la última', () async {
    final s = service();
    await s.init();
    final f1 = s.reschedule([tarea]);
    final f2 = s.reschedule([factura]);
    final f3 = s.reschedule([tarea, factura]);
    final results = await Future.wait([f1, f2, f3]);
    expect(identical(results[1], results[2]), isTrue);
    expect(platform.scheduled, hasLength(3));
  });

  test('guarda el resumen sin títulos al reprogramar', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea, factura]);
    final text = store.values[SummaryCache.dueKey]!;
    expect(text, isNot(contains('Juan')));
    expect(await s.summaryCache.lineAt(DateTime(2026, 12, 13)), '1 para hoy');
  });

  group('botones', () {
    test('"Hecho" cancela lo pendiente de ese vencimiento y avisa por onAction', () async {
      final s = service();
      await s.init();
      final fecha = reminder('d1', type: ReminderType.fecha, due: DateTime(2026, 12, 20, 15));
      await s.reschedule([fecha, tarea]);
      expect(platform.scheduled.values.where((n) => n.reminderId == 'd1'), hasLength(2));
      final actions = <NotificationAction>[];
      final sub = s.onAction.listen(actions.add);
      platform.tap(const ParsedResponse(ResponseKind.hecho, 'd1'));
      await settle();
      expect(platform.scheduled.values.where((n) => n.reminderId == 'd1'), isEmpty);
      expect(platform.scheduled.values.where((n) => n.reminderId == 't1'), hasLength(1));
      expect(actions.single.kind, NotificationActionKind.hecho);
      expect(actions.single.reminderId, 'd1');
      await sub.cancel();
    });

    test('"Hecho" en algo que se repite deja los avisos del siguiente', () async {
      final s = service();
      await s.init();
      final diaria = reminder(
        'med',
        type: ReminderType.medicina,
        due: DateTime(2026, 12, 13, 20),
        repeat: const RepeatRule(freq: RepeatFreq.diaria),
      );
      await s.reschedule([diaria]);
      final before = platform.scheduled.length;
      platform.tap(const ParsedResponse(ResponseKind.hecho, 'med'));
      await settle();
      expect(platform.scheduled.length, before - 1);
      expect(platform.scheduled.values.every((n) => n.at!.day > 13), isTrue);
    });

    test('"Posponer 1 h" programa el aviso otra vez dentro de una hora', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      platform.tap(const ParsedResponse(ResponseKind.posponer, 't1'));
      await settle();
      final snooze = platform.scheduled[NotificationIds.snoozeId('t1')]!;
      expect(snooze.at, tz.TZDateTime(buenosAires, 2026, 12, 13, 13));
      expect(snooze.style, NoticeStyle.snooze);
      expect(snooze.payload, 'remi:ver:t1');
      // Sigue al reprogramar mientras el recordatorio esté activo...
      await s.reschedule([tarea]);
      expect(platform.scheduled, contains(NotificationIds.snoozeId('t1')));
      // ...y se va si se completa.
      await s.reschedule([]);
      expect(platform.scheduled, isNot(contains(NotificationIds.snoozeId('t1'))));
    });

    test('sin nadie escuchando, las acciones se guardan y llegan después', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      platform.tap(const ParsedResponse(ResponseKind.hecho, 't1'));
      await settle();
      expect(store.values[NotificationService.pendingActionsKey], contains('t1'));

      // Remi se cerró y se volvió a abrir con la misma memoria.
      final reopened = NotificationService(
        platform: FakeNotificationPlatform(clock: clock.call),
        store: store,
        clock: clock.call,
        listenToBackground: false,
      );
      await reopened.init();
      final got = await reopened.onAction.first;
      expect(got.kind, NotificationActionKind.hecho);
      expect(got.reminderId, 't1');
      await settle();
      // Entregada no es confirmada: sigue guardada hasta acknowledge.
      expect(store.values[NotificationService.pendingActionsKey], contains(got.id));
      await reopened.acknowledge(got);
      expect(store.values, isNot(contains(NotificationService.pendingActionsKey)));
    });

    test('lo que no se confirma se vuelve a entregar al próximo oyente (al desbloquear)', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea]);
      final first = <NotificationAction>[];
      var sub = s.onAction.listen(first.add);
      platform.tap(const ParsedResponse(ResponseKind.hecho, 't1'));
      await settle();
      expect(first, hasLength(1));
      // Remi se bloquea antes de confirmar (la app no llegó a aplicarla).
      await sub.cancel();
      expect(store.values[NotificationService.pendingActionsKey], contains(first.single.id));

      final second = <NotificationAction>[];
      sub = s.onAction.listen(second.add);
      await settle();
      expect(second, [first.single], reason: 'la misma acción, con el mismo id');
      // Mientras sigue escuchando no se repite.
      platform.tap(const ParsedResponse(ResponseKind.posponer, 't1'));
      await settle();
      expect(second.map((a) => a.kind),
          [NotificationActionKind.hecho, NotificationActionKind.posponer]);
      for (final a in second) {
        await s.acknowledge(a);
      }
      expect(store.values, isNot(contains(NotificationService.pendingActionsKey)));
      await sub.cancel();

      final third = <NotificationAction>[];
      sub = s.onAction.listen(third.add);
      await settle();
      expect(third, isEmpty);
      await sub.cancel();
    });

    test('confirmar dos veces o confirmar "Abrir" no hace nada', () async {
      final s = service();
      await s.init();
      final got = <NotificationAction>[];
      final sub = s.onAction.listen(got.add);
      platform.tap(const ParsedResponse(ResponseKind.hecho, 't1'));
      platform.tap(const ParsedResponse(ResponseKind.ver, 't1'));
      await settle();
      expect(got.map((a) => a.kind),
          containsAll([NotificationActionKind.hecho, NotificationActionKind.abrir]));
      for (final a in got) {
        await s.acknowledge(a);
        await s.acknowledge(a);
      }
      expect(store.values, isNot(contains(NotificationService.pendingActionsKey)));
      await sub.cancel();
    });

    test('la acción lleva el vencimiento de la notificación tocada', () async {
      final s = service();
      await s.init();
      final mensual = reminder(
        'exp',
        due: DateTime(2026, 12, 13, 15),
        repeat: const RepeatRule(freq: RepeatFreq.mensual),
      );
      await s.reschedule([mensual]);
      final notice = platform.scheduled.values.firstWhere((n) => n.reminderId == 'exp');
      expect(notice.occurrence, DateTime(2026, 12, 13, 15));
      final got = s.onAction.first;
      // Android: botón corto + payload de la notificación.
      platform.tap(parseNotificationResponse(actionId: 'hecho', payload: notice.payload)!);
      final action = await got;
      expect(action.kind, NotificationActionKind.hecho);
      expect(action.occurrence, DateTime(2026, 12, 13, 15));
      expect(action.id, isNotEmpty);
      // Y el pospuesto conserva el vencimiento en su payload.
      platform.tap(parseNotificationResponse(actionId: 'posponer', payload: notice.payload)!);
      await settle();
      final snooze = platform.scheduled[NotificationIds.snoozeId('exp')]!;
      expect(parseNotificationResponse(payload: snooze.payload)!.occurrence,
          DateTime(2026, 12, 13, 15));
    });

    test('el principal no pisa lo que guardó el isolate de fondo', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea, factura]);
      // El isolate de fondo guarda un "Hecho" mientras el principal no escucha...
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.hecho, 'f1'),
        platform: FakeNotificationPlatform(clock: clock.call),
        store: store,
        clock: clock.call,
        actionId: 'fondo-1',
      );
      // ...y el principal guarda uno suyo: quedan los dos.
      platform.tap(const ParsedResponse(ResponseKind.posponer, 't1'));
      await settle();
      final saved = store.values[NotificationService.pendingActionsKey]!;
      expect(saved, contains('fondo-1'));
      expect(saved, contains('posponer'));
      final got = <NotificationAction>[];
      final sub = s.onAction.listen(got.add);
      await settle();
      expect(got.map((a) => (a.kind, a.reminderId)), [
        (NotificationActionKind.hecho, 'f1'),
        (NotificationActionKind.posponer, 't1'),
      ]);
      await sub.cancel();
    });

    test('si los dos isolates atienden el mismo botón, queda una sola acción', () async {
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.hecho, 'f1'),
        platform: FakeNotificationPlatform(clock: clock.call),
        store: store,
        clock: clock.call,
        actionId: 'mismo',
      );
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.hecho, 'f1'),
        platform: FakeNotificationPlatform(clock: clock.call),
        store: store,
        clock: clock.call,
        actionId: 'mismo',
      );
      expect(RegExp('mismo').allMatches(store.values[NotificationService.pendingActionsKey]!),
          hasLength(1));
    });

    test('"Hecho" con Remi bloqueado ya no cuenta en el resumen de las 00:00', () async {
      final s = service();
      await s.init();
      final mensual = reminder(
        'exp',
        due: DateTime(2026, 12, 13, 15),
        repeat: const RepeatRule(freq: RepeatFreq.mensual),
      );
      await s.reschedule([mensual, tarea]);
      expect(await s.summaryCache.lineAt(DateTime(2026, 12, 13)), '2 para hoy');
      final notice = platform.scheduled.values.firstWhere((n) => n.reminderId == 'exp');
      platform.tap(parseNotificationResponse(actionId: 'hecho', payload: notice.payload)!);
      await settle();
      expect(await s.summaryCache.lineAt(DateTime(2026, 12, 13)), '1 para hoy');
      // El de enero sí cuenta ese día.
      expect(await s.summaryCache.lineAt(DateTime(2027, 1, 13)), contains('1 para hoy'));
    });

    test('tocar el cuerpo con Remi bloqueado: "Abrir" con el recordatorio llega al desbloquear',
        () async {
      final s = service();
      var opened = 0;
      s.onOpenRequested = () => opened++;
      await s.init();
      final factura = reminder('luz', type: ReminderType.factura, due: DateTime(2026, 12, 13, 15));
      await s.reschedule([factura]);
      final notice = platform.scheduled.values.single;
      // Bloqueado: nadie escucha. Toca el cuerpo y el resumen de las 00:00.
      platform.tap(parseNotificationResponse(payload: notice.payload)!);
      platform.tap(parseNotificationResponse(payload: NotificationPayloads.summary)!);
      await settle();
      expect(opened, 2, reason: 'en la PC muestra la ventana (con el PIN)');
      // "Abrir" no se guarda en disco: no tiene datos que haya que confirmar.
      expect(store.values, isNot(contains(NotificationService.pendingActionsKey)));

      // Desbloquea: la app se suscribe y recibe los dos.
      final got = <NotificationAction>[];
      final sub = s.onAction.listen(got.add);
      await settle();
      expect(got.map((a) => (a.kind, a.reminderId)), [
        (NotificationActionKind.abrir, 'luz'),
        (NotificationActionKind.abrir, null),
      ]);
      expect(got.first.occurrence, DateTime(2026, 12, 13, 15));
      expect(got.every((a) => !a.needsAcknowledge), isTrue);
      await sub.cancel();

      // Ya se entregaron: al volver a desbloquear no llegan otra vez.
      final again = <NotificationAction>[];
      final sub2 = s.onAction.listen(again.add);
      await settle();
      expect(again, isEmpty);
      await sub2.cancel();
    });

    test('el pospuesto mantiene el botón del tipo, también con Remi cerrado', () async {
      final s = service();
      await s.init();
      final deuda = reminder('carla', type: ReminderType.meDeben, due: DateTime(2026, 12, 13, 15));
      await s.reschedule([deuda]);
      expect(platform.scheduled.values.map((n) => n.doneLabel).toSet(), {'Me pagó'});
      platform.tap(const ParsedResponse(ResponseKind.posponer, 'carla'));
      await settle();
      expect(platform.scheduled[NotificationIds.snoozeId('carla')]!.doneLabel, 'Me pagó');

      // Isolate de fondo: solo tiene el registro guardado.
      final background = FakeNotificationPlatform(clock: clock.call);
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.posponer, 'carla'),
        platform: background,
        store: store,
        clock: clock.call,
      );
      expect(background.scheduled[NotificationIds.snoozeId('carla')]!.doneLabel, 'Me pagó');
    });

    test('si cambia el tipo, se reprograma para cambiar el botón', () async {
      final s = service();
      await s.init();
      final r = reminder('x', due: DateTime(2026, 12, 13, 15));
      await s.reschedule([r]);
      expect(platform.scheduled.values.single.doneLabel, 'Hecho');
      final result = await s.reschedule([r.copyWith(type: ReminderType.medicina)]);
      expect(result.scheduled, 1);
      expect(platform.scheduled.values.single.doneLabel, 'Tomada');
      expect(platform.duplicateSchedules, 0);
    });

    test('tocar el aviso pide abrir Remi', () async {
      final s = service();
      var opened = 0;
      s.onOpenRequested = () => opened++;
      await s.init();
      final actions = <NotificationAction>[];
      final sub = s.onAction.listen(actions.add);
      platform.tap(const ParsedResponse(ResponseKind.ver, 't1'));
      platform.tap(const ParsedResponse(ResponseKind.resumen));
      await settle();
      expect(opened, 2);
      expect(actions.map((a) => (a.kind, a.reminderId)), [
        (NotificationActionKind.abrir, 't1'),
        (NotificationActionKind.abrir, null),
      ]);
      await sub.cancel();
    });

    test('Android: la notificación que abrió la app llega al iniciar', () async {
      platform.launch = const ParsedResponse(ResponseKind.ver, 'f1');
      final s = service();
      final first = s.onAction.first;
      await s.init();
      expect((await first).reminderId, 'f1');
    });
  });

  group('resumen', () {
    test('muestra cantidades con "Abrir" y "Recordar a las 8:00"', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea, reminder('v', due: DateTime(2026, 12, 1, 9))]);
      await s.showDailySummary();
      final n = platform.shown.single;
      expect(n.id, NotificationIds.summary);
      expect(n.title, 'Remi · Resumen del día');
      expect(n.body, '1 para hoy · 1 vencido');
      expect(n.style, NoticeStyle.summary);
    });

    test('"Recordar a las 8:00" lo programa para las próximas 8:00', () async {
      clock.now = DateTime(2026, 12, 13, 0, 0, 10);
      final s = service();
      await s.init();
      await s.reschedule([reminder('x', due: DateTime(2026, 12, 13, 18))]);
      platform.tap(const ParsedResponse(ResponseKind.recordar8));
      await settle();
      final later = platform.scheduled[NotificationIds.summaryLater]!;
      expect(later.at, tz.TZDateTime(buenosAires, 2026, 12, 13, 8));
      expect(later.body, '1 para hoy');
      expect(later.style, NoticeStyle.summaryLater);
    });

    test('si cambian los datos, actualiza las cantidades del de las 8:00', () async {
      clock.now = DateTime(2026, 12, 13, 0, 0, 10);
      final s = service();
      await s.init();
      await s.reschedule([reminder('x', due: DateTime(2026, 12, 13, 18))]);
      await s.remindSummaryAt8();
      await s.reschedule([
        reminder('x', due: DateTime(2026, 12, 13, 18)),
        reminder('y', due: DateTime(2026, 12, 13, 19)),
      ]);
      expect(platform.scheduled[NotificationIds.summaryLater]!.body, '2 para hoy');
      expect(platform.duplicateSchedules, 0);
    });
  });

  test('pide permisos solo si se lo piden', () async {
    platform.permissionsState =
        const NotificationPermissions(notifications: false, exactAlarms: false);
    platform.afterRequest = NotificationPermissions.granted;
    final s = service();
    await s.init();
    expect(platform.permissionRequests, 0);
    expect((await s.requestPermissions()).allGranted, isTrue);
    expect(platform.permissionRequests, 1);
  });

  test('al recibir el permiso de alarmas exactas reprograma todo', () async {
    platform.permissionsState =
        const NotificationPermissions(notifications: true, exactAlarms: false);
    final s = service();
    await s.init();
    await s.reschedule([tarea]);
    platform.permissionsState = NotificationPermissions.granted;
    final result = await s.reschedule([tarea]);
    expect(result.scheduled, 1);
    expect(result.kept, 0);
    expect(platform.duplicateSchedules, 0);
  });

  test('cancelAll cancela lo futuro y vacía el registro', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea, factura]);
    await s.cancelAll();
    expect(platform.scheduled, isEmpty);
    expect(store.values[NotificationService.ledgerKey], isNot(contains('t1')));
  });

  group('isolate de fondo (Android)', () {
    test('"Hecho" con Remi cerrado: cancela y deja la acción pendiente', () async {
      final s = service();
      await s.init();
      await s.reschedule([tarea, factura]);
      await s.dispose();

      final background = FakeNotificationPlatform(clock: clock.call)
        ..scheduled.addAll(platform.scheduled);
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.hecho, 'f1'),
        platform: background,
        store: store,
        clock: clock.call,
      );
      expect(background.scheduled.values.where((n) => n.reminderId == 'f1'), isEmpty);

      final reopened = NotificationService(
        platform: background,
        store: store,
        clock: clock.call,
        listenToBackground: false,
      );
      await reopened.init();
      final action = await reopened.onAction.first;
      expect((action.kind, action.reminderId), (NotificationActionKind.hecho, 'f1'));
    });

    test('"Posponer" con Remi cerrado programa el aviso en UTC', () async {
      final background = FakeNotificationPlatform(clock: clock.call);
      final tapped = DateTime.utc(2026, 12, 13, 15, 30);
      await NotificationService.handleInBackground(
        const ParsedResponse(ResponseKind.posponer, 't1'),
        platform: background,
        store: store,
        clock: tapped.toLocal,
      );
      final n = background.scheduled[NotificationIds.snoozeId('t1')]!;
      expect(n.at!.millisecondsSinceEpoch, tapped.millisecondsSinceEpoch + 3600000);
      expect(n.at!.location, tz.UTC);
      expect(store.values[NotificationService.pendingActionsKey], contains('posponer'));
    });

    test('si Remi está abierto, el isolate de fondo le pasa el botón', () async {
      final s = NotificationService(platform: platform, store: store, clock: clock.call);
      await s.init();
      await s.reschedule([tarea]);
      final actions = <NotificationAction>[];
      final sub = s.onAction.listen(actions.add);
      final delivered = await NotificationService.forwardToRunningApp(
        const ParsedResponse(ResponseKind.posponer, 't1'),
      );
      await settle();
      expect(delivered, isTrue);
      expect(actions.single.kind, NotificationActionKind.posponer);
      expect(platform.scheduled, contains(NotificationIds.snoozeId('t1')));
      await sub.cancel();
      await s.dispose();
      expect(
        await NotificationService.forwardToRunningApp(
          const ParsedResponse(ResponseKind.hecho, 't1'),
          timeout: const Duration(milliseconds: 100),
        ),
        isFalse,
      );
    });
  });

  test('si el plugin no arranca, nada lanza errores', () async {
    final s = NotificationService(
      platform: _BrokenPlatform(),
      store: store,
      clock: clock.call,
      listenToBackground: false,
    );
    expect(await s.init(requestPermissions: true), isFalse);
    expect((await s.reschedule([tarea])).failed, 1);
    await s.showDailySummary();
    await s.remindSummaryAt8();
    await s.cancelAll();
  });

  test('refresh vuelve a leer la zona horaria y reprograma a la hora local nueva', () async {
    final s = service();
    await s.init();
    await s.reschedule([tarea]);
    expect(platform.scheduled.values.single.at!.toUtc(), DateTime.utc(2026, 12, 13, 18));
    platform.location = tz.getLocation('Europe/Madrid'); // viajó
    await s.refresh();
    expect(platform.localLocationCalls, 1);
    expect(s.location.name, 'Europe/Madrid');
    final n = platform.scheduled.values.single;
    expect(n.at!.toUtc(), DateTime.utc(2026, 12, 13, 14)); // 15:00 en Madrid
    expect(platform.duplicateSchedules, 0);
  });

  test('no se queda con títulos, notas ni montos para reprogramar', () async {
    final s = service();
    await s.init();
    final privado = reminder('p', title: 'Pagarle a Juan', due: DateTime(2026, 12, 13, 15),
        type: ReminderType.debo, amountCents: 500000);
    await s.reschedule([privado]);
    // Si después se activa el modo detallado, refresh no tiene el título:
    // usa el tipo hasta que llegue la lista completa.
    s.detailed = true;
    await s.refresh();
    final n = platform.scheduled.values.firstWhere((n) => n.reminderId == 'p');
    expect(n.title, 'Debo');
    await s.reschedule([privado]);
    expect(platform.scheduled.values.firstWhere((n) => n.reminderId == 'p').title,
        'Pagarle a Juan');
  });

  test('modo detallado: monto con su moneda (o el saldo, si se pasa); discreto, sin montos',
      () async {
    final s = service();
    await s.init();
    final deuda = Reminder(
      id: 'pasaje',
      type: ReminderType.debo,
      title: 'Pasaje',
      due: DateTime(2026, 12, 13, 15),
      amountCents: 30000,
      currency: 'USD',
      updatedAt: DateTime.utc(2026),
    );
    await s.reschedule([deuda]);
    final discreet = platform.scheduled.values.single;
    expect('${discreet.title} ${discreet.body}', isNot(contains('US')));
    expect('${discreet.title} ${discreet.body}', isNot(contains('300')));

    s.detailed = true;
    await s.reschedule([deuda]);
    expect(platform.scheduled.values.single.body, contains(moneyText(30000, 'USD')));
    await s.reschedule([deuda], balances: {'pasaje': 10000});
    final withBalance = platform.scheduled.values.single.body;
    expect(withBalance, contains(moneyText(10000, 'USD')));
    expect(withBalance, isNot(contains(moneyText(30000, 'USD'))));
    expect(platform.scheduled.values.single.sensitive, isTrue);

    // Al volver al modo discreto, el servicio olvida títulos y montos.
    s.detailed = false;
    await s.reschedule([deuda], balances: {'pasaje': 10000});
    s.detailed = true;
    await s.refresh();
    expect(platform.scheduled.values.single.body, isNot(contains('US')));
  });

  test('init dos veces no inicializa dos veces', () async {
    final s = service();
    await Future.wait([s.init(), s.init()]);
    expect(platform.initializeCalls, 1);
    unawaited(s.dispose());
  });
}

/// Plataforma cuyo plugin no arranca (por ejemplo, sin acceso al registro).
class _BrokenPlatform extends FakeNotificationPlatform {
  @override
  Future<tz.Location> initialize(ResponseHandler onResponse) async =>
      throw StateError('sin plugin');

  @override
  Future<void> schedule(Notice notice) async => throw StateError('sin plugin');

  @override
  Future<void> show(Notice notice) async => throw StateError('sin plugin');
}
