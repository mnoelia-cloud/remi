// Posponer sin mover la serie (ancla del dominio) y bloquear con pantallas
// abiertas: RemiApp quita las rutas sin animación y desmonta RemiHome.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/editor/reminder_editor.dart';
import 'package:remi/ui/mobile/mobile_home.dart';
import 'package:remi/ui/remi_controller.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

const _daily = RepeatRule(freq: RepeatFreq.diaria);

/// Vitamina diaria de las 08:00 (hoy es sábado 12 a las 08:00).
Reminder _vitamina({DateTime? due, DateTime? anchor, RepeatRule repeat = _daily}) => Reminder(
  id: 'vit',
  type: ReminderType.medicina,
  title: 'Vitamina',
  due: due ?? DateTime(2026, 12, 12, 8),
  anchorDue: anchor,
  updatedAt: DateTime.utc(2026, 12, 1),
  listName: 'Salud',
  repeat: repeat,
);

/// Las rutas del Navigator principal, como las sigue RemiApp para el bloqueo.
class _Rutas extends NavigatorObserver {
  final List<Route<dynamic>> routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (i >= 0 && newRoute != null) routes[i] = newRoute;
  }
}

/// Hace lo mismo que RemiApp al bloquear: quita sin animación todo lo que está
/// encima de la raíz, quita los avisos y cambia RemiHome por la pantalla del PIN.
Future<void> _bloquear(WidgetTester tester, _Rutas rutas) async {
  final nav = rutas.navigator!;
  for (final route in rutas.routes.reversed.toList()) {
    if (!route.isFirst) nav.removeRoute(route);
  }
  tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger).first)
    ..clearSnackBars()
    ..removeCurrentSnackBar();
  await tester.pump();
  await tester.pumpWidget(testApp(const Text('Escribe tu PIN'), observers: [rutas]));
  await tester.pumpAndSettle();
  expect(find.byType(ReminderEditor), findsNothing);
  expect(find.text('Escribe tu PIN'), findsOneWidget);
}

