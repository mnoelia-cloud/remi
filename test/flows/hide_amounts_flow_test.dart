// Fase 2 (Dinero), de punta a punta con RemiApp: el ojito. Con los montos
// ocultos no se ve ninguno en ninguna pantalla (Hoy, Deudas, Pagos, las demás
// vistas y listas, el detalle, el historial, la pestaña Dinero, las tarjetas
// y las filas), ni siquiera un cuadro al desbloquear; la elección se guarda en
// la base y se recuerda al bloquear y desbloquear.
// (La base cifrada real, en money_encrypted_db_flow_test.dart.)
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/ui/editor/reminder_editor.dart' show ReminderEditor;
import 'package:remi/ui/mobile/mobile_home.dart' show ReminderDetailPage;

import 'flow_harness.dart';

/// Montos de todo tipo: deudas en pesos y dólares (con pagos), facturas
/// pendientes y pagadas, y una tarea sin monto.
Harness _moneyHarness() => Harness(
      people: [
        person('p-carla', 'Carla Gómez', phone: '11 2345 6789'),
        person('p-marcos', 'Marcos Díaz'),
      ],
      initial: [
        item('d-carla', 'Carla me debe', due: day(-2), allDay: true, type: ReminderType.meDeben, amountCents: 30000, personId: 'p-carla', list: 'Dinero'),
        item('d-ana', 'Ana me debe', due: day(0), allDay: true, type: ReminderType.meDeben, amountCents: 5000, currency: 'USD', list: 'Dinero'),
        item('d-marcos', 'Pagarle a Marcos', due: day(3), allDay: true, type: ReminderType.debo, amountCents: 12000, personId: 'p-marcos', list: 'Dinero'),
        item('luz', 'Luz', due: day(0), allDay: true, type: ReminderType.factura, amountCents: 4500000, list: 'Casa'),
        item('gas', 'Gas', due: day(0), allDay: true, type: ReminderType.factura, amountCents: 1800000, status: ReminderStatus.hecho, list: 'Casa'),
        item('banco', 'Llamar al banco', due: day(1, 10)),
      ],
      payments: [payment('pg-1', 'd-carla', 10000, day(-5, 18))],
    );

/// Con el ojito cerrado: ni un "$" en pantalla, y sí "••••".
void _expectHidden(WidgetTester tester, String where) {
  expect(moneyOnScreen(tester), isEmpty, reason: 'montos a la vista en $where');
  expect(find.textContaining(r'$'), findsNothing, reason: where);
  expect(find.textContaining('••••'), findsWidgets, reason: 'en $where se ve "••••"');
}

Future<String?> _savedChoice(Harness h) => h.vault.store.readSetting(kSettingHideAmounts);

