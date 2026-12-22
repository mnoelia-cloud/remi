// Fase 4, de punta a punta con RemiApp: anotar por frase (celular y PC),
// sugerencias, racha, revisión del domingo, botón (+) del widget e interruptor.
@Timeout(Duration(minutes: 3))
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/streak.dart' show kSettingStreak;
import 'package:remi/domain/suggestions.dart' show kSettingDismissedSuggestions;
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_service.dart' show NotificationService;
import 'package:remi/notify/weekly_review.dart' show isReviewId;
import 'package:remi/notify/widget_port.dart' show kWidgetNewUri;
import 'package:remi/security/platform.dart';
import 'package:remi/ui/review/review_screen.dart';
import 'package:remi/ui/widgets/quick_add_field.dart';

import 'flow_harness.dart';

Future<void> quickAdd(WidgetTester tester, String phrase) async {
  final input = find.descendant(of: find.byType(QuickAddField), matching: find.byType(TextField));
  await tester.enterText(input, phrase);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await settle(tester);
}

String fieldText(WidgetTester tester, String label) =>
    tester.widget<TextField>(field(label)).controller!.text;

bool chipSelected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label)).selected;

Finder get quickDialog => find.widgetWithText(AlertDialog, 'Anotar');

/// El día de hoy (máximo 28) de hace [back] meses.
DateTime monthsAgo(int back) {
  final t = today();
  return DateTime(t.year, t.month - back, t.day > 28 ? 28 : t.day);
}

List<Reminder> gym() => [
      item('gym-1', 'Gimnasio', due: monthsAgo(2), allDay: true, status: ReminderStatus.hecho),
      item('gym-2', 'Gimnasio', due: monthsAgo(1), allDay: true, status: ReminderStatus.hecho),
      item('gym-3', 'Gimnasio', due: monthsAgo(0), allDay: true),
    ];

const monthlyText = '«Gimnasio» se repitió tres meses seguidos. ¿Hacerlo mensual?';

