import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/editor/reminder_editor.dart';

import 'ui_test_helpers.dart';

Finder _field(String label) => find.widgetWithText(TextField, label);

Future<void> _openNew(WidgetTester tester) async {
  await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
  await tester.pumpAndSettle();
  expect(find.byType(ReminderEditor), findsOneWidget);
}

Future<void> _tapVisible(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Crear una factura mensual con monto', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    expect(find.text('† | Nuevo recordatorio'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Factura'));
    await tester.pumpAndSettle();
    // Avisos por defecto del tipo.
    expect(find.text('3 días antes · el día'), findsOneWidget);

    await tester.enterText(_field('Título'), 'Gas');
    await tester.enterText(_field('Monto'), '1.234,50');
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Cada mes'));
    expect(find.text('Cada mes, el día 12'), findsOneWidget);

    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final r = repo.items.where((x) => x.title == 'Gas' && x.isActive).single;
    expect(r.type, ReminderType.factura);
    expect(r.amountCents, 123450);
    expect(r.allDay, isTrue); // las facturas son "todo el día" por defecto
    expect(r.due, DateTime(2026, 12, 12));
    expect(r.repeat, const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 12));
    expect(r.listName, 'Casa');
    expect(r.alertOffsetsMinutes, isNull);
    expect(r.id, isNotEmpty);
    expect(find.byType(ReminderEditor), findsNothing);
    expect(find.text('Guardado para sáb 12 dic'), findsOneWidget);
  });

  testWidgets('El editor avisa si falta el título o el monto no es válido', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Escribe un título'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Debo'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Título'), 'Pagarle a Sofía');
    await tester.enterText(_field('Monto'), 'mucho');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Escribe un monto válido'), findsOneWidget);
    expect(repo.calls.where((c) => c.startsWith('save:')), isEmpty);

    await tester.enterText(_field('Monto'), '80');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final r = repo.items.singleWhere((x) => x.title == 'Pagarle a Sofía');
    expect(r.amountCents, 8000);
    expect(r.listName, 'Dinero');
  });

  testWidgets('Editar uno existente conserva su id y su repetición', (tester) async {
    final repo = await pumpRemi(tester);
    await _tapVisible(tester, find.text('Luz'));
    await tester.tap(find.text('Editar'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('† | Editar'), findsOneWidget);
    expect(find.text('40'), findsOneWidget); // monto en el campo

    await tester.enterText(_field('Título'), 'Luz y gas');
    await tester.enterText(_field('Notas'), 'Pagar por la app del banco');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();

    final r = repo.item('luz')!;
    expect(r.title, 'Luz y gas');
    expect(r.notes, 'Pagar por la app del banco');
    expect(r.amountCents, 4000);
    expect(r.repeat, const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 19));
    expect(r.due, DateTime(2026, 12, 19));
    expect(find.text('Cambios guardados'), findsOneWidget);
    expect(find.text('Luz y gas'), findsNWidgets(2));
  });

  testWidgets('Quitar "todo el día" permite elegir la hora', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Fecha'));
    await tester.pumpAndSettle();
    expect(find.text('Hora'), findsNothing); // fecha: todo el día por defecto
    await _tapVisible(tester, find.text('Todo el día'));
    expect(find.text('Hora'), findsOneWidget);
    expect(find.text('09:00'), findsOneWidget);

    await tester.enterText(_field('Título'), 'Cumpleaños de Ana');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final r = repo.items.singleWhere((x) => x.title == 'Cumpleaños de Ana');
    expect(r.allDay, isFalse);
    expect(r.due, DateTime(2026, 12, 12, 9));
  });

  testWidgets('Un préstamo nuevo propone pedirlo de vuelta en 14 días', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Prestado'));
    // Hoy es sábado 12 de diciembre: la fecha propuesta es el 26.
    expect(find.text('Sábado 26 de diciembre'), findsOneWidget);
    expect(find.text('El día de pedirlo de vuelta · luego cada semana'), findsOneWidget);

    // Si vuelve a otro tipo sin haber tocado la fecha, vuelve la fecha de siempre.
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Tarea'));
    expect(find.text('Sábado 26 de diciembre'), findsNothing);
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Prestado'));

    await tester.enterText(_field('Título'), 'Libro prestado a Ana');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    final r = repo.items.singleWhere((x) => x.title == 'Libro prestado a Ana');
    expect(r.type, ReminderType.prestado);
    expect(r.allDay, isTrue);
    expect(r.due, DateTime(2026, 12, 26));
  });

  testWidgets('Una fecha elegida a mano no cambia al cambiar el tipo', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Fecha: ')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.widgetWithText(ChoiceChip, 'Prestado'));
    expect(find.text('Martes 15 de diciembre'), findsOneWidget);
    await tester.enterText(_field('Título'), 'Paraguas prestado');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.singleWhere((x) => x.title == 'Paraguas prestado').due, DateTime(2026, 12, 15));
  });

  testWidgets('El selector de fecha está en español y cambia el día', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _openNew(tester);
    await tester.enterText(_field('Título'), 'Ir al banco');
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Fecha: ')));
    await tester.pumpAndSettle();
    expect(find.text('Elige la fecha'), findsOneWidget);
    await tester.tap(find.text('15'));
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Martes 15 de diciembre'), findsOneWidget);
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(repo.items.singleWhere((x) => x.title == 'Ir al banco').due, DateTime(2026, 12, 15, 9));
  });

  testWidgets('Borrar desde el editor, con "Deshacer"', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    await _tapVisible(tester, find.text('Taladro prestado a Luis'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Editar'));
    await tester.pumpAndSettle();
    await _tapVisible(tester, find.text('Borrar recordatorio'));
    expect(repo.calls, contains('delete:talad'));
    expect(find.byType(ReminderEditor), findsNothing);
    expect(find.text('Borrado'), findsOneWidget);
    // La página del detalle se cierra sola porque ya no existe.
    expect(find.text('Taladro prestado a Luis'), findsNothing);

    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(repo.item('talad')!.deleted, isFalse);
    expect(find.text('Taladro prestado a Luis'), findsOneWidget);
  });

  testWidgets('Si guardar falla, el editor lo dice y no se cierra', (tester) async {
    final repo = await pumpRemi(tester, size: phoneSize);
    repo.failSaves = true;
    await _openNew(tester);
    await tester.enterText(_field('Título'), 'Algo');
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo guardar. Intenta de nuevo.'), findsOneWidget);
    expect(find.byType(ReminderEditor), findsOneWidget);
  });
}
