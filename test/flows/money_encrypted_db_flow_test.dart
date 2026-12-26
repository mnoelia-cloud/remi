// Fase 2 (Dinero) con RemiApp y la base cifrada REAL (SQLite3 Multiple
// Ciphers) en una carpeta temporal, abierta con `openDeviceRepository` (lo
// mismo que usa la app):
// - personas, pagos y el ojito sobreviven a bloquear, a cerrar Remi y a
//   volver a abrirlo, y nada de eso queda legible en el disco;
// - con el ojito cerrado no se ve ningún monto ni un cuadro al desbloquear;
// - una base del esquema 2 (la de la fase 1) se migra al abrirla y lo nuevo
//   (preferencias y "Me pagó" con Deshacer) funciona sobre ella.
// Tope por prueba: si algo se traba, falla en vez de colgar `flutter test`.
@Timeout(Duration(minutes: 3))
library;

import 'dart:io';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:remi/app/remi_app.dart';
import 'package:remi/data/data.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/repository.dart';
import 'package:remi/ui/editor/reminder_editor.dart' show ReminderEditor;

import 'flow_harness.dart';

void main() {
  late Directory dir;
  late String dbPath;

  setUpAll(() {
    initTimeZones();
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    WidgetController.hitTestWarningShouldBeFatal = true;
  });

  setUp(() {
    dir = Directory.systemTemp.createTempSync('remi_dinero_');
    dbPath = p.join(dir.path, 'remi.db');
  });

  tearDown(() async {
    // En Windows el isolate de drift puede tardar en soltar el archivo.
    for (var i = 0; i < 40; i++) {
      try {
        dir.deleteSync(recursive: true);
        return;
      } on FileSystemException {
        await Future<void>.delayed(const Duration(milliseconds: 50));
      }
    }
  });

  /// Todo lo que hay en la carpeta (base, diario, WAL…), como texto.
  String everythingOnDisk() {
    final b = StringBuffer();
    for (final f in dir.listSync(recursive: true).whereType<File>()) {
      b.write(String.fromCharCodes(f.readAsBytesSync()));
    }
    return b.toString();
  }

  testWidgets('personas, pagos y el ojito sobreviven a bloquear y a reabrir Remi; en disco no se leen',
      (tester) async {
    final keys = <List<int>>[];
    Future<ReminderRepository> open(List<int> key) {
      keys.add(List.of(key));
      return openDeviceRepository(key, path: dbPath);
    }

    final h = Harness();
    await pumpApp(tester, h, openRepository: open);
    await firstRunThroughUi(tester, real: true);
    await pumpUntilFound(tester, find.text('Nada por aquí. Todo al día.'));

    // Deuda en dólares con persona nueva, desde el editor.
    await tapFinder(tester, find.byTooltip('Nuevo recordatorio'));
    await tapFinder(tester, find.widgetWithText(ChoiceChip, 'Me deben'));
    await tester.enterText(field('Título'), 'Zorzal me debe');
    await tester.enterText(field('Monto'), '250');
    await tapFinder(tester, find.widgetWithText(ChoiceChip, r'Dólares (US$)'));
    await tapFinder(tester, find.widgetWithText(ActionChip, 'Nueva persona'));
    await tester.enterText(inAlert(field('Nombre')), 'Calandria Ibarra');
    await tester.enterText(inAlert(field('Teléfono (opcional)')), '11 4444-5555');
    await tester.enterText(inAlert(field('Notas (opcional)')), 'Vecina-Hornero');
    await tapFinder(tester, inAlert(find.text('Guardar')), real: true);
    await pumpUntilFound(tester, find.widgetWithText(ChoiceChip, 'Calandria Ibarra'));
    await tapFinder(tester, find.descendant(of: find.byType(ReminderEditor), matching: find.text('Guardar')), real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de US$ 250 · 0 % pagado')));
    expect(inDetail(find.text('Calandria Ibarra')), findsOneWidget);

    // Pago parcial.
    await tapFinder(tester, inDetail(find.text('Registrar pago')));
    await tester.enterText(inAlert(field('Monto del pago')), '100');
    await tester.enterText(inAlert(field('Nota (opcional)')), 'Transferencia-Benteveo');
    await tapFinder(tester, inAlert(find.text('Guardar')), real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de US$ 250 · 40 % pagado')));
    expect(inDetail(find.text('Transferencia-Benteveo')), findsOneWidget);

    // Ojito cerrado. (Antes se deja ir el aviso "Pago de US$ 100 registrado":
    // que siga a la vista tras cerrar el ojito se prueba aparte, en
    // hide_amounts_flow_test.dart.)
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    await settle(tester);
    expect(find.byType(SnackBar), findsNothing);
    await tapFinder(tester, find.byTooltip('Ocultar montos'), real: true);
    await pumpUntilFound(tester, inDetail(find.text('Te debe, de •••• · 40 % pagado')));
    expect(moneyOnScreen(tester), isEmpty);

    // Bloquear: la base se cierra y en disco no se lee nada de esto.
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    final disk = everythingOnDisk();
    expect(disk.startsWith('SQLite format 3'), isFalse);
    for (final secret in [
      'Calandria', 'Ibarra', '4444', 'Hornero', 'Zorzal', 'Benteveo', 'montos_ocultos', 'people', 'payments',
    ]) {
      expect(disk, isNot(contains(secret)), reason: '"$secret" no debe leerse en el disco');
    }

    // Entrar: sigue oculto desde el primer cuadro, con la persona y el pago.
    var seen = await unlockWatchingMoney(tester, inDetail(find.text('Zorzal me debe')), real: true);
    expect(seen, isEmpty, reason: 'montos a la vista al desbloquear: $seen');
    expect(find.byTooltip('Mostrar montos'), findsOneWidget);
    expect(inDetail(find.text('Te debe, de •••• · 40 % pagado')), findsOneWidget);
    expect(inDetail(find.text('Calandria Ibarra')), findsOneWidget);
    expect(inDetail(find.text('Transferencia-Benteveo')), findsOneWidget);

    // Cerrar Remi del todo y abrirlo otra vez (mismo almacenamiento seguro).
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    await closeApp(tester);
    final again = Harness(secureStore: h.secureStore, backup: h.backup, notifyStore: h.notifyStore);
    await pumpApp(tester, again, openRepository: open);
    seen = await unlockWatchingMoney(tester, inDetail(find.text('Zorzal me debe')), real: true);
    expect(seen, isEmpty, reason: 'montos a la vista al reabrir: $seen');
    expect(keys.map((k) => k.join(',')).toSet(), hasLength(1), reason: 'siempre la misma clave de la base');
    expect(keys, hasLength(3), reason: 'primera vez, desbloquear y reabrir');
    expect(inDetail(find.text('Te debe, de •••• · 40 % pagado')), findsOneWidget);

    // Mostrar: los montos de verdad, con el pago y la persona.
    await tapFinder(tester, find.byTooltip('Mostrar montos'), real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de US$ 250 · 40 % pagado')));
    expect(inDetail(find.text(r'US$ 150')), findsOneWidget);
    expect(inDetail(find.text(r'−US$ 100')), findsOneWidget);
    await tapText(tester, 'Personas');
    expect(find.text('Calandria Ibarra'), findsWidgets);
    expect(find.text('11 4444-5555 · 1 deuda activa'), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar').last);
    await settle(tester);

    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    await closeApp(tester);
    await pumpRealIo(tester, rounds: 6);
  });

  testWidgets('una base del esquema 2 se migra al abrir y lo nuevo funciona sobre ella', (tester) async {
    late List<int> dbKey;
    RemiStore? firstStore;
    Future<ReminderRepository> open(List<int> key) async {
      dbKey = List.of(key);
      final store = await openDeviceRepository(key, path: dbPath);
      firstStore ??= store;
      return store;
    }

    // Una base con datos de dinero, creada por Remi.
    final h = Harness();
    await pumpApp(tester, h, openRepository: open);
    await firstRunThroughUi(tester, real: true);
    final store = firstStore!;
    await pumpFuture(tester, store.savePerson(const Person(id: 'p-carla', name: 'Carla Gómez', phone: '11 2345 6789')),
        realIo: true);
    await pumpFuture(
      tester,
      store.save(item('d-carla', 'Carla me debe', due: day(-2), allDay: true, type: ReminderType.meDeben, amountCents: 30000, personId: 'p-carla', list: 'Dinero')),
      realIo: true,
    );
    await pumpFuture(tester, store.addPayment(payment('pg-1', 'd-carla', 10000, day(-5, 18))), realIo: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')));
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);

    // La base vuelve a ser del esquema 2: sin `payments.from_complete` ni `local_settings`.
    final old = await pumpFuture(tester, openRemiDatabase(key: dbKey, path: dbPath), realIo: true);
    await pumpFuture(tester, old.customStatement('DROP TABLE local_settings'), realIo: true);
    await pumpFuture(tester, old.customStatement('ALTER TABLE payments DROP COLUMN from_complete'), realIo: true);
    await pumpFuture(tester, old.customStatement('PRAGMA user_version = 2'), realIo: true);
    final v2 = await pumpFuture(tester, old.customSelect('PRAGMA user_version').getSingle(), realIo: true);
    expect(v2.data.values.single, 2);
    final tables = await pumpFuture(
      tester,
      old.customSelect("SELECT name FROM sqlite_master WHERE name = 'local_settings'").get(),
      realIo: true,
    );
    expect(tables, isEmpty);
    await pumpFuture(tester, old.close(), realIo: true);
    await pumpRealIo(tester, rounds: 6);

    // Entrar: se migra sola y se ven la persona, la deuda y el pago.
    await unlockWithPin(tester, real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')));
    expect(inDetail(find.text('Carla Gómez')), findsOneWidget);
    expect(inDetail(find.text(r'−$ 100')), findsOneWidget);
    expect(find.textContaining('No se pudo abrir'), findsNothing);

    // El ojito se guarda en la tabla nueva y se recuerda.
    await tapFinder(tester, find.byTooltip('Ocultar montos'), real: true);
    await pumpUntilFound(tester, inDetail(find.text('Te debe, de •••• · 33 % pagado')));
    await lockWithButton(tester, real: true);
    final seen = await unlockWatchingMoney(tester, inDetail(find.text('Carla me debe')), real: true);
    expect(seen, isEmpty, reason: 'montos a la vista al desbloquear: $seen');
    await tapFinder(tester, find.byTooltip('Mostrar montos'), real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')));

    // "Me pagó" registra el pago por el saldo (columna nueva) y "Deshacer" lo quita.
    // (Se elige la fila para que el detalle siga a la vista cuando sale de Hoy.)
    await tapText(tester, 'Carla me debe');
    await tapFinder(tester, inDetail(find.text('Me pagó')), real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de $ 300 · 100 % pagado')));
    expect(inDetail(find.text('Pagado')), findsOneWidget);
    await waitSnack(tester);
    await tapText(tester, 'Deshacer', real: true);
    await pumpUntilFound(tester, inDetail(find.text(r'Te debe, de $ 300 · 33 % pagado')));
    expect(inDetail(find.text('Pagado')), findsNothing);
    expect(inDetail(find.text('Me pagó')), findsOneWidget);

    // En el disco quedó en el esquema actual (5).
    await lockWithButton(tester, real: true);
    await pumpRealIo(tester, rounds: 10);
    final db = await pumpFuture(tester, openRemiDatabase(key: dbKey, path: dbPath), realIo: true);
    final v5 = await pumpFuture(tester, db.customSelect('PRAGMA user_version').getSingle(), realIo: true);
    expect(v5.data.values.single, 5);
    final repo = DriftReminderRepository(db, deviceId: 'prueba');
    expect(await pumpFuture(tester, repo.readSetting(kSettingHideAmounts), realIo: true), 'no');
    final pays = await pumpFuture(tester, repo.watchPayments(reminderId: 'd-carla').first, realIo: true);
    expect(pays.map((x) => x.id), ['pg-1']);
    await pumpFuture(tester, db.close(), realIo: true);
    await closeApp(tester);
    await pumpRealIo(tester, rounds: 6);
  });
}
