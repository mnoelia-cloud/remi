// Fase 1, de punta a punta con RemiApp: crear, editar, posponer y borrar con
// "Deshacer"; "Hecho" en algo que se repite crea el siguiente; la pantalla Hoy
// agrupa vencidos, hoy y próximos. Cada cambio reprograma los avisos.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 2))
library;

import 'dart:ui' show SemanticsAction;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/data/data.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/recurrence.dart';
import 'package:remi/notify/notification_plan.dart' show Notice;
import 'package:remi/notify/notify.dart';
import 'package:remi/theme/remi_theme.dart';
import 'package:remi/ui/format.dart' show monthName;
import 'package:remi/ui/remi_home.dart';

import 'flow_harness.dart';

Finder _field(String label) => find.widgetWithText(TextField, label);

/// Ningún aviso dice títulos, personas ni montos.
void expectDiscreet(Iterable<Notice> notices, List<String> secrets) {
  for (final n in notices) {
    final text = '${n.title}\n${n.body}'.toLowerCase();
    for (final s in secrets) {
      expect(text, isNot(contains(s.toLowerCase())), reason: 'el aviso ${n.id} no debe decir "$s"');
    }
    expect(text, isNot(contains(r'$')), reason: 'sin montos');
    expect(n.payload, startsWith('remi:'));
    expect(n.sensitive, isFalse);
  }
}

DateTime wallOf(Notice n) => DateTime(n.at!.year, n.at!.month, n.at!.day, n.at!.hour, n.at!.minute);

