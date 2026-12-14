// Fase 1, de punta a punta con RemiApp: los avisos se programan con texto
// discreto, siguen con Remi bloqueado, y "Hecho" desde una notificación con
// Remi bloqueado (o cerrado) espera guardado y se aplica solo al desbloquear.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_ids.dart';
import 'package:remi/notify/notification_plan.dart' show Notice, NoticeStyle;
import 'package:remi/notify/notify.dart';

import 'flow_harness.dart';

const _secrets = [
  'Carla', 'Gómez', 'Marcos', 'Ruiz', 'Visa', 'Platinum', 'mamá', 'Cumpleaños',
  'Ibuprofeno', 'DNI', 'Taladro', 'Luis', 'abogado', 'Sánchez', 'expensas',
  '20.000', '12.000', '54.321', 'Dinero', 'Casa',
];

void expectNoSecrets(String where, String text) {
  for (final s in _secrets) {
    expect(text.toLowerCase(), isNot(contains(s.toLowerCase())), reason: '$where no debe decir "$s"');
  }
}

void expectDiscreet(Iterable<Notice> notices) {
  for (final n in notices) {
    expectNoSecrets('el aviso ${n.id}', '${n.title}\n${n.body}');
    expect('${n.title}${n.body}', isNot(contains(r'$')));
    expect(n.sensitive, isFalse);
  }
}

List<Reminder> _sensitiveSamples() => [
      // Los ids no repiten palabras de los títulos: el registro de avisos
      // guarda el id (en la app es un UUID al azar).
      item('c1', 'Carla Gómez me debe', due: day(1), type: ReminderType.meDeben, allDay: true, amountCents: 2000000, list: 'Dinero'),
      item('m1', 'Pagarle a Marcos Ruiz', due: day(3), type: ReminderType.debo, allDay: true, amountCents: 1200000, list: 'Dinero'),
      item('v1', 'Tarjeta Visa Platinum', due: day(4), type: ReminderType.factura, allDay: true, amountCents: 5432100, list: 'Casa'),
      item('f1', 'Cumpleaños de mamá', due: day(5), type: ReminderType.fecha, allDay: true),
      item('ibu', 'Ibuprofeno 600', due: day(1, 20), type: ReminderType.medicina, repeat: const RepeatRule(freq: RepeatFreq.diaria)),
      item('d1', 'Renovar el DNI', due: day(40), type: ReminderType.documento, allDay: true),
      item('tal', 'Taladro prestado a Luis', due: day(2), type: ReminderType.prestado, allDay: true),
      item('abo', 'Llamar al abogado Sánchez', due: day(1, 11)),
    ];

/// notify guarda "Hecho" y "Posponer" hasta que la app los confirma con
/// `NotificationService.acknowledge`; lib/app (UnlockedSession) ya lo hace.
const _appAcknowledges = true;

void expectAcknowledged(MemoryKeyValueStore store) {
  if (!_appAcknowledges) return;
  expect(store.values.containsKey(NotificationService.pendingActionsKey), isFalse,
      reason: 'lo aplicado se confirma y se borra de lo guardado');
}

Reminder _monthlyTask() {
  final due = day(1, 10);
  return item('exp', 'Pagar las expensas',
      due: due, repeat: RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: due.day));
}