void main() {
  group('Posponer una repetición no mueve la serie', () {
    testWidgets('Diaria de las 08:00 pospuesta 1 hora: "Tomada" deja la siguiente mañana a las 08:00', (tester) async {
      final repo = await pumpRemi(tester, repo: FakeReminderRepository([_vitamina()]));
      await tester.tap(find.text('Posponer'));
      await tester.pumpAndSettle();
      expect(find.byType(Dialog), findsOneWidget);
      await tester.tap(find.text('1 hora'));
      await tester.pumpAndSettle();

      final pospuesta = repo.item('vit')!;
      expect(pospuesta.due, DateTime(2026, 12, 12, 9));
      expect(pospuesta.anchorDue, DateTime(2026, 12, 12, 8));
      expect(pospuesta.repeat, _daily);
      expect(find.text('Pospuesto para hoy 09:00'), findsOneWidget);

      await tester.tap(find.text('Tomada'));
      await tester.pumpAndSettle();
      // Fase 5: la medicina no crea otra fila, avanza su toma.
      final siguiente = repo.items.single;
      expect(siguiente.due, DateTime(2026, 12, 13, 8));
      expect(siguiente.anchorDue, isNull);
      expect(siguiente.allDay, isFalse);
      expect(find.textContaining('Toma anotada. La próxima: dom 13 dic'), findsOneWidget);
    });

    testWidgets('"Deshacer" de posponer guarda el original tal cual', (tester) async {
      final original = _vitamina(due: DateTime(2026, 12, 12, 9), anchor: DateTime(2026, 12, 12, 8));
      final repo = await pumpRemi(tester, repo: FakeReminderRepository([original]));
      // Ya estaba pospuesta a las 09:00; se pospone otra vez, a las 20:00.
      await tester.tap(find.text('Posponer'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Esta noche'));
      await tester.pumpAndSettle();
      expect(repo.item('vit')!.due, DateTime(2026, 12, 12, 20));
      expect(repo.item('vit')!.anchorDue, DateTime(2026, 12, 12, 8)); // conserva la primera

      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      final vuelta = repo.item('vit')!;
      expect(vuelta.due, DateTime(2026, 12, 12, 9));
      expect(vuelta.anchorDue, DateTime(2026, 12, 12, 8));
    });

    testWidgets('Editar solo el título de una pospuesta conserva el ancla', (tester) async {
      final repo = await pumpRemi(
        tester,
        repo: FakeReminderRepository([_vitamina(due: DateTime(2026, 12, 12, 9), anchor: DateTime(2026, 12, 12, 8))]),
      );
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Vitamina D');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final r = repo.item('vit')!;
      expect(r.title, 'Vitamina D');
      expect(r.due, DateTime(2026, 12, 12, 9));
      expect(r.anchorDue, DateTime(2026, 12, 12, 8));
      expect(r.repeat, _daily);
    });

    testWidgets('Cambiar la fecha a mano de una pospuesta borra el ancla', (tester) async {
      final repo = await pumpRemi(
        tester,
        repo: FakeReminderRepository([_vitamina(due: DateTime(2026, 12, 12, 9), anchor: DateTime(2026, 12, 12, 8))]),
      );
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Fecha: ')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('15'));
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final r = repo.item('vit')!;
      expect(r.due, DateTime(2026, 12, 15, 9));
      expect(r.anchorDue, isNull);
    });

    testWidgets('Una mensual pospuesta sigue el día del ancla al editar el título', (tester) async {
      const mensual = RepeatRule(freq: RepeatFreq.mensual);
      final luz = Reminder(
        id: 'luz',
        type: ReminderType.factura,
        title: 'Luz',
        due: DateTime(2026, 12, 20),
        anchorDue: DateTime(2026, 12, 19),
        anchorAllDay: true,
        allDay: true,
        amountCents: 4000,
        listName: 'Casa',
        repeat: mensual,
        updatedAt: DateTime.utc(2026, 12, 1),
      );
      final repo = await pumpRemi(tester, repo: FakeReminderRepository([luz]));
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Luz del depto');
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();

      final r = repo.item('luz')!;
      expect(r.due, DateTime(2026, 12, 20));
      expect(r.anchorDue, DateTime(2026, 12, 19));
      expect(r.repeat.dayOfMonth, 19);
    });
  });

  group('Bloquear con pantallas abiertas', () {
    testWidgets('PC: editor nuevo con el selector de fecha abierto', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, observers: [rutas]);
      await tester.tap(find.byTooltip('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Algo a medias');
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Fecha: ')));
      await tester.pumpAndSettle();
      expect(find.text('Elige la fecha'), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('PC: editar uno existente', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, observers: [rutas]);
      await tester.tap(find.text('Editar'));
      await tester.pumpAndSettle();
      expect(find.byType(ReminderEditor), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('PC: el cuadro de "Posponer"', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, observers: [rutas]);
      await tester.tap(find.text('Posponer'));
      await tester.pumpAndSettle();
      expect(find.text('1 hora'), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('Celular: detalle con la hoja de "Posponer"', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, size: phoneSize, observers: [rutas]);
      await tapVisible(tester, find.text('Llamar al dentista'));
      expect(find.byType(ReminderDetailPage), findsOneWidget);
      await tapVisible(tester, find.text('Posponer'));
      expect(find.byType(BottomSheet), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('Celular: editor a pantalla completa con el selector de hora', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, size: phoneSize, observers: [rutas]);
      await tester.tap(find.bySemanticsLabel('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel(RegExp(r'^Hora: ')));
      await tester.pumpAndSettle();
      expect(find.text('Elige la hora'), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('Celular: detalle y editor abiertos uno sobre otro', (tester) async {
      final rutas = _Rutas();
      final repo = await pumpRemi(tester, size: phoneSize, observers: [rutas]);
      await tapVisible(tester, find.text('Taladro prestado a Luis'));
      await tapVisible(tester, find.text('Editar'));
      expect(find.byType(ReminderEditor), findsOneWidget);

      await _bloquear(tester, rutas);
      expect(repo.calls, isEmpty);
    });

    testWidgets('Bloquear mientras se guarda no rompe nada', (tester) async {
      final rutas = _Rutas();
      final repo = FakeReminderRepository(sampleForTests())..holdSaves = Completer<void>();
      await pumpRemi(tester, repo: repo, observers: [rutas]);
      await tester.tap(find.byTooltip('Nuevo recordatorio'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Título'), 'Guardado al filo');
      await tester.tap(find.text('Guardar'));
      await tester.pump();

      await _bloquear(tester, rutas);
      repo.holdSaves!.complete();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      // Se tocó "Guardar" antes de bloquear: esa escritura sí ocurre, ninguna más.
      expect(repo.calls.length, 1);
      expect(repo.calls.single, startsWith('save:'));
      expect(find.textContaining('Guardado para'), findsNothing);
    });
  });

  test('Después de dispose, el controlador no escribe ni lanza errores', () async {
    final repo = FakeReminderRepository([_vitamina()]);
    final c = RemiController(repository: repo, clock: () => testNow)..start();
    await Future<void>.delayed(Duration.zero);
    c.dispose();
    expect(c.isDisposed, isTrue);

    final r = _vitamina();
    expect(await c.save(r), same(r));
    expect(await c.complete(r), isNull);
    await c.undoComplete(r.id);
    await c.delete(r);
    expect((await c.restore(r)).id, r.id);
    expect((await c.postpone(r, DateTime(2026, 12, 12, 9))).due, DateTime(2026, 12, 12, 9));
    c.tick();
    expect(repo.calls, isEmpty);
    expect(repo.item('vit')!.due, DateTime(2026, 12, 12, 8));
  });
}