void main() {
  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  testWidgets('crear, editar, posponer y borrar con "Deshacer"; cada cambio reprograma con texto discreto',
      (tester) async {
    final h = Harness();
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);

    // --- Crear (tarea, con la hora que propone el editor) ---
    await tester.tap(find.byTooltip('Nuevo recordatorio'));
    await settle(tester);
    expect(find.byType(Dialog), findsOneWidget);
    await tester.enterText(_field('Título'), 'Llamar a Juan Pérez');
    await tapText(tester, 'Guardar');
    await waitSnack(tester);
    expect(find.textContaining('Guardado para'), findsOneWidget);

    final created = (await h.vault.all()).single;
    expect(created.title, 'Llamar a Juan Pérez');
    expect(created.type, ReminderType.tarea);
    expect(created.isActive, isTrue);
    expect(created.originDevice, 'pc-prueba');
    final id = created.id;
    expect(find.text('Llamar a Juan Pérez'), findsWidgets);

    // Aviso programado a la hora, sin el título ni la persona.
    var notices = h.scheduledFor(id);
    expect(notices, hasLength(1));
    expect(wallOf(notices.single), created.due);
    expectDiscreet(notices, ['Juan', 'Pérez', 'Llamar']);
    expect(notices.single.title, 'Tienes un recordatorio');

    // --- Editar: título, tipo y monto ---
    await tapText(tester, 'Editar');
    expect(find.text('† | Editar'), findsOneWidget);
    await tester.enterText(_field('Título'), 'Devolverle el libro a Ana');
    await tester.tap(find.widgetWithText(ChoiceChip, 'Debo'));
    await settle(tester);
    await tester.enterText(_field('Monto'), '12.500');
    await tapText(tester, 'Guardar');
    await waitSnack(tester);
    expect(find.text('Cambios guardados'), findsOneWidget);
    var saved = (await h.vault.read(id))!;
    expect(saved.title, 'Devolverle el libro a Ana');
    expect(saved.type, ReminderType.debo);
    expect(saved.amountCents, 1250000);
    expect(saved.due, created.due, reason: 'editar el título no mueve la fecha');
    expect((await h.vault.all()).where((r) => !r.deleted), hasLength(1), reason: 'editar no duplica');
    notices = h.scheduledFor(id);
    expect(notices, isNotEmpty);
    expectDiscreet(notices, ['Ana', 'libro', 'Devolverle', '12.500', '12500', 'Debo']);

    // --- Posponer (mañana a las 9:00) y "Deshacer" ---
    // Después de las 22:00 el editor ya propone mañana a las 9:00: ahí se
    // pospone una hora para que la fecha cambie de verdad.
    final option = created.due == day(1, 9) ? '1 hora' : 'Mañana';
    await tapText(tester, 'Posponer');
    expect(find.text('Mañana'), findsOneWidget);
    await tapText(tester, option);
    await waitSnack(tester);
    expect(find.textContaining('Pospuesto para'), findsOneWidget);
    saved = (await h.vault.read(id))!;
    final postponed = saved.due;
    expect(postponed, isNot(created.due));
    if (option == 'Mañana') expect(postponed, day(1, 9));
    notices = h.scheduledFor(id);
    expect(notices.map(wallOf), contains(postponed));
    expect(notices.map(wallOf), isNot(contains(created.due)), reason: 'el aviso viejo se canceló');
    expect(h.notifyPlatform.duplicateSchedules, 0);

    await tester.tap(find.text('Deshacer'));
    await settle(tester);
    saved = (await h.vault.read(id))!;
    expect(saved.due, created.due, reason: '"Deshacer" vuelve a la fecha de antes');
    notices = h.scheduledFor(id);
    expect(notices.map(wallOf), contains(created.due));
    expect(notices.map(wallOf), isNot(contains(postponed)));

    // --- Borrar y "Deshacer" ---
    await waitSnack(tester);
    await tapText(tester, 'Borrar');
    await waitSnack(tester);
    expect(find.text('Borrado'), findsOneWidget);
    expect((await h.vault.read(id))!.deleted, isTrue, reason: 'borrado lógico');
    expect(find.text('Devolverle el libro a Ana'), findsNothing);
    expect(h.scheduledFor(id), isEmpty, reason: 'borrar cancela sus avisos');

    await tester.tap(find.text('Deshacer'));
    await settle(tester);
    expect((await h.vault.read(id))!.deleted, isFalse);
    expect(find.text('Devolverle el libro a Ana'), findsWidgets);
    expect(h.scheduledFor(id), isNotEmpty, reason: 'deshacer el borrado vuelve a programar');
    expect(h.notifyPlatform.duplicateSchedules, 0);
  });

  testWidgets('"Hecho" en una factura mensual crea la del mes siguiente y "Deshacer" la quita', (tester) async {
    final due = day(2);
    final h = Harness(initial: [
      item('inet', 'Internet del hogar',
          due: due,
          type: ReminderType.factura,
          allDay: true,
          amountCents: 899900,
          list: 'Casa',
          repeat: RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: due.day)),
    ]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    expect(h.scheduledFor('inet'), isNotEmpty);

    await tapCheckButton(tester, 'Internet del hogar');
    await waitSnack(tester);

    final expectedNext = nextOccurrence(RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: due.day), due)!;
    expect(find.text('Pagado. Ya creé la de ${monthName(expectedNext.month)}'), findsOneWidget);

    final all = await h.vault.all();
    final done = all.singleWhere((r) => r.id == 'inet');
    expect(done.status, ReminderStatus.hecho);
    final next = all.singleWhere((r) => r.id != 'inet');
    expect(next.isActive, isTrue);
    expect(next.title, 'Internet del hogar');
    expect(next.amountCents, 899900);
    expect(next.due, expectedNext);
    expect(next.repeat.freq, RepeatFreq.mensual);

    // Los avisos pasan al siguiente; el hecho ya no avisa.
    expect(h.scheduledFor('inet'), isEmpty);
    expect(h.scheduledFor(next.id), isNotEmpty);
    expectDiscreet(h.scheduledFor(next.id), ['Internet', 'hogar', '8.999', '8999']);

    await tester.tap(find.text('Deshacer'));
    await settle(tester);
    final after = await h.vault.all();
    expect(after.singleWhere((r) => r.id == 'inet').status, ReminderStatus.activo);
    expect(after.singleWhere((r) => r.id == next.id).deleted, isTrue, reason: '"Deshacer" quita el siguiente');
    expect(after.where((r) => r.isActive), hasLength(1));
    expect(h.scheduledFor(next.id), isEmpty);
    expect(h.scheduledFor('inet'), isNotEmpty);
    expect(find.text('Internet del hogar'), findsWidgets);
  });

  testWidgets('crear una factura que se repite cada mes desde el editor y marcarla hecha', (tester) async {
    final h = Harness();
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);

    await tester.tap(find.byTooltip('Nuevo recordatorio'));
    await settle(tester);
    await tester.tap(find.widgetWithText(ChoiceChip, 'Factura'));
    await settle(tester);
    await tester.enterText(_field('Título'), 'Agua corriente');
    await tester.enterText(_field('Monto'), '3.250,50');
    await tester.ensureVisible(find.widgetWithText(ChoiceChip, 'Cada mes'));
    await tester.tap(find.widgetWithText(ChoiceChip, 'Cada mes'));
    await settle(tester);
    await tapText(tester, 'Guardar');
    final f = (await h.vault.all()).single;
    expect(f.repeat.freq, RepeatFreq.mensual);
    expect(f.repeat.dayOfMonth, f.due.day);
    expect(f.amountCents, 325050);
    expect(f.allDay, isTrue);
    expect(f.listName, 'Casa');

    await waitSnack(tester);
    await tapCheckButton(tester, 'Agua corriente');
    final all = await h.vault.all();
    expect(all.where((r) => r.isActive), hasLength(1));
    final next = all.singleWhere((r) => r.isActive);
    expect(next.id, isNot(f.id));
    expect(next.due, nextOccurrence(f.repeat, f.due));
  });

  testWidgets('Hoy agrupa vencidos, hoy y próximos (hora real de la PC)', (tester) async {
    final h = Harness(initial: [
      item('gas', 'Gas natural', due: day(-3), type: ReminderType.factura, allDay: true, amountCents: 180000),
      item('ana', 'Cumpleaños de Ana', due: day(0), type: ReminderType.fecha, allDay: true),
      item('seg', 'Seguro del auto', due: day(5), type: ReminderType.documento, allDay: true),
      item('pas', 'Pasaporte', due: day(45), type: ReminderType.documento, allDay: true),
      item('ok', 'Algo ya hecho', due: day(0), status: ReminderStatus.hecho),
    ]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);

    expect(find.bySemanticsLabel('Vencidos, 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Hoy, 1'), findsOneWidget);
    expect(find.bySemanticsLabel('Próximos 30 días, 1'), findsOneWidget);
    expect(find.text('Gas natural'), findsWidgets);
    expect(find.text('Cumpleaños de Ana'), findsWidgets);
    expect(find.text('Seguro del auto'), findsWidgets);
    expect(find.text('Pasaporte'), findsNothing, reason: 'a más de 30 días no va en Hoy');
    expect(find.text('Algo ya hecho'), findsNothing, reason: 'lo hecho no va en Hoy');
    expect(find.bySemanticsLabel('Hoy: 1'), findsOneWidget, reason: 'tarjeta Hoy');
  });

  testWidgets('Hoy con un reloj fijo sobre la base drift coincide con el resumen discreto', (tester) async {
    // Sábado 12 de diciembre de 2026, 8:00.
    final now = DateTime(2026, 12, 12, 8);
    final db = RemiDatabase.inMemory();
    final repo = DriftReminderRepository(db, deviceId: 'pc', clock: () => now);
    // Base en memoria en este mismo isolate: todo en la zona de la prueba, con
    // cuadros falsos (sin runAsync, que puede trabarla).
    await pumpFuture(tester, () async {
      for (final r in [
        item('v1', 'Factura vieja', due: DateTime(2026, 12, 1), type: ReminderType.factura, allDay: true),
        item('v2', 'Carla te debe', due: DateTime(2026, 12, 11, 9), type: ReminderType.meDeben, amountCents: 2000000),
        item('h1', 'Cumpleaños de mamá', due: DateTime(2026, 12, 12), type: ReminderType.fecha, allDay: true),
        item('h2', 'Llamar al dentista', due: DateTime(2026, 12, 12, 7)),
        item('h3', 'Pastillas', due: DateTime(2026, 12, 12, 23, 59), type: ReminderType.medicina),
        item('p1', 'Alquiler', due: DateTime(2026, 12, 13), type: ReminderType.factura, allDay: true),
        item('p2', 'Seguro', due: DateTime(2027, 1, 11), type: ReminderType.documento, allDay: true),
        item('lejos', 'Pasaporte', due: DateTime(2027, 1, 12), type: ReminderType.documento, allDay: true),
        item('hecho', 'Gas', due: DateTime(2026, 12, 12), status: ReminderStatus.hecho),
      ]) {
        await repo.save(r);
      }
      await repo.save(item('borrado', 'Borrado', due: DateTime(2026, 12, 12)));
      await repo.delete('borrado');
    }());

    tester.view.physicalSize = pcSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      theme: remiTheme(),
      locale: remiLocale,
      supportedLocales: remiSupportedLocales,
      localizationsDelegates: remiLocalizationsDelegates,
      home: RemiHome(repository: repo, clock: () => now),
    ));
    for (var i = 0; i < 100 && find.bySemanticsLabel('Vencidos, 2').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.bySemanticsLabel('Vencidos, 2'), findsOneWidget);
    expect(find.bySemanticsLabel('Hoy, 3'), findsOneWidget);
    expect(find.bySemanticsLabel('Próximos 30 días, 2'), findsOneWidget, reason: 'el día +30 entra; el +31 no');
    expect(find.text('Pasaporte'), findsNothing);
    expect(find.text('Gas'), findsNothing);
    expect(find.text('Borrado'), findsNothing);

    // El resumen de las 00:00 cuenta lo mismo que la pantalla, sin títulos.
    final store = MemoryKeyValueStore();
    // Se lee de la base con consultas sueltas (un segundo `watch` en la zona
    // falsa no entrega su primer valor).
    final active = <Reminder>[
      for (final id in ['v1', 'v2', 'h1', 'h2', 'h3', 'p1', 'p2', 'lejos', 'hecho', 'borrado'])
        if (await pumpFuture(tester, repo.byId(id)) case final r? when r.isActive) r,
    ];
    expect(active, hasLength(8));
    final cache = SummaryCache(store);
    await pumpFuture(tester, cache.save(active));
    expect(await pumpFuture(tester, cache.lineAt(now)), '3 para hoy · 2 vencidos');
    final saved = store.values.values.join('\n');
    for (final t in ['Factura', 'Carla', 'mamá', 'dentista', 'Pastillas', 'Alquiler', '20000']) {
      expect(saved, isNot(contains(t)));
    }

    await tester.pumpWidget(const SizedBox());
    await pumpFuture(tester, repo.close());
  });

  testWidgets('PC: el círculo "Marcar como hecho" de la primera fila es un botón propio para el lector de pantalla',
      (tester) async {
    final h = Harness(initial: [
      item('inet', 'Internet del hogar', due: day(2), type: ReminderType.factura, allDay: true),
    ]);
    await pumpApp(tester, h);
    await firstRunThroughUi(tester);
    // Con Narrator o TalkBack, "Marcar como hecho" debe ser su propio botón…
    expect(find.bySemanticsLabel('Marcar como hecho: Internet del hogar'), findsOneWidget);
    // …y activar la cita de Séneca no debe marcar nada como hecho.
    final quote = find.bySemanticsLabel(RegExp('Séneca'));
    for (final e in quote.evaluate()) {
      final node = tester.getSemantics(find.byElementPredicate((x) => x == e));
      expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isFalse);
    }
  });
}