void main() {
  setUpAll(initTimeZones);

  testWidgets('cada tipo se programa con texto discreto y los avisos siguen con Remi bloqueado', (tester) async {
    final h = Harness(initial: _sensitiveSamples());
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);

    final scheduled = h.notifyPlatform.scheduled.values.toList();
    for (final r in _sensitiveSamples()) {
      expect(h.scheduledFor(r.id), isNotEmpty, reason: 'avisos de ${r.id}');
    }
    expectDiscreet(scheduled);
    expect(scheduled.every((n) => n.style == NoticeStyle.alert), isTrue);
    expect(h.notifyPlatform.duplicateSchedules, 0);

    // Lo que los avisos guardan para trabajar con Remi bloqueado tampoco
    // tiene títulos ni montos.
    expectNoSecrets('el almacenamiento de avisos', h.notifyStore.values.values.join('\n'));

    // Bloquear no cancela los avisos: tienen que llegar con Remi bloqueado.
    final before = h.notifyPlatform.scheduled.keys.toSet();
    await lockWithButton(tester);
    expect(h.notifyPlatform.scheduled.keys.toSet(), before);
    expect(h.notifyPlatform.cancelled, isEmpty);
  });

  testWidgets('"Posponer 1 h" desde la notificación: aviso discreto en una hora, el vencimiento no cambia',
      (tester) async {
    final h = Harness(initial: [item('abo', 'Llamar al abogado Sánchez', due: day(1, 11))]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await lockWithButton(tester);

    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.posponer, 'abo'));
    await settle(tester);
    final snooze = h.notifyPlatform.scheduled[NotificationIds.snoozeId('abo')]!;
    expect(snooze.style, NoticeStyle.snooze);
    expectDiscreet([snooze]);
    // Hora de pared (la plataforma falsa programa en la zona de Buenos Aires).
    final inOneHour = h.clock().add(const Duration(hours: 1));
    final at = snooze.at!;
    final wall = DateTime(at.year, at.month, at.day, at.hour, at.minute, at.second);
    expect(wall.difference(inOneHour).inMinutes.abs(), lessThanOrEqualTo(1));

    await unlockWithPin(tester);
    expect((await h.vault.read('abo'))!.due, day(1, 11));
    expect((await h.vault.read('abo'))!.isActive, isTrue);
  });

  testWidgets('"Hecho" con Remi abierto se aplica enseguida y crea el siguiente', (tester) async {
    final h = Harness(initial: [_monthlyTask()]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    expect(h.scheduledFor('exp'), isNotEmpty);

    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.hecho, 'exp'));
    await settle(tester);
    final all = await h.vault.all();
    expect(all.singleWhere((r) => r.id == 'exp').status, ReminderStatus.hecho);
    final next = all.singleWhere((r) => r.id != 'exp');
    expect(next.isActive, isTrue);
    expect(h.scheduledFor('exp'), isEmpty);
    expect(h.scheduledFor(next.id), isNotEmpty);
    expectAcknowledged(h.notifyStore);
  });

  testWidgets('"Hecho" con Remi bloqueado: queda guardado, nunca sin la clave, y se aplica al desbloquear',
      (tester) async {
    final h = Harness(initial: [_monthlyTask()]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    final current = h.scheduledFor('exp').where((n) => n.current).map((n) => n.id).toSet();
    expect(current, isNotEmpty);
    await lockWithButton(tester);
    final sessionsBefore = h.vault.sessions.length;

    // Toca "Hecho" en la notificación con Remi bloqueado.
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.hecho, 'exp'));
    await settle(tester);

    // Se cancelan los avisos de este vencimiento y la acción queda guardada…
    expect(h.notifyPlatform.scheduled.keys.toSet().intersection(current), isEmpty);
    expect(h.notifyStore.values[NotificationService.pendingActionsKey], contains('exp'));
    // …pero la base no se abrió ni se tocó.
    expect(h.vault.sessions.length, sessionsBefore);
    expect(h.vault.isOpen, isFalse);
    expect((await h.vault.read('exp'))!.status, ReminderStatus.activo);
    expect(find.text('Remi está bloqueado'), findsOneWidget);

    // Un PIN equivocado tampoco la aplica.
    await typePin(tester, wrongPin);
    await tapText(tester, 'Entrar');
    expect((await h.vault.read('exp'))!.status, ReminderStatus.activo);
    expect(h.vault.sessions.length, sessionsBefore);

    // Con el PIN correcto se abre la base y se aplica una sola vez.
    await unlockWithPin(tester);
    await settle(tester);
    var all = await h.vault.all();
    expect(all.singleWhere((r) => r.id == 'exp').status, ReminderStatus.hecho);
    final next = all.singleWhere((r) => r.id != 'exp');
    expect(next.isActive, isTrue);
    expect(next.due.month, isNot(day(1, 10).month), reason: 'el siguiente es el mes que viene');
    expectAcknowledged(h.notifyStore);
    expect(h.scheduledFor(next.id), isNotEmpty);

    // Bloquear y volver a entrar no la aplica otra vez (el siguiente sigue activo).
    await lockWithButton(tester);
    await unlockWithPin(tester);
    await settle(tester);
    all = await h.vault.all();
    expect(all.singleWhere((r) => r.id == next.id).isActive, isTrue);
    expect(all, hasLength(2));
  });

  testWidgets('lo que llega desde una notificación se confirma al aplicarlo y no se vuelve a entregar',
      (tester) async {
    final h = Harness(initial: [_monthlyTask(), item('abo', 'Llamar al abogado Sánchez', due: day(1, 11))]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await lockWithButton(tester);
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.hecho, 'exp'));
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.posponer, 'abo'));
    await settle(tester);

    await unlockWithPin(tester);
    await settle(tester);
    expect((await h.vault.read('exp'))!.status, ReminderStatus.hecho);
    final stillStored = h.notifyStore.values.containsKey(NotificationService.pendingActionsKey);

    // Al volver a entrar no llega otra vez.
    await lockWithButton(tester);
    await unlockWithPin(tester);
    await settle(tester);
    final again = h.vault.openSession!.calls.where((c) => c.startsWith('complete:')).toList();
    final all = await h.vault.all();
    expect(all.where((r) => r.isActive && r.title == 'Pagar las expensas'), hasLength(1),
        reason: 'aunque se entregue otra vez, no hay dos "siguientes"');
    expect(again, isEmpty, reason: 'la acción ya aplicada no se vuelve a entregar');
    expect(stillStored, isFalse, reason: 'lo aplicado se confirma (acknowledge) y se borra de lo guardado');
  });

  testWidgets('un "Hecho" viejo de una notificación no vuelve a cerrar algo que se reabrió después',
      (tester) async {
    final h = Harness(initial: [item('abo', 'Llamar al abogado Sánchez', due: day(1, 11))]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await lockWithButton(tester);
    h.notifyPlatform.tap(const ParsedResponse(ResponseKind.hecho, 'abo'));
    await settle(tester);
    await unlockWithPin(tester);
    await settle(tester);
    expect((await h.vault.read('abo'))!.status, ReminderStatus.hecho);

    // La persona lo vuelve a dejar pendiente ("Deshacer" o desde Hechos).
    await h.vault.openSession!.undoComplete('abo');
    await settle(tester);
    expect((await h.vault.read('abo'))!.isActive, isTrue);

    // Bloquear y volver a entrar no debe cerrarlo otra vez por su cuenta.
    await lockWithButton(tester);
    await unlockWithPin(tester);
    await settle(tester);
    expect((await h.vault.read('abo'))!.isActive, isTrue,
        reason: 'el "Hecho" de la notificación ya se aplicó una vez; no se repite');
  });

  testWidgets('"Hecho" con Remi cerrado (isolate de fondo de Android) se aplica al abrir y desbloquear',
      (tester) async {
    final h = Harness(initial: [_monthlyTask(), item('abo', 'Llamar al abogado Sánchez', due: day(1, 11))]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await closeApp(tester);

    // Remi está cerrado: el plugin atiende los botones en otro isolate.
    final background = FakeNotificationPlatform(clock: h.clock.call)
      ..scheduled.addAll(h.notifyPlatform.scheduled);
    await NotificationService.handleInBackground(
      const ParsedResponse(ResponseKind.hecho, 'exp'),
      platform: background,
      store: h.notifyStore,
      clock: h.clock.call,
    );
    await NotificationService.handleInBackground(
      const ParsedResponse(ResponseKind.posponer, 'abo'),
      platform: background,
      store: h.notifyStore,
      clock: h.clock.call,
    );
    expect(background.scheduled.values.where((n) => n.reminderId == 'exp' && n.current), isEmpty);
    expect(background.scheduled, contains(NotificationIds.snoozeId('abo')));
    expectDiscreet(background.scheduled.values);
    expect((await h.vault.read('exp'))!.isActive, isTrue);

    // Se vuelve a abrir Remi (servicio nuevo, mismo almacenamiento).
    final h2 = Harness(
      secureStore: h.secureStore,
      backup: h.backup,
      notifyStore: h.notifyStore,
      vault: h.vault,
      securityClock: h.securityClock,
      clock: h.clock,
    );
    h2.notifyPlatform.scheduled.addAll(background.scheduled);
    await pumpApp(tester, h2);
    expect(find.text('Remi está bloqueado'), findsOneWidget);
    expect((await h.vault.read('exp'))!.isActive, isTrue, reason: 'sin la clave no se aplica');

    await unlockWithPin(tester);
    await settle(tester);
    expect((await h.vault.read('exp'))!.status, ReminderStatus.hecho);
    expect((await h.vault.all()).where((r) => r.isActive && r.title == 'Pagar las expensas'), hasLength(1));
    // Posponer no mueve el vencimiento.
    expect((await h.vault.read('abo'))!.due, day(1, 11));
    expectAcknowledged(h.notifyStore);
    // El pospuesto sigue mientras el recordatorio esté activo.
    expect(h2.notifyPlatform.scheduled, contains(NotificationIds.snoozeId('abo')));
  });
}