void main() {
  setUpAll(() {
    initTimeZones();
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  testWidgets('PC: ningún monto en ninguna vista, lista, tarjeta, fila, detalle ni historial; se recuerda al bloquear',
      (tester) async {
    final h = _moneyHarness();
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    expect(moneyOnScreen(tester), isNotEmpty, reason: 'empieza a la vista');
    expect(await _savedChoice(h), isNull);

    await tapText(tester, 'Carla me debe');
    expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);

    // El ojito de la barra de arriba, junto al candado.
    await tester.tap(find.byTooltip('Ocultar montos'));
    await settle(tester);
    expect(await _savedChoice(h), 'si', reason: 'se guarda en la base del dispositivo');
    expect(find.byTooltip('Mostrar montos'), findsOneWidget);
    expect(find.bySemanticsLabel('Deudas: monto oculto'), findsOneWidget, reason: 'la tarjeta Deudas');
    expect(inDetail(find.text('Te debe, de •••• · 33 % pagado')), findsOneWidget);
    expect(inDetail(find.text('Historial')), findsOneWidget);
    _expectHidden(tester, 'Hoy');

    // Cada tarjeta y cada lista, con el detalle de Carla (y su historial) a la derecha.
    for (final tile in ['Programados', 'Deudas', 'Pagos', 'Urgentes', 'Hechos']) {
      await tester.tap(find.bySemanticsLabel(RegExp('^$tile: ')));
      await settle(tester);
      expect(find.text('† | $tile'), findsOneWidget);
      _expectHidden(tester, tile);
    }
    for (final list in ['Dinero', 'Casa', 'Personal']) {
      await tester.tap(find.bySemanticsLabel(RegExp('^Lista $list: ')));
      await settle(tester);
      expect(find.text('† | $list'), findsOneWidget);
      _expectHidden(tester, 'la lista $list');
    }
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Hoy: ')));
    await settle(tester);

    // Registrar un pago: el saldo no viene escrito, y el aviso tampoco dice el monto.
    await tapFinder(tester, inDetail(find.text('Registrar pago')));
    expect(inAlert(find.textContaining('saldo ••••')), findsOneWidget);
    expect(inAlert(find.text('200')), findsNothing, reason: 'sin el saldo como sugerencia');
    expect(amountsOnScreen(tester), isEmpty);
    await tester.enterText(inAlert(field('Monto del pago')), '50');
    await tapFinder(tester, inAlert(find.text('Guardar')));
    await waitSnack(tester);
    expect(find.text('Pago de •••• registrado'), findsOneWidget);
    _expectHidden(tester, 'el aviso del pago');
    await tapText(tester, 'Deshacer');
    expect(await h.vault.livePaymentsOf('d-carla'), hasLength(1));

    // En el editor, fuera del campo de monto, tampoco.
    await tapFinder(tester, inDetail(find.text('Editar')));
    expect(find.byType(ReminderEditor), findsOneWidget);
    expect(amountsOnScreen(tester), isEmpty, reason: 'el editor no muestra montos fuera del campo');
    await tester.tap(find.byTooltip('Cerrar sin guardar'));
    await settle(tester);

    // Bloquear y entrar: sigue oculto, sin un solo cuadro con montos.
    await lockWithButton(tester);
    final seen = await unlockWatchingMoney(tester, inDetail(find.text('Carla me debe')));
    expect(seen, isEmpty, reason: 'montos a la vista al desbloquear: $seen');
    expect(find.byTooltip('Mostrar montos'), findsOneWidget);
    _expectHidden(tester, 'Hoy, tras desbloquear');

    // Mostrar otra vez.
    await tester.tap(find.byTooltip('Mostrar montos'));
    await settle(tester);
    expect(await _savedChoice(h), 'no');
    expect(find.text(r'$ 200 + US$'), findsOneWidget, reason: 'la tarjeta Deudas otra vez con montos');
    expect(inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')), findsOneWidget);
    expect(find.textContaining('••••'), findsNothing);
  });

  testWidgets('cerrar el ojito justo después de registrar un pago no deja el monto en el aviso de abajo',
      (tester) async {
    final h = _moneyHarness();
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    await tapText(tester, 'Carla me debe');
    await tapFinder(tester, inDetail(find.text('Registrar pago')));
    await tester.enterText(inAlert(field('Monto del pago')), '50');
    await tapFinder(tester, inAlert(find.text('Guardar')));
    await waitSnack(tester);
    expect(find.text(r'Pago de $ 50 registrado'), findsOneWidget);

    // El aviso dura 5 segundos: se cierra el ojito mientras se ve.
    await tester.tap(find.byTooltip('Ocultar montos'));
    await settle(tester);
    expect(await _savedChoice(h), 'si');
    expect(moneyOnScreen(tester), isEmpty, reason: 'con el ojito cerrado, el aviso no debe seguir mostrando el monto');
  });

  testWidgets('celular: ojito en Dinero e interruptor en Ajustes; nada a la vista en ninguna pestaña', (tester) async {
    final h = _moneyHarness();
    await pumpApp(tester, h, size: phoneSize);
    await firstRunThroughUi(tester);
    expect(moneyOnScreen(tester), isNotEmpty, reason: 'Hoy empieza a la vista');

    await phoneTab(tester, 'Dinero');
    await tester.tap(find.byTooltip('Ocultar montos'));
    await settle(tester);
    expect(await _savedChoice(h), 'si');
    expect(find.text('Toca el ojo para ver los montos.'), findsOneWidget);
    _expectHidden(tester, 'Dinero (Me deben)');
    for (final section in ['Debo', 'Facturas del mes']) {
      await tapFinder(tester, find.widgetWithText(ChoiceChip, section));
      _expectHidden(tester, 'Dinero ($section)');
    }
    await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Me deben'));

    // Persona → su deuda → detalle con historial.
    await tapText(tester, 'Carla Gómez');
    expect(find.text('† | Carla Gómez'), findsOneWidget);
    _expectHidden(tester, 'la página de Carla');
    await tapText(tester, 'Carla me debe');
    expect(find.byType(ReminderDetailPage), findsOneWidget);
    expect(inDetail(find.text('Te debe, de •••• · 33 % pagado')), findsOneWidget);
    expect(inDetail(find.text('Historial')), findsOneWidget);
    _expectHidden(tester, 'el detalle de la deuda');
    await tester.tap(find.byTooltip('Volver').last);
    await settle(tester);
    await tester.tap(find.byTooltip('Volver').last);
    await settle(tester);

    await phoneTab(tester, 'Hoy');
    _expectHidden(tester, 'Hoy');

    // Ajustes: el interruptor equivalente.
    await phoneTab(tester, 'Ajustes');
    final toggle = find.widgetWithText(SwitchListTile, 'Ocultar montos');
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tapFinder(tester, toggle);
    expect(await _savedChoice(h), 'no');
    await phoneTab(tester, 'Hoy');
    expect(moneyOnScreen(tester), isNotEmpty);
    await phoneTab(tester, 'Ajustes');
    await tapFinder(tester, toggle);
    expect(await _savedChoice(h), 'si');

    // Bloquear y entrar: sigue oculto desde el primer cuadro.
    await phoneTab(tester, 'Hoy');
    await lockWithButton(tester);
    final seen = await unlockWatchingMoney(tester, find.text('Carla me debe'));
    expect(seen, isEmpty, reason: 'montos a la vista al desbloquear: $seen');
    _expectHidden(tester, 'Hoy, tras desbloquear');
    await phoneTab(tester, 'Dinero');
    expect(find.byTooltip('Mostrar montos'), findsOneWidget);
    _expectHidden(tester, 'Dinero, tras desbloquear');
  });
}
