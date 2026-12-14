// Fase 2, avisos de punta a punta con RemiApp:
// - "Me pagó" (la acción "hecho") en una deuda con saldo la completa con un
//   pago "Pagado" por lo que falta, con Remi abierto o bloqueado, y se
//   confirma con `acknowledge`; si llega dos veces, no paga dos veces.
// - Tocar el aviso de un recordatorio con Remi bloqueado: al desbloquear queda
//   abierto su detalle (en la PC elegido; en el celular, su página). El resumen
//   de las 00:00 solo abre Remi.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notify.dart';
import 'package:remi/ui/mobile/mobile_home.dart' show ReminderDetailPage;
import 'package:remi/ui/widgets/reminder_row.dart' show ReminderRow;

import 'flow_harness.dart';

/// Carla debe $ 300 (ya pagó $ 100) y yo le debo $ 120 a Marcos (ya pagué $ 20).
Harness _debts() => Harness(
      people: [person('p-carla', 'Carla Gómez'), person('p-marcos', 'Marcos Díaz')],
      initial: [
        item('d-carla', 'Carla me debe', due: day(-2), allDay: true, type: ReminderType.meDeben, amountCents: 30000, personId: 'p-carla', list: 'Dinero'),
        item('d-marcos', 'Pagarle a Marcos', due: day(3), allDay: true, type: ReminderType.debo, amountCents: 12000, personId: 'p-marcos', list: 'Dinero'),
        item('banco', 'Llamar al banco', due: day(5, 10)),
      ],
      payments: [
        payment('pg-c', 'd-carla', 10000, day(-5, 18)),
        payment('pg-m', 'd-marcos', 2000, day(-1, 9)),
      ],
    );

/// Lo que llega al tocar el botón "hecho" de Android en el aviso actual.
ParsedResponse _doneButton(Harness h, String id) {
  final n = h.scheduledFor(id).firstWhere((n) => n.current && n.hasReminderButtons);
  return parseNotificationResponse(actionId: AndroidActionIds.done, payload: n.payload)!;
}

/// Lo que llega al tocar el cuerpo del aviso de [id].
ParsedResponse _tapBody(Harness h, String id) {
  final n = h.scheduledFor(id).firstWhere((n) => n.hasReminderButtons);
  final r = parseNotificationResponse(payload: n.payload)!;
  expect(r.kind, ResponseKind.ver);
  expect(r.reminderId, id);
  return r;
}

void _expectAcknowledged(Harness h) => expect(
      h.notifyStore.values.containsKey(NotificationService.pendingActionsKey),
      isFalse,
      reason: 'lo aplicado se confirma con acknowledge y no queda guardado',
    );

Future<void> _expectSettled(Harness h, String id, {required String before, required int settlement}) async {
  final r = (await h.vault.read(id))!;
  expect(r.status, ReminderStatus.hecho, reason: '$id queda hecha');
  final paid = await h.vault.livePaymentsOf(id);
  expect(paid, hasLength(2), reason: 'el pago de antes y uno por el saldo');
  expect(paid.where((p) => p.id == before), hasLength(1));
  final s = paid.singleWhere((p) => p.id != before);
  expect(s.amountCents, settlement);
  expect(s.note, 'Pagado');
}

ReminderRow _row(WidgetTester tester, String id) =>
    tester.widget<ReminderRow>(find.byWidgetPredicate((w) => w is ReminderRow && w.reminder.id == id));

