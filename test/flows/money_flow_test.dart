// Fase 2 (Dinero), de punta a punta con RemiApp, en la PC y en el celular:
// deuda en dólares con una persona nueva desde el editor, pagos parciales
// (saldo, porcentaje e historial), el pago que salda la deuda y "Deshacer",
// "Me pagó" en una deuda con saldo, totales siempre separados por moneda y la
// lista de Personas (crear, editar y borrar con confirmación).
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/ui/editor/reminder_editor.dart' show ReminderEditor;
import 'package:remi/ui/format.dart' show dayMonth;
import 'package:remi/ui/mobile/mobile_home.dart' show ReminderDetailPage;
import 'package:remi/ui/money/people_screen.dart' show PeopleScreen;

import 'flow_harness.dart';

const _carlaId = 'p-carla';

/// Dentro de la pantalla (o el cuadro) de Personas.
Finder _inPeople(Finder f) => find.descendant(of: find.byType(PeopleScreen), matching: f);

/// Carla debe $ 300 y ya pagó $ 100 (hace 5 días). Venció hace 2 días.
Harness _carlaHarness() => Harness(
      people: [person(_carlaId, 'Carla Gómez', phone: '11 2345 6789')],
      initial: [
        item('d-carla', 'Carla me debe',
            due: day(-2),
            allDay: true,
            type: ReminderType.meDeben,
            amountCents: 30000,
            personId: _carlaId,
            list: 'Dinero'),
      ],
      payments: [payment('pg-1', 'd-carla', 10000, day(-5, 18))],
    );

/// En el editor ya abierto: "Me deben" en dólares, con "Nueva persona".
Future<void> _fillUsdDebtWithNewPerson(WidgetTester tester) async {
  expect(find.byType(ReminderEditor), findsOneWidget);
  await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Me deben'));
  await tester.enterText(field('Título'), 'Rocío me debe');
  await tester.enterText(field('Monto'), '250');
  await tapFinder(tester, find.widgetWithText(ChoiceChip, r'Dólares (US$)'));
  expect(find.text('Persona'), findsOneWidget, reason: 'el selector de persona de las deudas');

  await tapFinder(tester, find.widgetWithText(ActionChip, 'Nueva persona'));
  expect(inAlert(find.text('Nueva persona')), findsOneWidget);
  await tester.enterText(inAlert(field('Nombre')), 'Rocío Ibarra');
  await tester.enterText(inAlert(field('Teléfono (opcional)')), '11 4444-5555');
  await tapFinder(tester, inAlert(find.text('Guardar')));
  expect(find.byType(AlertDialog), findsNothing);
  final chip = tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Rocío Ibarra'));
  expect(chip.selected, isTrue, reason: 'la persona nueva queda elegida');

  await tapFinder(tester, find.descendant(of: find.byType(ReminderEditor), matching: find.text('Guardar')));
  await waitSnack(tester);
  expect(find.textContaining('Guardado para'), findsOneWidget);
  expect(find.byType(ReminderEditor), findsNothing);
}

/// Lo guardado: la persona nueva y la deuda en dólares que la nombra.
Future<Reminder> _expectUsdDebtSaved(Harness h) async {
  final people = await h.vault.people();
  expect(people, hasLength(1));
  final rocio = people.single;
  expect(rocio.name, 'Rocío Ibarra');
  expect(rocio.phone, '11 4444-5555');
  expect(rocio.deleted, isFalse);
  expect(rocio.updatedAt, isNotNull, reason: 'sello de cambio');
  final debt = (await h.vault.all()).single;
  expect(debt.type, ReminderType.meDeben);
  expect(debt.title, 'Rocío me debe');
  expect(debt.currency, 'USD');
  expect(debt.amountCents, 25000);
  expect(debt.personId, rocio.id);
  expect(debt.listName, 'Dinero');
  expect(debt.isActive, isTrue);
  return debt;
}

