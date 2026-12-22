import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/editor/reminder_editor.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

void main() {
  testWidgets('PC: tres paneles con tarjetas, listas, grupos y detalle', (tester) async {
    await pumpRemi(tester, onLock: () {});

    // Barra lateral.
    for (final label in ['Hoy', 'Programados', 'Deudas', 'Pagos', 'Urgentes', 'Hechos']) {
      expect(find.text(label), findsWidgets, reason: label);
    }
    expect(find.text('Mis listas'), findsOneWidget);
    // La barra lateral se desplaza: con la letra de prueba (más ancha) la última
    // lista puede quedar por debajo del borde.
    for (final l in ['Personal', 'Dinero', 'Casa', 'Salud', 'Documentos']) {
      expect(find.text(l, skipOffstage: false), findsWidgets, reason: l);
    }
    expect(find.textContaining('Cifrado AES-256'), findsOneWidget);
    expect(find.text(r'$ 350'), findsOneWidget); // tarjeta Deudas
    expect(find.byTooltip('Ocultar montos'), findsOneWidget); // ojito junto al candado

    // Lista agrupada con título, cita y grupos.
    // La fecha ya no va en la barra superior: queda junto al título de la lista.
    expect(find.text('sábado 12 de diciembre'), findsOneWidget);
    // Barra superior: campo de nuevo recordatorio y candado.
    expect(find.text('Escribe una frase, como "luz 4000 el 19", y pulsa Enter'), findsOneWidget);
    expect(find.byTooltip('Bloquear Remi'), findsOneWidget);
    expect(find.textContaining('Séneca'), findsOneWidget);
    expect(find.bySemanticsLabel('Vencidos, 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Hoy, 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Próximos 30 días, 6'), findsOneWidget);
    expect(find.text('hace 2 días'), findsOneWidget);
    expect(find.text('ayer'), findsOneWidget);
    expect(find.text('10:30'), findsOneWidget);

    // Detalle del primero (Carla, vencido).
    expect(find.text('Carla te debe'), findsNWidgets(2));
    expect(find.text('Venció'), findsOneWidget);
    expect(find.text('Me pagó'), findsOneWidget);
    expect(find.text('Posponer'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('PC: las tarjetas y las listas cambian la vista', (tester) async {
    await pumpRemi(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Pagos: ')));
    await tester.pumpAndSettle();
    expect(find.text('facturas de diciembre'), findsOneWidget);
    expect(find.bySemanticsLabel('Pagadas, 1'), findsOneWidget);
    expect(find.text('Gas'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Lista Salud')));
    await tester.pumpAndSettle();
    expect(find.text('Pastillas'), findsWidgets);
    // Está en la fila y, como es el primero de la lista, también en el detalle.
    expect(find.text('Llamar al dentista'), findsWidgets);
    expect(find.text('Alquiler'), findsNothing);

    await tester.tap(find.bySemanticsLabel(RegExp(r'^Hechos: ')));
    await tester.pumpAndSettle();
    expect(find.text('Comprar el regalo de mamá'), findsWidgets); // fila y detalle
  });

  testWidgets('PC: elegir una fila muestra su detalle', (tester) async {
    await pumpRemi(tester);
    await tester.tap(find.text('Llamar al dentista'));
    await tester.pumpAndSettle();
    expect(find.text('Llamar al dentista'), findsNWidgets(2));
    expect(find.text('Tarea'), findsOneWidget);
    expect(find.text('Hecho'), findsOneWidget);
    expect(find.text('Editar'), findsOneWidget);
    expect(find.text('Borrar'), findsOneWidget);
  });

  testWidgets('PC: marcar hecho una factura que se repite y deshacer', (tester) async {
    final repo = await pumpRemi(tester);
    await tapCheck(tester, 'Factura de teléfono');
    expect(repo.calls, contains('complete:tel'));
    expect(find.text('Pagado. Ya creé la de enero'), findsOneWidget);
    expect(repo.item('tel-sig0')!.due, DateTime(2027, 1, 11));

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('undoComplete:tel:tel-sig0'));
    expect(repo.item('tel')!.status, ReminderStatus.activo);
    expect(repo.item('tel-sig0'), isNull);
  });

  testWidgets('PC: borrar desde el detalle y deshacer', (tester) async {
    final repo = await pumpRemi(tester);
    await tapVisible(tester, find.text('Juan te debe'));
    await tester.tap(find.text('Borrar'));
    await tester.pumpAndSettle();
    expect(repo.calls, contains('delete:juan'));
    expect(find.text('Borrado'), findsOneWidget);
    expect(find.text('Juan te debe'), findsNothing);
    expect(find.text('Elige un recordatorio para ver su detalle.'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repo.item('juan')!.deleted, isFalse);
    expect(find.text('Juan te debe'), findsNWidgets(2));
  });

  testWidgets('PC: posponer para mañana a las 9:00 y deshacer', (tester) async {
    final repo = await pumpRemi(tester);
    await tester.tap(find.text('Posponer'));
    await tester.pumpAndSettle();
    expect(find.text('Esta noche'), findsOneWidget);
    expect(find.text('La próxima semana'), findsOneWidget);
    await tester.tap(find.text('Mañana'));
    await tester.pumpAndSettle();
    expect(repo.item('carla')!.due, DateTime(2026, 12, 13, 9));
    expect(repo.item('carla')!.allDay, isFalse);
    expect(find.text('Pospuesto para dom 13 dic · 09:00'), findsOneWidget);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repo.item('carla')!.due, DateTime(2026, 12, 10));
    expect(repo.item('carla')!.allDay, isTrue);
  });

  testWidgets('PC: el botón rojo abre el editor en un cuadro y guarda', (tester) async {
    final repo = await pumpRemi(tester);
    await tester.tap(find.byTooltip('Nuevo recordatorio'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(ReminderEditor), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Revisar el auto');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final created = repo.items.where((r) => r.title == 'Revisar el auto').single;
    expect(created.type, ReminderType.tarea);
    expect(created.due, DateTime(2026, 12, 12, 9));
    expect(find.byType(Dialog), findsNothing);
    expect(find.text('Guardado para hoy 09:00'), findsOneWidget);
    // Queda elegido en el detalle.
    expect(find.text('Revisar el auto'), findsNWidgets(2));
  });

  testWidgets('PC: el candado llama a onLock', (tester) async {
    var locked = 0;
    await pumpRemi(tester, onLock: () => locked++);
    await tester.tap(find.byTooltip('Bloquear Remi'));
    expect(locked, 1);
  });

  testWidgets('PC: sin datos muestra un mensaje tranquilo', (tester) async {
    await pumpRemi(tester, repo: FakeReminderRepository());
    expect(find.text('Nada por aquí. Todo al día.'), findsOneWidget);
    expect(find.text('Elige un recordatorio para ver su detalle.'), findsOneWidget);
  });
}