void main() {
  setUpAll(() {
    initTimeZones();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  group('"Me pagó" desde la notificación', () {
    testWidgets('con Remi abierto: el botón dice "Me pagó" (y "Pagado" en Debo) y salda lo que falta', (tester) async {
      final h = _debts();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);

      expect(h.scheduledFor('d-carla'), isNotEmpty);
      for (final n in h.scheduledFor('d-carla').where((n) => n.hasReminderButtons)) {
        expect(n.doneLabel, 'Me pagó');
      }
      for (final n in h.scheduledFor('d-marcos').where((n) => n.hasReminderButtons)) {
        expect(n.doneLabel, 'Pagado');
      }

      final carla = _doneButton(h, 'd-carla');
      h.notifyPlatform.tap(carla);
      await settle(tester);
      await _expectSettled(h, 'd-carla', before: 'pg-c', settlement: 20000);
      expect(h.scheduledFor('d-carla'), isEmpty, reason: 'ya no avisa');
      _expectAcknowledged(h);
      expect(checkButtonOf('Carla me debe'), findsNothing, reason: 'sale de Hoy enseguida');

      // Si el mismo botón llega otra vez (se reentrega hasta confirmarse), no paga dos veces.
      h.notifyPlatform.tap(carla);
      await settle(tester);
      expect(await h.vault.livePaymentsOf('d-carla'), hasLength(2));
      _expectAcknowledged(h);

      // "Pagado" en una deuda que debo, también por lo que falta.
      h.notifyPlatform.tap(_doneButton(h, 'd-marcos'));
      await settle(tester);
      await _expectSettled(h, 'd-marcos', before: 'pg-m', settlement: 10000);
      _expectAcknowledged(h);
      expect(find.bySemanticsLabel(r'Deudas: $ 0'), findsOneWidget);
    });

    testWidgets('"Volver a pendiente" en la app deshace el "Me pagó" del aviso y quita el pago "Pagado"',
        (tester) async {
      final h = _debts();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      h.notifyPlatform.tap(_doneButton(h, 'd-carla'));
      await settle(tester);
      await _expectSettled(h, 'd-carla', before: 'pg-c', settlement: 20000);

      await tester.tap(find.bySemanticsLabel(RegExp(r'^Hechos: ')));
      await settle(tester);
      await tapText(tester, 'Carla me debe');
      expect(inDetail(find.text('Pagado')), findsOneWidget);
      await tapFinder(tester, inDetail(find.text('Volver a pendiente')));
      await waitSnack(tester);
      final back = (await h.vault.read('d-carla'))!;
      expect(back.status, ReminderStatus.activo);
      expect((await h.vault.livePaymentsOf('d-carla')).map((p) => p.id), ['pg-c'],
          reason: 'el pago que puso el aviso se va; el de antes queda');
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
      expect(h.scheduledFor('d-carla'), isNotEmpty, reason: 'vuelve a avisar');
    });

    testWidgets('con Remi bloqueado: espera sin tocar la base y se aplica al desbloquear', (tester) async {
      final h = _debts();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      final carla = _doneButton(h, 'd-carla');
      await lockWithButton(tester);

      h.notifyPlatform.tap(carla);
      await settle(tester);
      expect(h.vault.isOpen, isFalse);
      expect((await h.vault.read('d-carla'))!.isActive, isTrue, reason: 'sin la clave no se toca nada');
      expect(await h.vault.livePaymentsOf('d-carla'), hasLength(1));
      expect(h.notifyStore.values.containsKey(NotificationService.pendingActionsKey), isTrue,
          reason: 'queda guardado hasta desbloquear');

      await unlockWithPin(tester);
      await _expectSettled(h, 'd-carla', before: 'pg-c', settlement: 20000);
      _expectAcknowledged(h);
      expect(find.text('Carla me debe'), findsNothing, reason: 'ya no está pendiente en Hoy');

      // En Dinero ya no figura; en Debo sigue Marcos con su saldo.
      await phoneTab(tester, 'Dinero');
      expect(find.text('Nadie te debe nada.'), findsOneWidget);
    });
  });

  group('abrir un recordatorio desde su notificación', () {
    testWidgets('PC: con Remi bloqueado, al desbloquear queda elegido y con su detalle', (tester) async {
      final h = _debts();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      expect(inDetail(find.text('Carla me debe')), findsOneWidget, reason: 'sin pedir nada, el primero');
      final tap = _tapBody(h, 'd-marcos');
      await lockWithButton(tester);

      h.notifyPlatform.tap(tap);
      await settle(tester);
      expect(h.vault.isOpen, isFalse, reason: 'tocar el aviso no desbloquea');
      expect(find.text('Remi está bloqueado'), findsOneWidget);

      await unlockWithPin(tester);
      expect(inDetail(find.text('Pagarle a Marcos')), findsOneWidget, reason: 'su detalle a la derecha');
      expect(inDetail(find.text(r'Debes, de $ 120 · 17 % pagado')), findsOneWidget);
      expect(_row(tester, 'd-marcos').selected, isTrue, reason: 'elegido en la lista');
      expect(_row(tester, 'd-carla').selected, isFalse);

      // Bloquear y entrar otra vez no lo vuelve a abrir.
      await tapText(tester, 'Carla me debe');
      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(inDetail(find.text('Carla me debe')), findsOneWidget, reason: 'el pedido se usó una sola vez');
    });

    testWidgets('PC: con Remi abierto y en otra vista, lo abre enseguida', (tester) async {
      final h = _debts();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Pagos: ')));
      await settle(tester);
      h.notifyPlatform.tap(_tapBody(h, 'banco'));
      await settle(tester);
      expect(inDetail(find.text('Llamar al banco')), findsOneWidget);
    });

    testWidgets('celular: con Remi bloqueado, al desbloquear queda abierta su página', (tester) async {
      final h = _debts();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      final tap = _tapBody(h, 'd-marcos');
      await phoneTab(tester, 'Hoy');
      await lockWithButton(tester);

      h.notifyPlatform.tap(tap);
      await settle(tester);
      await unlockWithPin(tester);
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      expect(inDetail(find.text('Pagarle a Marcos')), findsOneWidget);
      expect(inDetail(find.text('Registrar pago')), findsOneWidget);

      // "Volver" lleva a Hoy; bloquear y entrar no la vuelve a abrir.
      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      expect(find.byType(ReminderDetailPage), findsNothing);
      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(find.byType(ReminderDetailPage), findsNothing);
    });

    testWidgets('celular: con Remi abierto, abre su página enseguida', (tester) async {
      final h = _debts();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await phoneTab(tester, 'Dinero');
      h.notifyPlatform.tap(_tapBody(h, 'banco'));
      await settle(tester);
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      expect(inDetail(find.text('Llamar al banco')), findsOneWidget);
    });

    testWidgets('el resumen de las 00:00 solo abre Remi (PC y celular)', (tester) async {
      final summary = parseNotificationResponse(payload: NotificationPayloads.summary)!;
      expect(summary.kind, ResponseKind.resumen);

      // PC: el detalle es el de siempre (el primero de Hoy).
      final h = _debts();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await lockWithButton(tester);
      h.notifyPlatform.tap(summary);
      await settle(tester);
      expect(h.vault.isOpen, isFalse);
      await unlockWithPin(tester);
      expect(inDetail(find.text('Carla me debe')), findsOneWidget);
      expect(_row(tester, 'd-marcos').selected, isFalse);
      await closeApp(tester);

      // Celular: queda en Hoy, sin abrir ningún detalle.
      final p = _debts();
      await pumpApp(tester, p, size: phoneSize);
      await firstRunThroughUi(tester);
      await lockWithButton(tester);
      p.notifyPlatform.tap(summary);
      await settle(tester);
      await unlockWithPin(tester);
      expect(find.byType(ReminderDetailPage), findsNothing);
      expect(find.text('† | Hoy'), findsOneWidget);
    });

    testWidgets('el aviso de algo que ya no existe no abre nada ni rompe', (tester) async {
      final h = _debts();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      final tap = _tapBody(h, 'banco');
      await h.vault.store.delete('banco');
      await settle(tester);
      await lockWithButton(tester);
      h.notifyPlatform.tap(tap);
      await settle(tester);
      await unlockWithPin(tester);
      expect(find.byType(ReminderDetailPage), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}
