import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/ui/desktop/desktop_home.dart';
import 'package:remi/ui/desktop/desktop_list_panel.dart';
import 'package:remi/ui/desktop/desktop_tone.dart';
import 'package:remi/ui/desktop/desktop_top_bar.dart';
import 'package:remi/ui/editor/reminder_editor.dart';
import 'package:remi/ui/mobile/mobile_home.dart';
import 'package:remi/ui/widgets/reminder_detail.dart';

import 'ui_test_helpers.dart';

/// En Windows, Linux y macOS siempre se ve la pantalla de PC, aunque la ventana
/// sea angosta.
final windows = TargetPlatformVariant.only(TargetPlatform.windows);

Finder get _quickField => find.descendant(of: find.byType(QuickAddField), matching: find.byType(TextField));

String _editorTitle(WidgetTester tester) =>
    tester.widget<TextField>(find.widgetWithText(TextField, 'Título')).controller!.text;

/// Las pestañas del celular no aparecen.
void _expectNoPhoneTabs() {
  expect(find.byType(MobileHome), findsNothing);
  expect(find.byType(DesktopHome), findsOneWidget);
  expect(find.text('Calendario'), findsNothing);
  expect(find.text('Ajustes'), findsNothing);
}

void main() {
  testWidgets('Windows 1400: tres paneles y sin pestañas del celular', (tester) async {
    await pumpRemi(tester, size: const Size(1400, 900), onLock: () {});
    _expectNoPhoneTabs();
    // El detalle está fijo a la derecha, sin botón para cerrarlo.
    expect(find.text('Me pagó'), findsOneWidget);
    expect(find.byTooltip('Cerrar detalle'), findsNothing);
    expect(find.byTooltip('Menú'), findsNothing);
    // El grano del plan va encima de todo, sin recibir toques.
    expect(find.byType(GrainOverlay), findsOneWidget);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows 1400: Enter en el campo de la barra abre el editor con ese título', (tester) async {
    await pumpRemi(tester, size: const Size(1400, 900));
    await tester.enterText(_quickField, '  Comprar pan  ');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.byType(ReminderEditor), findsOneWidget);
    expect(_editorTitle(tester), 'Comprar pan');
    // El campo de la barra queda vacío para el siguiente.
    expect(tester.widget<TextField>(_quickField).controller!.text, isEmpty);
  }, variant: windows);

  testWidgets('Windows 1400: la tecla Enter de la barra, con el campo vacío, abre el editor vacío', (tester) async {
    await pumpRemi(tester, size: const Size(1400, 900));
    await tester.tap(find.bySemanticsLabel('Crear con este título'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderEditor), findsOneWidget);
    expect(_editorTitle(tester), isEmpty);
  }, variant: windows);

  testWidgets('Windows 800: dos paneles; el detalle se abre y se cierra con la X y con Esc', (tester) async {
    await pumpRemi(tester, size: const Size(800, 600));
    _expectNoPhoneTabs();
    expect(find.text('Me pagó'), findsNothing);

    await tester.tap(find.text('Carla te debe'));
    await tester.pumpAndSettle();
    expect(find.text('Me pagó'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar detalle'));
    await tester.pumpAndSettle();
    expect(find.text('Me pagó'), findsNothing);

    await tester.tap(find.text('Carla te debe'));
    await tester.pumpAndSettle();
    expect(find.text('Me pagó'), findsOneWidget);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.text('Me pagó'), findsNothing);

    // Tocar fuera del panel (la lista oscurecida) también lo cierra.
    await tester.tap(find.text('Carla te debe'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(60, 300));
    await tester.pumpAndSettle();
    expect(find.text('Me pagó'), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows 800: el campo de la barra abre el editor con el título', (tester) async {
    await pumpRemi(tester, size: const Size(800, 600));
    await tester.enterText(_quickField, 'Pagar el agua');
    await tester.tap(find.bySemanticsLabel('Crear con este título'));
    await tester.pumpAndSettle();
    expect(find.byType(ReminderEditor), findsOneWidget);
    expect(_editorTitle(tester), 'Pagar el agua');
  }, variant: windows);

  testWidgets('Windows 600: una columna; el menú abre la barra lateral y el detalle ocupa todo', (tester) async {
    await pumpRemi(tester, size: const Size(600, 800), onLock: () {});
    _expectNoPhoneTabs();
    expect(find.text('Mis listas'), findsNothing);

    await tester.tap(find.byTooltip('Menú'));
    await tester.pumpAndSettle();
    expect(find.text('Mis listas'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel(RegExp(r'^Pagos: ')));
    await tester.pumpAndSettle();
    expect(find.text('Mis listas'), findsNothing); // el menú se cerró
    expect(find.text('facturas y suscripciones'), findsOneWidget);

    await tapVisible(tester, find.text('Alquiler'));
    expect(find.byTooltip('Cerrar detalle'), findsOneWidget);
    // El detalle ocupa todo el ancho de la ventana.
    expect(tester.getSize(find.byType(ReminderDetailView)).width, 600);
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await tester.pumpAndSettle();
    expect(find.byType(ReminderDetailView), findsNothing);
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows 412: aun en una ventana muy angosta no aparecen las pestañas', (tester) async {
    await pumpRemi(tester, size: const Size(412, 800));
    _expectNoPhoneTabs();
    expect(tester.takeException(), isNull);
  }, variant: windows);

  test('La escala de la PC es continua según la ventana', () {
    expect(desktopScale(const Size(1280, 720)), 1);
    expect(desktopScale(const Size(1366, 768)), 1);
    expect(desktopScale(const Size(1536, 864)), 1);
    expect(desktopScale(const Size(1920, 1000)), closeTo(1.25, 1e-9));
    expect(desktopScale(const Size(1920, 1080)), closeTo(1.25, 1e-9));
    expect(desktopScale(const Size(1728, 1000)), closeTo(1.125, 1e-9));
    expect(desktopScale(const Size(2560, 1440)), 1.35);
    expect(desktopScale(const Size(3440, 1440)), 1.35);
    // Una ventana ancha pero baja no se agranda (no se desborda).
    expect(desktopScale(const Size(1920, 700)), 1);
  });

  /// Rectángulo en pantalla (ya con la escala) del texto de la fila de Carla.
  Future<Rect> carlaRow(WidgetTester tester, Size size) async {
    await pumpRemi(tester, size: size);
    // La fila va antes que el detalle, que repite el título.
    return tester.getRect(find.text('Carla te debe').first);
  }

  testWidgets('Windows: a 1920 la letra de las filas es 25 % más grande que a 1366', (tester) async {
    final small = await carlaRow(tester, const Size(1366, 768));
    final big = await carlaRow(tester, const Size(1920, 1000));
    expect(big.height / small.height, closeTo(1.25, 0.01));
    expect(big.width / small.width, closeTo(1.25, 0.01));
    expect(tester.takeException(), isNull);
  }, variant: windows);

  testWidgets('Windows 1920: la lista empieza junto a la separación, sin hueco a la izquierda', (tester) async {
    await pumpRemi(tester, size: const Size(1920, 1000));
    final panel = tester.getRect(find.byType(DesktopListPanel));
    final check = tester.getRect(find.bySemanticsLabel('Marcar como hecho: Carla te debe').first);
    // Relleno de la maqueta (20) más el de la fila, por 1,25: unos 35 px.
    expect(check.left - panel.left, lessThan(50));
    // El título de la vista también arranca ahí.
    expect(tester.getRect(find.text('Hoy').last).left - panel.left, lessThan(80));
  }, variant: windows);
}