/// Registra un pago desde el detalle (con el saldo como sugerencia).
Future<void> _payFromDetail(
  WidgetTester tester, {
  required String suggested,
  String? amount,
  String note = '',
}) async {
  await tapFinder(tester, inDetail(find.text('Registrar pago')));
  expect(inAlert(find.text('Registrar pago')), findsOneWidget);
  expect(inAlert(find.text(suggested)), findsOneWidget, reason: 'el saldo como sugerencia');
  expect(inAlert(find.text('Hoy')), findsOneWidget, reason: 'la fecha de hoy');
  if (amount != null) await tester.enterText(inAlert(field('Monto del pago')), amount);
  if (note.isNotEmpty) await tester.enterText(inAlert(field('Nota (opcional)')), note);
  await tapFinder(tester, inAlert(find.text('Guardar')));
  await waitSnack(tester);
}

/// Saldo, "X % pagado" e historial de la deuda de Rocío tras pagar US$ 100.
void _expectRocioAfterPartial() {
  expect(inDetail(find.text(r'US$ 150')), findsOneWidget, reason: 'el saldo');
  expect(inDetail(find.text(r'Te debe, de US$ 250 · 40 % pagado')), findsOneWidget);
  expect(inDetail(find.text('Historial')), findsOneWidget);
  expect(inDetail(find.text('Transferencia')), findsOneWidget);
  expect(inDetail(find.text(r'−US$ 100')), findsOneWidget);
  expect(inDetail(find.text(dayMonth(today()))), findsOneWidget, reason: 'la fecha del pago');
  expect(inDetail(find.text('Rocío Ibarra')), findsOneWidget, reason: 'la fila Persona');
}

Future<void> _expectRocioPaymentSaved(Harness h, String debtId) async {
  final paid = await h.vault.livePaymentsOf(debtId);
  expect(paid, hasLength(1));
  expect(paid.single.amountCents, 10000);
  expect(paid.single.note, 'Transferencia');
  expect(dayMonth(paid.single.date), dayMonth(today()));
  expect((await h.vault.read(debtId))!.isActive, isTrue, reason: 'un pago parcial no la completa');
}