void main() {
  setUpAll(initTimeZones);

  group('anotar por frase', () {
    testWidgets('celular: deuda con una persona nueva, se revisa y se crea la persona', (tester) async {
      final h = Harness();
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      await quickAdd(tester, 'Tomás me debe 5000 mañana');
      expect(find.text('† | Nuevo recordatorio'), findsOneWidget);
      expect(chipSelected(tester, 'Me deben'), isTrue);
      expect(fieldText(tester, 'Título'), 'Tomás te debe');
      expect(fieldText(tester, 'Monto'), '5000');
      expect(await h.vault.all(), isEmpty, reason: 'la frase nunca guarda sola');

      await tapFinder(tester, find.widgetWithText(ActionChip, 'Crear «Tomás»'));
      expect(fieldText(tester, 'Nombre'), 'Tomás');
      await tapFinder(tester, inAlert(find.text('Guardar')));
      final person = (await h.vault.people()).single;
      expect(person.name, 'Tomás');

      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      final r = (await h.vault.all()).single;
      expect(r.type, ReminderType.meDeben);
      expect(r.amountCents, 500000);
      expect(r.currency, 'ARS');
      expect(r.personId, person.id);
      expect(r.due, day(1));
      expect(r.listName, 'Dinero');
      expect(h.scheduledFor(r.id), isNotEmpty, reason: 'los avisos quedan programados');
    });

    testWidgets('PC: factura y deuda en dólares con persona conocida; cerrar sin guardar no crea nada',
        (tester) async {
      final h = Harness(people: [person('marta', 'Marta')]);
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);

      await quickAdd(tester, 'luz 4000 el 19');
      expect(find.byType(Dialog), findsOneWidget);
      expect(chipSelected(tester, 'Factura'), isTrue);
      expect(fieldText(tester, 'Título'), 'Luz');
      expect(fieldText(tester, 'Monto'), '4000');
      await tapFinder(tester, find.byTooltip('Cerrar sin guardar'));
      expect(await h.vault.all(), isEmpty);

      await quickAdd(tester, 'le debo 300 dólares a Marta mañana a las 18');
      expect(chipSelected(tester, 'Debo'), isTrue);
      expect(find.widgetWithText(ActionChip, 'Crear «Marta»'), findsNothing);
      expect(chipSelected(tester, 'Marta'), isTrue);
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      final r = (await h.vault.all()).single;
      expect((r.type, r.amountCents, r.currency, r.personId), (ReminderType.debo, 30000, 'USD', 'marta'));
      expect(r.due, day(1, 18));
      expect(r.allDay, isFalse);
      expect(await h.vault.people(), hasLength(1), reason: 'no duplica la persona');
    });
  });

  group('sugerencias', () {
    testWidgets('"Hacerlo mensual" cambia el pendiente y Deshacer lo deja como estaba', (tester) async {
      final h = Harness(initial: gym());
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      expect(find.text(monthlyText), findsOneWidget);
      await tapFinder(tester, find.text('Hacerlo mensual'));
      expect((await h.vault.read('gym-3'))!.repeat.freq, RepeatFreq.mensual);
      expect(find.text(monthlyText), findsNothing);
      await waitSnack(tester);
      await tester.tap(find.text('Deshacer'));
      await settle(tester);
      expect((await h.vault.read('gym-3'))!.repeat, RepeatRule.none);
      expect(find.text(monthlyText), findsOneWidget);
      expect(await h.vault.all(), hasLength(3), reason: 'no se crea nada de más');
    });

    testWidgets('"No, gracias" no vuelve: ni tras bloquear ni al reabrir', (tester) async {
      final h = Harness(initial: gym());
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);

      expect(find.text(monthlyText), findsOneWidget);
      await tapFinder(tester, find.text('No, gracias'));
      expect(find.text(monthlyText), findsNothing);
      final saved = await h.vault.store.readSetting(kSettingDismissedSuggestions);
      expect(saved, isNotNull);
      expect(saved, isNot(contains('Gimnasio')), reason: 'la clave no guarda el título');

      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(find.text(monthlyText), findsNothing);
      await closeApp(tester);
      h.security = h.newSecurity();
      await pumpApp(tester, h);
      await unlockWithPin(tester);
      expect(find.text(monthlyText), findsNothing);
      expect((await h.vault.read('gym-3'))!.repeat, RepeatRule.none);
    });

    testWidgets('vencido viejo: ofrece ver o posponer (nunca borrar); descartado no vuelve', (tester) async {
      final h = Harness(initial: [
        item('agua', 'Factura del agua', due: day(-20), type: ReminderType.factura, allDay: true, amountCents: 250000),
        item('nuevo', 'Factura del gas', due: day(-3), type: ReminderType.factura, allDay: true, amountCents: 100000),
      ]);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      const text = r'«Factura del agua» ($ 2.500) está vencido hace 20 días.';
      expect(find.text(text), findsOneWidget);
      expect(find.textContaining('«Factura del gas»'), findsNothing, reason: '3 días no es viejo');
      expect(find.widgetWithText(OutlinedButton, 'Ver'), findsOneWidget);
      expect(find.widgetWithText(OutlinedButton, 'Posponer'), findsOneWidget);
      expect(find.textContaining('Borrar'), findsNothing);

      await tapFinder(tester, find.widgetWithText(OutlinedButton, 'Ver'));
      expect(inDetail(find.text('Factura del agua')), findsWidgets);
      await tapFinder(tester, find.byTooltip('Volver'));

      await tapFinder(tester, find.text('No, gracias'));
      expect(find.text(text), findsNothing);
      await tester.ensureVisible(find.byTooltip('Bloquear Remi').first);
      await settle(tester);
      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(find.text(text), findsNothing);
      expect((await h.vault.read('agua'))!.isActive, isTrue);
      expect((await h.vault.read('agua'))!.due, day(-20));
    });
  });

  testWidgets('racha: crece con los días, se corta con un vencido, conserva la mejor y vuelve a empezar',
      (tester) async {
    var now = day(0, 10);
    final h = Harness(initial: [item('t', 'Regar las plantas', due: day(6), allDay: true)]);
    await pumpApp(tester, h, appClock: () => now);
    await firstRunThroughUi(tester);
    expect(find.text('Racha: 1 día sin nada vencido'), findsOneWidget);

    await lockWithButton(tester);
    now = day(4, 10);
    await unlockWithPin(tester);
    expect(find.text('Racha: 5 días sin nada vencido'), findsOneWidget);
    expect(await h.vault.store.readSetting(kSettingStreak), endsWith('|5'));

    await lockWithButton(tester);
    now = day(8, 10);
    await unlockWithPin(tester);
    expect(find.text('Sin racha: hay algo vencido · mejor: 5'), findsOneWidget);

    await tapCheckButton(tester, 'Regar las plantas');
    expect(find.text('Racha: 1 día sin nada vencido · mejor: 5'), findsOneWidget);
  });

  group('revisión y widget', () {
    Harness android({bool review = false, FakeWidgetPort? widget}) => Harness(
          platform: SecurityPlatform.android,
          weeklyReview: review,
          widgetPort: widget,
          initial: [item('v', 'Pagar el cable', due: day(-1), allDay: true)],
        );

    const revision = ParsedResponse(ResponseKind.revision);

    testWidgets('tocar el aviso del domingo abre la Revisión', (tester) async {
      final h = android(review: true);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      h.notifyPlatform.tap(revision);
      await settle(tester);
      expect(find.byType(ReviewScreen), findsOneWidget);
      expect(find.descendant(of: find.byType(ReviewScreen), matching: find.text('Pagar el cable')), findsOneWidget);
    });

    testWidgets('tocado dos veces con Remi bloqueado: se abre una sola vez al desbloquear', (tester) async {
      final h = android(review: true);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await lockWithButton(tester);

      h.notifyPlatform.tap(revision);
      h.notifyPlatform.tap(revision);
      await settle(tester);
      expect(find.byType(ReviewScreen), findsNothing, reason: 'bloqueado no muestra nada');
      expect(find.text('Pagar el cable'), findsNothing);

      await unlockWithPin(tester);
      expect(find.byType(ReviewScreen), findsOneWidget);
      await tapFinder(tester, find.byTooltip('Volver'));
      expect(find.byType(ReviewScreen), findsNothing, reason: 'una sola, no hay otra debajo');

      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(find.byType(ReviewScreen), findsNothing, reason: 'no se entrega de nuevo');
    });

    testWidgets('(+) del widget: desbloqueado abre "Anotar" y la frase llega al editor', (tester) async {
      final port = FakeWidgetPort();
      final h = android(widget: port);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);

      port.taps.add(Uri.parse('remi://widget/otra-cosa'));
      await settle(tester);
      expect(quickDialog, findsNothing, reason: 'solo vale la Uri del botón (+)');

      port.taps.add(Uri.parse(kWidgetNewUri));
      await settle(tester);
      expect(quickDialog, findsOneWidget);
      await tester.enterText(field('Escribe una frase'), 'comprar pan mañana');
      await tapFinder(tester, inAlert(find.text('Continuar')));
      expect(fieldText(tester, 'Título'), 'Comprar pan');
      await tapFinder(tester, find.widgetWithText(FilledButton, 'Guardar'));
      expect((await h.vault.all()).where((r) => r.title == 'Comprar pan'), hasLength(1));
    });

    testWidgets('(+) con Remi bloqueado: una sola vez tras desbloquear; bloquear cierra el cuadro', (tester) async {
      final port = FakeWidgetPort();
      final h = android(widget: port);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await lockWithButton(tester);

      port.taps.add(Uri.parse(kWidgetNewUri));
      port.taps.add(Uri.parse(kWidgetNewUri));
      await settle(tester);
      expect(quickDialog, findsNothing);
      await unlockWithPin(tester);
      expect(quickDialog, findsOneWidget);
      await tapFinder(tester, inAlert(find.text('Cancelar')));
      expect(quickDialog, findsNothing);

      await lockWithButton(tester);
      await unlockWithPin(tester);
      expect(quickDialog, findsNothing, reason: 'no se entrega de nuevo');
    });

    testWidgets('(+) que abre Remi desde cerrado: aparece tras el PIN', (tester) async {
      final port = FakeWidgetPort();
      final h = android(widget: port);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      await closeApp(tester);

      // Otra ejecución: el sistema abre Remi con la Uri del widget.
      final port2 = FakeWidgetPort()..launch = Uri.parse(kWidgetNewUri);
      final h2 = Harness(
        platform: SecurityPlatform.android,
        widgetPort: port2,
        vault: h.vault,
        secureStore: h.secureStore,
        backup: h.backup,
        notifyStore: h.notifyStore,
      );
      await pumpApp(tester, h2, size: phoneSize);
      expect(quickDialog, findsNothing);
      await unlockWithPin(tester);
      expect(quickDialog, findsOneWidget);
    });

    testWidgets('el widget recibe solo cantidades por día, sin títulos ni montos', (tester) async {
      final port = FakeWidgetPort();
      final h = Harness(platform: SecurityPlatform.android, widgetPort: port, initial: [
        item('a', 'Secreto de Zorzal', due: day(-1), type: ReminderType.debo, allDay: true, amountCents: 987600),
        item('b', 'Otra cosa privada', due: day(0, 23, 50)),
      ]);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      expect(port.published, isNotEmpty);
      final data = port.published.last;
      for (final secret in ['Zorzal', 'privada', '9876', '987600']) {
        expect(data, isNot(contains(secret)));
      }
      expect(data, matches(RegExp(r'^[\[\]{}":,\-0-9]+$')), reason: data);
      final t = today();
      final key = '${t.year}-${'${t.month}'.padLeft(2, '0')}-${'${t.day}'.padLeft(2, '0')}';
      expect(data, contains('"$key":[1,1]'), reason: data);
    });
  });

  group('interruptor "Revisión del domingo"', () {
    List<int> reviews(Harness h) => [for (final id in h.notifyPlatform.scheduled.keys) if (isReviewId(id)) id];
    final toggle = find.widgetWithText(SwitchListTile, 'Revisión del domingo');
    bool value(WidgetTester t) => t.widget<SwitchListTile>(toggle).value;

    testWidgets('celular (Ajustes): apagar cancela los domingos, se recuerda y encender los vuelve a programar',
        (tester) async {
      final h = Harness(platform: SecurityPlatform.android, weeklyReview: true);
      await pumpApp(tester, h, size: phoneSize);
      await firstRunThroughUi(tester);
      expect(reviews(h), isNotEmpty);

      await phoneTab(tester, 'Ajustes');
      expect(value(tester), isTrue);
      await tapFinder(tester, toggle);
      expect(value(tester), isFalse);
      expect(reviews(h), isEmpty);
      expect(await h.notifyStore.read(NotificationService.weeklyReviewKey), 'no');

      await lockFromSettings(tester);
      await unlockWithPin(tester);
      expect(reviews(h), isEmpty);
      await phoneTab(tester, 'Ajustes');
      expect(value(tester), isFalse);
      await tapFinder(tester, toggle);
      expect(reviews(h), isNotEmpty);
    });

    testWidgets('PC: desde "Revisión" en la barra lateral', (tester) async {
      final h = Harness(weeklyReview: true);
      await pumpApp(tester, h);
      await firstRunThroughUi(tester);
      await tapFinder(tester, find.bySemanticsLabel('Revisión'));
      expect(find.byType(ReviewScreen), findsOneWidget);
      await tapFinder(tester, toggle);
      expect(reviews(h), isEmpty);
    });
  });
}

/// Desde Ajustes del celular no está el candado de arriba: se usa
/// "Bloquear ahora".
Future<void> lockFromSettings(WidgetTester tester) async {
  await tapFinder(tester, find.text('Bloquear ahora'));
  expect(find.text('Remi está bloqueado'), findsOneWidget);
}
