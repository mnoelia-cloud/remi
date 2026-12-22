// Fase 4: escritura rápida, sugerencias, racha, Revisión, pedidos del widget y
// del aviso, interruptor del domingo y pausa del bloqueo con los archivos.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/streak.dart';
import 'package:remi/domain/suggestions.dart';
import 'package:remi/ui/editor/reminder_editor.dart';
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/review/review_screen.dart';
import 'package:remi/ui/widgets/quick_add_field.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

Future<FakeReminderRepository> pumpHome(
  WidgetTester tester, {
  FakeReminderRepository? repo,
  Size size = phoneSize,
  double textScale = 1,
  Stream<HomeRequest>? requests,
  Future<bool> Function()? loadWeekly,
  Future<void> Function(bool)? setWeekly,
}) async {
  final repository = repo ?? sampleRepository();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      RemiHome(
        repository: repository,
        money: repository,
        settings: repository,
        clock: () => testNow,
        requests: requests,
        loadWeeklyReview: loadWeekly,
        setWeeklyReview: setWeekly,
      ),
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Reminder item(
  String id,
  String title,
  DateTime due, {
  ReminderType type = ReminderType.tarea,
  int? amount,
  ReminderStatus status = ReminderStatus.activo,
}) => Reminder(
  id: id,
  type: type,
  title: title,
  due: due,
  updatedAt: DateTime.utc(2026, 12, 1),
  allDay: true,
  amountCents: amount,
  status: status,
);

Future<void> submitQuick(WidgetTester tester, String text) async {
  final field = find.descendant(of: find.byType(QuickAddField), matching: find.byType(TextField));
  await tester.enterText(field, text);
  await tester.testTextInput.receiveAction(TextInputAction.done);
  await tester.pumpAndSettle();
}

String fieldText(WidgetTester tester, String label) =>
    tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!.text;

void main() {
  group('escritura rápida', () {
    testWidgets('la frase llena el editor y no guarda nada sola', (tester) async {
      final repo = await pumpHome(tester);
      await submitQuick(tester, 'luz 4000 el 19');
      expect(find.byType(ReminderEditor), findsOneWidget);
      expect(fieldText(tester, 'Título'), 'Luz');
      expect(fieldText(tester, 'Monto'), '4000');
      expect(find.text('Sábado 19 de diciembre'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('save:')), isEmpty);

      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      final saved = repo.items.singleWhere((r) => r.title == 'Luz' && !const ['luz'].contains(r.id));
      expect(saved.type, ReminderType.factura);
      expect(saved.amountCents, 400000);
      expect(saved.due, DateTime(2026, 12, 19));
    });

    testWidgets('sin título, el editor lo pide', (tester) async {
      final repo = await pumpHome(tester);
      await submitQuick(tester, 'mañana');
      expect(fieldText(tester, 'Título'), isEmpty);
      await tester.tap(find.text('Guardar'));
      await tester.pumpAndSettle();
      expect(find.text('Escribe un título'), findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('save:')), isEmpty);
    });

    testWidgets('persona nueva: se ofrece crearla con su nombre', (tester) async {
      final repo = await pumpHome(tester);
      await submitQuick(tester, 'Ramiro me debe 5000');
      final create = find.text('Crear «Ramiro»');
      expect(create, findsOneWidget);
      expect(repo.calls.where((c) => c.startsWith('savePerson')), isEmpty);
      await tapVisible(tester, create);
      expect(fieldText(tester, 'Nombre'), 'Ramiro');
      await tester.tap(find.text('Guardar').last);
      await tester.pumpAndSettle();
      expect(repo.people.map((p) => p.name), contains('Ramiro'));
      expect(create, findsNothing);
    });

    testWidgets('en la PC, el campo de arriba también interpreta la frase', (tester) async {
      await pumpHome(tester, size: desktopSize);
      await submitQuick(tester, 'alquiler 30000 el 15 cada mes');
      expect(find.byType(ReminderEditor), findsOneWidget);
      expect(fieldText(tester, 'Monto'), '30000');
      expect(find.text('Cada mes, el día 15'), findsOneWidget);
    });
  });

  group('racha', () {
    testWidgets('con algo vencido no hay racha y no se escribe una falsa', (tester) async {
      final repo = await pumpHome(tester);
      expect(find.text('Sin racha: hay algo vencido'), findsOneWidget);
      expect(repo.settings.containsKey(kSettingStreak), isFalse);
    });

    testWidgets('sin vencidos sigue la guardada y se actualiza', (tester) async {
      final repo = FakeReminderRepository([item('a', 'Algo', DateTime(2026, 12, 20))])
        ..settings[kSettingStreak] = '2026-12-08|3';
      await pumpHome(tester, repo: repo);
      expect(find.text('Racha: 5 días sin nada vencido'), findsOneWidget);
      expect(repo.settings[kSettingStreak], '2026-12-08|5');
    });

    testWidgets('mientras no se lee la guardada no se muestra ni se pisa', (tester) async {
      final repo = FakeReminderRepository()
        ..settings[kSettingStreak] = '2026-12-01|40'
        ..holdSettings = Completer<void>();
      await pumpHome(tester, repo: repo);
      expect(find.textContaining('Racha'), findsNothing);
      expect(repo.settings[kSettingStreak], '2026-12-01|40');
      repo.holdSettings!.complete();
      await tester.pumpAndSettle();
      expect(find.textContaining('12 días'), findsOneWidget);
      expect(repo.settings[kSettingStreak], '2026-12-01|40');
    });
  });

  group('sugerencias', () {
    FakeReminderRepository monthly() => FakeReminderRepository([
      item('m1', 'Cochera', DateTime(2026, 10, 10), status: ReminderStatus.hecho),
      item('m2', 'Cochera', DateTime(2026, 11, 10), status: ReminderStatus.hecho),
      item('m3', 'Cochera', DateTime(2026, 12, 12)),
    ]);

    testWidgets('hacerlo mensual, con Deshacer', (tester) async {
      final repo = await pumpHome(tester, repo: monthly());
      await tapVisible(tester, find.text('Hacerlo mensual'));
      expect(repo.item('m3')!.repeat.freq, RepeatFreq.mensual);
      expect(find.text('Hacerlo mensual'), findsNothing);
      await tester.tap(find.text('Deshacer'));
      await tester.pumpAndSettle();
      expect(repo.item('m3')!.repeat.repeats, isFalse);
    });

    testWidgets('"No, gracias" se guarda y no vuelve', (tester) async {
      final repo = await pumpHome(tester, repo: monthly());
      await tapVisible(tester, find.text('No, gracias'));
      expect(find.text('Hacerlo mensual'), findsNothing);
      expect(decodeDismissed(repo.settings[kSettingDismissedSuggestions]), hasLength(1));

      await tester.pumpWidget(const SizedBox());
      await pumpHome(tester, repo: repo);
      expect(find.text('Hacerlo mensual'), findsNothing);
    });

    testWidgets('vencido viejo: posponer o ver, nunca borrar, y respeta el ojito', (tester) async {
      final repo = FakeReminderRepository([
        item('v', 'Expensas', DateTime(2026, 11, 1), type: ReminderType.factura, amount: 123400),
      ])..settings[kSettingHideAmounts] = 'si';
      await pumpHome(tester, repo: repo);
      expect(find.textContaining('«Expensas» (••••) está vencido hace 41 días.'), findsOneWidget);
      expect(find.text('Posponer'), findsOneWidget);
      expect(find.text('Borrar'), findsNothing);
      await tapVisible(tester, find.text('Ver'));
      expect(find.byTooltip('Volver'), findsOneWidget);
    });
  });

  group('Revisión y pedidos', () {
    testWidgets('desde Ajustes: vencidos y próxima semana, con el interruptor', (tester) async {
      var on = true;
      await pumpHome(tester, loadWeekly: () async => on, setWeekly: (v) async => on = v);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Revisión'));
      expect(find.byType(ReviewScreen), findsOneWidget);
      expect(find.bySemanticsLabel('Vencidos, 2'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Revisión del domingo'), 200, scrollable: find.byType(Scrollable).last);
      await tester.pumpAndSettle();
      expect(find.text('Luz'), findsOneWidget); // +7 días
      expect(find.text('Pagarle a Marcos'), findsNothing); // +9 días
      await tester.tap(find.text('Revisión del domingo'));
      await tester.pumpAndSettle();
      expect(on, isFalse);
    });

    testWidgets('el interruptor vuelve atrás si no se puede guardar', (tester) async {
      await pumpHome(tester, loadWeekly: () async => true, setWeekly: (_) async => throw StateError('x'));
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      await tapVisible(tester, find.text('Revisión del domingo'));
      expect(find.text('No se pudo cambiar. Intenta de nuevo.'), findsOneWidget);
      expect(tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Revisión del domingo')).value, isTrue);
    });

    testWidgets('sin las funciones no hay interruptor', (tester) async {
      await pumpHome(tester);
      await tester.tap(find.text('Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('Revisión del domingo'), findsNothing);
    });

    for (final size in [phoneSize, desktopSize]) {
      testWidgets('el aviso abre la Revisión (${size.width.toInt()})', (tester) async {
        final requests = StreamController<HomeRequest>();
        addTearDown(requests.close);
        await pumpHome(tester, size: size, requests: requests.stream);
        requests.add(HomeRequest.revision);
        await tester.pumpAndSettle();
        expect(find.byType(ReviewScreen), findsOneWidget);
      });
    }

    testWidgets('el (+) del widget abre Anotar, y de ahí al editor', (tester) async {
      final requests = StreamController<HomeRequest>();
      addTearDown(requests.close);
      await pumpHome(tester, requests: requests.stream);
      requests.add(HomeRequest.nuevo);
      await tester.pumpAndSettle();
      expect(find.text('Anotar'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Escribe una frase'), 'llamar al dentista mañana');
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(fieldText(tester, 'Título'), 'Llamar al dentista');
    });

    testWidgets('PC: la Revisión está en la barra lateral', (tester) async {
      await pumpHome(tester, size: desktopSize);
      await tapVisible(tester, find.bySemanticsLabel('Revisión'));
      expect(find.byType(ReviewScreen), findsOneWidget);
    });
  });

  testWidgets('en la PC no aparece el plan de pagos', (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    try {
      await pumpHome(tester, size: desktopSize);
      await tester.tap(find.bySemanticsLabel(RegExp('^Deudas:')));
      await tester.pumpAndSettle();
      expect(find.text('Plan de pagos desde una foto'), findsNothing);
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });

  for (final size in [phoneSize, const Size(360, 700), desktopSize]) {
    testWidgets('Hoy a 1,3x con sugerencia y racha no se desborda (${size.width.toInt()})', (tester) async {
      final repo = FakeReminderRepository([
        item('v', 'Un título bastante largo para ver cómo se acomoda', DateTime(2026, 11, 1)),
      ]);
      await pumpHome(tester, repo: repo, size: size, textScale: 1.3);
      // En la PC el detalle también tiene "Posponer".
      expect(find.text('No, gracias'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }
}