void main() {
  setUpAll(() {
    initTimeZones();
    // Un toque que no llega al botón es un error de la prueba, no un aviso.
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  group('deuda en dólares con persona nueva, desde el editor', () {
    testWidgets('PC: se guarda con la persona y un pago parcial muestra saldo, % e historial', (tester) async {
      final h = Harness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);

      await tester.tap(find.byTooltip('Nuevo recordatorio'));
      await settle(tester);
      await _fillUsdDebtWithNewPerson(tester);
      final debt = await _expectUsdDebtSaved(h);

      // Queda elegida y su detalle se ve a la derecha.
      expect(inDetail(find.text('Rocío me debe')), findsOneWidget);
      expect(inDetail(find.text(r'US$ 250')), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de US$ 250 · 0 % pagado')), findsOneWidget);
      expect(inDetail(find.text('Rocío Ibarra')), findsOneWidget);
      expect(find.bySemanticsLabel(r'Deudas: US$ 250'), findsOneWidget, reason: r'solo dólares: la tarjeta en US$');

      await _payFromDetail(tester, suggested: '250', amount: '100', note: 'Transferencia');
      expect(find.text(r'Pago de US$ 100 registrado'), findsOneWidget);
      await _expectRocioPaymentSaved(h, debt.id);
      _expectRocioAfterPartial();
      expect(find.bySemanticsLabel(r'Deudas: US$ 150'), findsOneWidget);

      // "Deshacer" quita el pago.
      await tapText(tester, 'Deshacer');
      expect(await h.vault.livePaymentsOf(debt.id), isEmpty);
      expect(inDetail(find.text(r'Te debe, de US$ 250 · 0 % pagado')), findsOneWidget);
      expect(inDetail(find.text('Historial')), findsNothing);

      // Otra vez, para dejarlo pagado en parte.
      await waitSnack(tester);
      await _payFromDetail(tester, suggested: '250', amount: '100', note: 'Transferencia');
      _expectRocioAfterPartial();
    });

    testWidgets('celular: se ve en Dinero por persona y el pago parcial en su detalle', (tester) async {
      final h = Harness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await settle(tester);
      await _fillUsdDebtWithNewPerson(tester);
      final debt = await _expectUsdDebtSaved(h);
      expect(find.text('Rocío me debe'), findsOneWidget, reason: 'en Hoy');

      // Dinero → "Me deben" → Rocío → su deuda.
      await phoneTab(tester, 'Dinero');
      expect(find.widgetWithText(ChoiceChip, 'Me deben'), findsOneWidget);
      expect(find.text(r'US$ 250'), findsNWidgets(2), reason: 'total "Te deben" y el saldo de Rocío');
      expect(find.bySemanticsLabel(r'Rocío Ibarra. 1 deuda. US$ 250'), findsOneWidget);
      await tapText(tester, 'Rocío Ibarra');
      expect(find.text('† | Rocío Ibarra'), findsOneWidget);
      expect(find.text('11 4444-5555'), findsOneWidget);
      expect(find.text(r'Te debe US$ 250'), findsOneWidget);
      await tapText(tester, 'Rocío me debe');
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de US$ 250 · 0 % pagado')), findsOneWidget);

      await _payFromDetail(tester, suggested: '250', amount: '100', note: 'Transferencia');
      expect(find.text(r'Pago de US$ 100 registrado'), findsOneWidget);
      await _expectRocioPaymentSaved(h, debt.id);
      _expectRocioAfterPartial();

      // Al volver, la persona y el total muestran el saldo nuevo.
      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      expect(find.text(r'Te debe US$ 150'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      expect(find.bySemanticsLabel(r'Rocío Ibarra. 1 deuda. US$ 150'), findsOneWidget);
      expect(find.text(r'US$ 250'), findsNothing);
    });
  });

  group('pago que salda la deuda', () {
    testWidgets('PC: queda hecha, "Ya no te debe nada", y "Deshacer" la vuelve activa con su saldo', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      expect(inDetail(find.text(r'$ 200')), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
      expect(inDetail(find.text(r'−$ 100')), findsOneWidget);
      expect(find.bySemanticsLabel(r'Deudas: $ 200'), findsOneWidget);

      // Pagar el saldo que sugiere el cuadro.
      await _payFromDetail(tester, suggested: '200');
      expect(find.text('Pago registrado. Ya no te debe nada'), findsOneWidget);
      final done = (await h.vault.read('d-carla'))!;
      expect(done.status, ReminderStatus.hecho);
      final paid = await h.vault.livePaymentsOf('d-carla');
      expect(paid.map((p) => p.amountCents).toList()..sort(), [10000, 20000]);
      expect(checkButtonOf('Carla me debe'), findsNothing, reason: 'ya no está pendiente en Hoy');
      expect(inDetail(find.text('Volver a pendiente')), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 100 % pagado')), findsOneWidget);
      expect(find.bySemanticsLabel(r'Deudas: $ 0'), findsOneWidget);
      expect(h.scheduledFor('d-carla'), isEmpty, reason: 'saldada: deja de avisar');

      await tapText(tester, 'Deshacer');
      expect(h.scheduledFor('d-carla'), isNotEmpty, reason: 'activa otra vez: vuelve a avisar');
      final back = (await h.vault.read('d-carla'))!;
      expect(back.status, ReminderStatus.activo);
      final left = await h.vault.livePaymentsOf('d-carla');
      expect(left.single.id, 'pg-1', reason: 'solo queda el pago de antes');
      expect(balanceCents(back, left), 20000);
      expect(checkButtonOf('Carla me debe'), findsOneWidget, reason: 'vuelve a Hoy');
      expect(inDetail(find.text(r'$ 200')), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
      expect(find.bySemanticsLabel(r'Deudas: $ 200'), findsOneWidget);
    });

    testWidgets('celular: desde el detalle, y "Deshacer" la vuelve activa', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      expect(find.byType(ReminderDetailPage), findsOneWidget);

      await _payFromDetail(tester, suggested: '200');
      expect(find.text('Pago registrado. Ya no te debe nada'), findsOneWidget);
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 100 % pagado')), findsOneWidget);

      await tapText(tester, 'Deshacer');
      final back = (await h.vault.read('d-carla'))!;
      expect(back.status, ReminderStatus.activo);
      expect(balanceCents(back, await h.vault.livePaymentsOf('d-carla')), 20000);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
      expect(inDetail(find.text('Me pagó')), findsOneWidget);

      // En Dinero vuelve a figurar con su saldo.
      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      await phoneTab(tester, 'Dinero');
      expect(find.bySemanticsLabel(r'Carla Gómez. 1 deuda. $ 200'), findsOneWidget);
    });

    testWidgets('PC: borrar del historial el pago que la saldó la vuelve activa; "Deshacer" la salda otra vez',
        (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await _payFromDetail(tester, suggested: '200');
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      final settling = (await h.vault.livePaymentsOf('d-carla')).singleWhere((p) => p.id != 'pg-1');

      // Se deja ir el aviso y se borra ese pago desde el historial.
      for (var i = 0; i < 5; i++) {
        await tester.pump(const Duration(seconds: 2));
      }
      await settle(tester);
      await tapFinder(tester, inDetail(find.byTooltip('Borrar pago del ${dayMonth(settling.date)}')));
      await waitSnack(tester);
      expect(find.text('Pago borrado'), findsOneWidget);
      final reopened = (await h.vault.read('d-carla'))!;
      expect(reopened.status, ReminderStatus.activo, reason: 'sin ese pago vuelve a tener saldo');
      expect(balanceCents(reopened, await h.vault.livePaymentsOf('d-carla')), 20000);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
      expect(checkButtonOf('Carla me debe'), findsOneWidget, reason: 'vuelve a Hoy');

      await tapText(tester, 'Deshacer');
      final again = (await h.vault.read('d-carla'))!;
      expect(again.status, ReminderStatus.hecho, reason: 'el pago vuelve y la salda de nuevo');
      expect(balanceCents(again, await h.vault.livePaymentsOf('d-carla')), 0);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 100 % pagado')), findsOneWidget);
    });

    testWidgets('PC: bajar el monto a lo que ya pagó deja el saldo en cero y la completa', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await tapFinder(tester, inDetail(find.text('Editar')));
      await tester.enterText(field('Monto'), '100');
      await tapFinder(tester, find.descendant(of: find.byType(ReminderEditor), matching: find.text('Guardar')));
      await waitSnack(tester);
      expect(find.text('Cambios guardados'), findsOneWidget);
      final edited = (await h.vault.read('d-carla'))!;
      expect(edited.amountCents, 10000);
      expect(balanceCents(edited, await h.vault.livePaymentsOf('d-carla')), 0, reason: 'ya pagó los \$ 100');
      expect(inDetail(find.text(r'Te debe, de $ 100 · 100 % pagado')), findsOneWidget);
      // "La deuda se completa sola cuando el saldo llega a cero" (PLAN.md, fase 2).
      expect(edited.status, ReminderStatus.hecho,
          reason: 'con saldo cero no debería seguir activa (ni avisando "te debe")');
    });

    testWidgets('PC: un pago de más la salda sin saldo negativo', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await _payFromDetail(tester, suggested: '200', amount: '500');
      expect(find.text('Pago registrado. Ya no te debe nada'), findsOneWidget);
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      // Una deuda ya hecha muestra su monto original (no "$ 0"); el saldo cero se ve en "100 % pagado".
      expect(inDetail(find.text(r'$ 300')), findsOneWidget);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 100 % pagado')), findsOneWidget);
      expect(inDetail(find.text(r'−$ 500')), findsOneWidget);
      expect(find.textContaining('−200'), findsNothing);
      expect(find.textContaining(r'−$ 200'), findsNothing);
    });
  });

  group('al bloquear con algo de Dinero abierto no queda nada a la vista', () {
    const secrets = ['Carla', 'Gómez', '2345', '200', '300', 'Transferencia', 'Mensaje para'];

    void expectLockedAndClean(WidgetTester tester) {
      expect(find.text('Remi está bloqueado'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
      final text = allVisibleText(tester);
      expect(text, isNot(contains(r'$')));
      for (final s in secrets) {
        expect(text, isNot(contains(s)), reason: 'después de bloquear no debe verse "$s"');
      }
    }

    testWidgets('PC: cuadro "Registrar pago" a medio escribir + "Bloquear" de la bandeja: no se guarda nada',
        (tester) async {
      final h = _carlaHarness();
      final shell = h.makeShell();
      await pumpApp(tester, h, withShell: true);
      await shell.init(const []);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await tapFinder(tester, inDetail(find.text('Registrar pago')));
      await tester.enterText(inAlert(field('Nota (opcional)')), 'Transferencia');

      h.tray!.select('Bloquear');
      await settle(tester);
      expectLockedAndClean(tester);
      expect(await h.vault.livePaymentsOf('d-carla'), hasLength(1), reason: 'el pago a medio escribir no se guarda');

      await unlockWithPin(tester);
      expect(find.byType(AlertDialog), findsNothing);
      await shell.dispose();
    });

    testWidgets('PC: mensaje para cobrar abierto + "Bloquear" de la bandeja', (tester) async {
      final h = _carlaHarness();
      final shell = h.makeShell();
      await pumpApp(tester, h, withShell: true);
      await shell.init(const []);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await tapFinder(tester, inDetail(find.text('Mensaje')));
      expect(find.textContaining('Mensaje para Carla'), findsOneWidget);

      h.tray!.select('Bloquear');
      await settle(tester);
      expectLockedAndClean(tester);
      await shell.dispose();
    });

    testWidgets('PC: Personas y el cuadro de una persona abiertos + "Bloquear" de la bandeja', (tester) async {
      final h = _carlaHarness();
      final shell = h.makeShell();
      await pumpApp(tester, h, withShell: true);
      await shell.init(const []);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Personas');
      await tapFinder(tester, find.descendant(of: find.byType(PeopleScreen), matching: find.text('Carla Gómez')));
      expect(inAlert(find.text('Editar persona')), findsOneWidget);

      h.tray!.select('Bloquear');
      await settle(tester);
      expectLockedAndClean(tester);
      await shell.dispose();
    });

    testWidgets('celular: hoja del mensaje abierta y se minimiza la app', (tester) async {
      addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
      final h = _carlaHarness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await tapFinder(tester, inDetail(find.text('Mensaje')));
      expect(find.byType(BottomSheet), findsOneWidget);

      moveLifecycle(tester, AppLifecycleState.hidden);
      moveLifecycle(tester, AppLifecycleState.resumed);
      await settle(tester);
      expectLockedAndClean(tester);
      await unlockWithPin(tester);
      expect(find.byType(BottomSheet), findsNothing);
      expect(find.byType(ReminderDetailPage), findsNothing);
    });

    testWidgets(r'celular: aviso "Pago de $ 50 registrado" a la vista + candado', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await _payFromDetail(tester, suggested: '200', amount: '50');
      expect(find.text(r'Pago de $ 50 registrado'), findsOneWidget);
      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      await lockWithButton(tester);
      expectLockedAndClean(tester);
      expect(await h.vault.livePaymentsOf('d-carla'), hasLength(2), reason: 'el pago hecho sigue (no se deshizo solo)');
    });
  });

  group('"Me pagó" en una deuda con saldo', () {
    testWidgets('PC: registra un pago "Pagado" por lo que falta y "Deshacer" lo quita', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');

      await tapFinder(tester, inDetail(find.text('Me pagó')));
      await waitSnack(tester);
      expect(find.text('Deshacer'), findsOneWidget);
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      final paid = await h.vault.livePaymentsOf('d-carla');
      final settled = paid.singleWhere((p) => p.id != 'pg-1');
      expect(settled.amountCents, 20000, reason: 'lo que faltaba');
      expect(settled.note, 'Pagado');
      expect(inDetail(find.text('Pagado')), findsOneWidget, reason: 'en el historial');
      expect(inDetail(find.text(r'−$ 200')), findsOneWidget);

      await tapText(tester, 'Deshacer');
      final back = (await h.vault.read('d-carla'))!;
      expect(back.status, ReminderStatus.activo);
      final left = await h.vault.livePaymentsOf('d-carla');
      expect(left.map((p) => p.id), ['pg-1'], reason: '"Deshacer" quita solo el pago "Pagado"');
      expect(balanceCents(back, left), 20000);
      expect(inDetail(find.text('Pagado')), findsNothing);
      expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
    });

    testWidgets('PC: también con el círculo de la fila', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapCheckButton(tester, 'Carla me debe');
      await waitSnack(tester);
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      expect(
        (await h.vault.livePaymentsOf('d-carla')).where((p) => p.note == 'Pagado').single.amountCents,
        20000,
      );
      await tapText(tester, 'Deshacer');
      expect((await h.vault.read('d-carla'))!.isActive, isTrue);
      expect((await h.vault.livePaymentsOf('d-carla')).map((p) => p.id), ['pg-1']);
    });

    testWidgets('celular: "Me pagó" cierra el detalle y "Deshacer" lo revierte', (tester) async {
      final h = _carlaHarness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Carla me debe');
      await tapFinder(tester, inDetail(find.text('Me pagó')));
      await waitSnack(tester);
      expect(find.byType(ReminderDetailPage), findsNothing);
      expect((await h.vault.read('d-carla'))!.status, ReminderStatus.hecho);
      expect((await h.vault.livePaymentsOf('d-carla')).where((p) => p.note == 'Pagado'), hasLength(1));
      await tapText(tester, 'Deshacer');
      expect((await h.vault.read('d-carla'))!.isActive, isTrue);
      expect((await h.vault.livePaymentsOf('d-carla')).map((p) => p.id), ['pg-1']);
    });
  });

  group('totales por moneda (pesos y dólares nunca se suman)', () {
    // Te deben: $ 200 (Carla) + $ 150 (Juan, sin persona) = $ 350, y
    // US$ 50 (Ana) + US$ 30 (Carla: 80 − 50 pagados) = US$ 80. Debes $ 120.
    // Facturas: $ 45.000 (Luz) y US$ 20 (Hosting), las dos de hoy.
    Harness mixed() => Harness(
          people: [
            person(_carlaId, 'Carla Gómez', phone: '11 2345 6789'),
            person('p-ana', 'Ana Ruiz'),
            person('p-marcos', 'Marcos Díaz'),
          ],
          initial: [
            item('c-ars', 'Carla me debe', due: day(3), allDay: true, type: ReminderType.meDeben, amountCents: 20000, personId: _carlaId, list: 'Dinero'),
            item('c-usd', 'Carla me debe dólares', due: day(4), allDay: true, type: ReminderType.meDeben, amountCents: 8000, currency: 'USD', personId: _carlaId, list: 'Dinero'),
            item('juan', 'Juan me debe', due: day(5), allDay: true, type: ReminderType.meDeben, amountCents: 15000, list: 'Dinero'),
            item('ana', 'Ana me debe', due: day(6), allDay: true, type: ReminderType.meDeben, amountCents: 5000, currency: 'USD', personId: 'p-ana', list: 'Dinero'),
            item('marcos', 'Pagarle a Marcos', due: day(7), allDay: true, type: ReminderType.debo, amountCents: 12000, personId: 'p-marcos', list: 'Dinero'),
            item('luz', 'Luz', due: day(0), allDay: true, type: ReminderType.factura, amountCents: 4500000, list: 'Casa'),
            item('host', 'Hosting', due: day(0), allDay: true, type: ReminderType.factura, amountCents: 2000, currency: 'USD', list: 'Casa'),
            item('gas', 'Gas', due: day(0), allDay: true, type: ReminderType.factura, amountCents: 1800000, status: ReminderStatus.hecho, list: 'Casa'),
          ],
          payments: [payment('pg-usd', 'c-usd', 5000, day(-1, 10))],
        );

    /// Ninguna suma de pesos con dólares en pantalla.
    void expectNoMixedSums(WidgetTester tester) {
      final text = allVisibleText(tester);
      for (final wrong in ['430', '230', '280', '480', '45.020']) {
        expect(text, isNot(contains(' $wrong')), reason: 'nadie suma pesos con dólares ($wrong)');
      }
    }

    testWidgets('PC: tarjeta Deudas "\$ 350 + US\$", vista Deudas por persona y Pagos', (tester) async {
      final h = mixed();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);

      expect(find.text(r'$ 350 + US$'), findsOneWidget, reason: 'tarjeta Deudas');
      expect(find.bySemanticsLabel(r'Deudas: $ 350, más dólares'), findsOneWidget);
      expectNoMixedSums(tester);

      await tester.tap(find.bySemanticsLabel(RegExp(r'^Deudas: ')));
      await settle(tester);
      expect(find.text('por persona'), findsOneWidget);
      expect(find.text(r'Te deben $ 350 + US$ 80'), findsOneWidget);
      expect(find.text(r'Debes $ 120'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Carla Gómez, te debe $ 200 + US$ 30'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Ana Ruiz, te debe US$ 50'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Marcos Díaz, le debes $ 120'), findsOneWidget);
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);
      expectNoMixedSums(tester);

      await tester.tap(find.bySemanticsLabel(RegExp(r'^Pagos: ')));
      await settle(tester);
      expect(find.text(r'Faltan $ 45.000 + US$ 20'), findsOneWidget);
      expect(find.text(r'Pagadas $ 18.000'), findsOneWidget);
      expect(find.bySemanticsLabel('Pendientes, 2'), findsOneWidget);
      expect(find.bySemanticsLabel('Pagadas, 1'), findsOneWidget);
      expectNoMixedSums(tester);
    });

    testWidgets('celular: pestaña Dinero con cada moneda por separado', (tester) async {
      final h = mixed();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await phoneTab(tester, 'Dinero');

      Finder totalsLine(String label, String value) => find.ancestor(
            of: find.text(value),
            matching: find.ancestor(of: find.text(label), matching: find.byType(Row)),
          );
      expect(totalsLine('Te deben', r'$ 350 + US$ 80'), findsWidgets);
      expect(totalsLine('Debes', r'$ 120'), findsWidgets);
      expect(totalsLine('Facturas por pagar', r'$ 45.000 + US$ 20'), findsWidgets);
      expect(totalsLine('Facturas pagadas', r'$ 18.000'), findsWidgets);
      expect(find.bySemanticsLabel(r'Carla Gómez. 2 deudas. $ 200 + US$ 30'), findsOneWidget);
      expect(find.bySemanticsLabel(r'Ana Ruiz. 1 deuda. US$ 50'), findsOneWidget);
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);
      expect(find.text('Juan me debe'), findsOneWidget);
      expectNoMixedSums(tester);

      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Debo'));
      expect(find.bySemanticsLabel(r'Marcos Díaz. 1 deuda. $ 120'), findsOneWidget);

      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Facturas del mes'));
      expect(find.text(r'$ 45.000'), findsOneWidget);
      expect(find.text(r'US$ 20'), findsOneWidget);
      expectNoMixedSums(tester);

      // Por persona: Carla, con pesos y dólares por separado.
      await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Me deben'));
      await tapText(tester, 'Carla Gómez');
      expect(find.text(r'Te debe $ 200 + US$ 30'), findsOneWidget);
      expect(find.text('Carla me debe'), findsOneWidget);
      expect(find.text('Carla me debe dólares'), findsOneWidget);
      expect(find.text(r'US$ 30'), findsOneWidget, reason: 'el saldo de la deuda en dólares');
    });
  });

  group('Personas', () {
    Harness withLucia() => Harness(
          people: [person('p-lu', 'Lucía Pérez')],
          initial: [
            item('d-lu', 'Lucía me debe', due: day(2), allDay: true, type: ReminderType.meDeben, amountCents: 9000, personId: 'p-lu', list: 'Dinero'),
          ],
        );

    /// Crear (el nombre vacío no se guarda), editar y borrar con confirmación,
    /// dentro de la pantalla de Personas ya abierta.
    Future<void> crud(WidgetTester tester, Harness h) async {
      expect(_inPeople(find.text('† | Personas')), findsOneWidget);
      expect(_inPeople(find.text('Lucía Pérez')), findsOneWidget);

      // Nueva, sin nombre (o solo espacios): no se guarda.
      await tapFinder(tester, _inPeople(find.text('Nueva persona')));
      await tapFinder(tester, inAlert(find.text('Guardar')));
      expect(inAlert(find.text('Escribe el nombre')), findsOneWidget);
      await tester.enterText(inAlert(field('Nombre')), '   ');
      await tester.enterText(inAlert(field('Teléfono (opcional)')), '351 555 1234');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      expect(inAlert(find.text('Escribe el nombre')), findsOneWidget);
      expect(await h.vault.people(), hasLength(1), reason: 'sin nombre no se guarda nada');

      await tester.enterText(inAlert(field('Nombre')), 'Mario Benítez');
      await tester.enterText(inAlert(field('Notas (opcional)')), 'Vecino del 4°');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      expect(find.byType(AlertDialog), findsNothing);
      final mario = (await h.vault.people()).singleWhere((p) => p.name == 'Mario Benítez');
      expect(mario.phone, '351 555 1234');
      expect(mario.notes, 'Vecino del 4°');
      expect(_inPeople(find.text('Mario Benítez')), findsOneWidget);
      expect(_inPeople(find.text('351 555 1234')), findsOneWidget);

      // Editar: vaciar el nombre no se guarda; otro nombre sí.
      await tapFinder(tester, _inPeople(find.text('Lucía Pérez')));
      expect(inAlert(find.text('Editar persona')), findsOneWidget);
      await tester.enterText(inAlert(field('Nombre')), '');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      expect(inAlert(find.text('Escribe el nombre')), findsOneWidget);
      expect((await h.vault.people()).singleWhere((p) => p.id == 'p-lu').name, 'Lucía Pérez');
      await tester.enterText(inAlert(field('Nombre')), 'Lucía Paz');
      await tester.enterText(inAlert(field('Teléfono (opcional)')), '11 5555 0000');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      final lu = (await h.vault.people()).singleWhere((p) => p.id == 'p-lu');
      expect(lu.name, 'Lucía Paz');
      expect(lu.phone, '11 5555 0000');
      expect(_inPeople(find.text('Lucía Paz')), findsOneWidget);
      expect(_inPeople(find.text('Lucía Pérez')), findsNothing);

      // Borrar: "Cancelar" no borra; "Borrar" sí, y su deuda queda sin persona.
      await tapFinder(tester, _inPeople(find.text('Lucía Paz')));
      await tapFinder(tester, inAlert(find.text('Borrar persona')));
      expect(inAlert(find.text('¿Borrar a Lucía Paz?')), findsOneWidget);
      await tapFinder(tester, inAlert(find.text('Cancelar')));
      expect((await h.vault.people()).singleWhere((p) => p.id == 'p-lu').deleted, isFalse);
      expect(inAlert(find.text('Editar persona')), findsOneWidget, reason: 'vuelve al cuadro de la persona');
      await tapFinder(tester, inAlert(find.text('Borrar persona')));
      await tapFinder(tester, inAlert(find.text('Borrar')));
      await waitSnack(tester);
      expect(find.text('Lucía Paz se borró'), findsOneWidget);
      expect(find.byType(AlertDialog), findsNothing);
      expect((await h.vault.people()).singleWhere((p) => p.id == 'p-lu').deleted, isTrue);
      expect((await h.vault.read('d-lu'))!.personId, isNull, reason: 'la deuda queda sin persona');
      expect(_inPeople(find.text('Lucía Paz')), findsNothing);
      expect(_inPeople(find.text('Mario Benítez')), findsOneWidget);
    }

    testWidgets('PC: desde la barra lateral; la deuda de la borrada queda "Sin persona"', (tester) async {
      final h = withLucia();
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapText(tester, 'Personas');
      await crud(tester, h);

      await tester.tap(find.byTooltip('Cerrar').last);
      await settle(tester);
      // La barra lateral se desplaza: al tocar "Personas" (ahora más abajo, por
      // el botón de Sincronización) quedó corrida y las tarjetas están debajo
      // de la barra superior. Hay que volver a mostrarla.
      final deudas = find.bySemanticsLabel(RegExp(r'^Deudas: '));
      await tester.ensureVisible(deudas);
      await settle(tester);
      await tester.tap(deudas);
      await settle(tester);
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);
      await tapText(tester, 'Lucía me debe');
      expect(inDetail(find.text('Persona')), findsNothing, reason: 'el detalle ya no nombra a nadie');
    });

    testWidgets('celular: desde Ajustes; la deuda de la borrada queda "Sin persona" en Dinero', (tester) async {
      final h = withLucia();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await phoneTab(tester, 'Ajustes');
      await tapText(tester, 'Personas');
      await crud(tester, h);

      await tester.tap(find.byTooltip('Volver').last);
      await settle(tester);
      await phoneTab(tester, 'Dinero');
      expect(find.bySemanticsLabel('Sin persona, 1'), findsOneWidget);
      expect(find.text('Lucía me debe'), findsOneWidget);
    });
  });
}
