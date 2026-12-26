import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/ui/mobile/mobile_home.dart';

import 'ui_test_helpers.dart';

void main() {
  testWidgets('Celular: pantalla Hoy con resumen, grupos y pestañas', (tester) async {
    await pumpRemi(tester, size: phoneSize, onLock: () {});
    expect(find.byType(MobileHome), findsOneWidget);
    expect(find.text('Sábado 12 de diciembre'), findsOneWidget);
    expect(find.text('3 para hoy · 2 vencidos'), findsOneWidget);
    expect(find.text('6 en los próximos 30 días'), findsOneWidget);
    expect(find.bySemanticsLabel('Vencidos, 2'), findsOneWidget);
    expect(find.text('Factura de teléfono'), findsOneWidget);
    expect(find.text(r'$ 25'), findsOneWidget);
    expect(find.text('08:00'), findsOneWidget);
    for (final tab in ['Hoy', 'Calendario', 'Dinero', 'Ajustes']) {
      expect(find.bySemanticsLabel(tab), findsWidgets, reason: tab);
    }
    expect(find.bySemanticsLabel('Nuevo recordatorio'), findsOneWidget);
    expect(find.byTooltip('Bloquear Remi'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Celular: Calendario muestra el mes; Dinero muestra totales; Ajustes bloquea', (tester) async {
    var locked = 0;
    await pumpRemi(tester, size: phoneSize, onLock: () => locked++);

    await tester.tap(find.text('Calendario'));
    await tester.pumpAndSettle();
    expect(find.text('Diciembre 2026'), findsOneWidget);
    expect(find.textContaining('fase 5'), findsNothing);

    await tester.tap(find.text('Dinero'));
    await tester.pumpAndSettle();
    expect(find.text('Te deben'), findsOneWidget);
    expect(find.textContaining('fase 2'), findsNothing);

    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    expect(find.text('Cifrada con AES-256'), findsOneWidget);
    await tester.tap(find.text('Bloquear ahora'));
    expect(locked, 1);

    await tester.tap(find.text('Hoy'));
    await tester.pumpAndSettle();
    expect(find.text('3 para hoy · 2 vencidos'), findsOneWidget);
  });

  testWidgets('Celular: marcar hecho desde la fila y deshacer', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await tapCheck(tester, 'Llamar al dentista');
    expect(repo.calls, contains('complete:dent'));
    expect(find.text('Marcado como hecho'), findsOneWidget);
    expect(find.text('Llamar al dentista'), findsNothing);
    expect(find.text('2 para hoy · 2 vencidos'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repo.calls.last, 'undoComplete:dent:-');
    expect(find.text('Llamar al dentista'), findsOneWidget);
  });

  testWidgets('Celular: algo que se repite crea el siguiente al marcarlo', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await tapCheck(tester, 'Alquiler');
    expect(find.text('Pagado. Ya creé la de enero'), findsOneWidget);
    expect(repo.item('alq-sig0')!.due, DateTime(2027, 1, 15));
  });

  testWidgets('Celular: el detalle se abre a pantalla completa y vuelve', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await tapVisible(tester, find.text('Cumpleaños de mamá'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderDetailPage), findsOneWidget);
    expect(find.text('El regalo ya está comprado.'), findsOneWidget);
    expect(find.text('Cada año'), findsOneWidget);
    expect(find.text('3 días antes a las 9:00 · el día a las 8:00'), findsOneWidget);

    await tester.tap(find.byTooltip('Volver'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderDetailPage), findsNothing);

    // "Hecho" desde el detalle cierra la página y avisa.
    await tapVisible(tester, find.text('Cumpleaños de mamá'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Hecho'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderDetailPage), findsNothing);
    expect(repo.calls, contains('complete:mama'));
    expect(find.textContaining('Hecho. El siguiente: dom 12 dic 2027'), findsOneWidget);
  });

  testWidgets('Celular: posponer desde el detalle con la hoja de opciones', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await tapVisible(tester, find.text('Llamar al dentista'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.text('Posponer'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tap(find.text('1 hora'));
    await tester.pumpAndSettle();
    expect(repo.item('dent')!.due, DateTime(2026, 12, 12, 9));
    expect(find.text('Pospuesto para hoy 09:00'), findsOneWidget);
  });
}
