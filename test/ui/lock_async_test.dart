// Bloqueo en segundo plano: no se dibujan cuadros, la pantalla vieja sigue
// montada y los resultados llegan igual. Aquí se entregan sin ningún `pump` en
// medio: primero se bloquea (y lib/app quita las rutas) y enseguida se completa.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/payment_plan.dart';
import 'package:remi/domain/repository.dart';
import 'package:remi/ui/plan/plan_review_screen.dart';
import 'package:remi/ui/remi_controller.dart';
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/sync/pairing_dialog.dart';

import 'fake_repository.dart';
import 'payment_plan_ui_test.dart' show FakeReader, created, invented;
import 'sync_test.dart' show FakeBackup, FakeFiles, FakeSync;
import 'ui_test_helpers.dart';

class _Routes extends NavigatorObserver {
  final List<Route<dynamic>> routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);
}

class _App {
  final repo = sampleRepository();
  final routes = _Routes();
  bool locked = false;

  /// Lo de lib/app al bloquear, sin dibujar ningún cuadro.
  void lock() {
    locked = true;
    for (final route in routes.routes.reversed.toList()) {
      if (!route.isFirst) routes.navigator!.removeRoute(route);
    }
  }

  /// Nada quedó encima de la raíz ni se cerró la raíz.
  void expectOnlyRoot(WidgetTester tester) {
    expect(tester.takeException(), isNull);
    expect(routes.routes, hasLength(1));
    expect(routes.routes.single.isFirst, isTrue);
    expect(find.byType(SnackBar), findsNothing);
  }
}

class _Reader extends FakeReader {
  _Reader([super.plan]);

  Completer<void>? holdRead;

  @override
  Future<PaymentPlan> read(PickedPhoto photo, {required DateTime now}) async {
    calls.add('read');
    await holdRead?.future;
    return plan;
  }
}

class _Backup extends FakeBackup {
  Completer<void>? holdCreate;
  Completer<void>? holdRestore;

  @override
  Future<List<int>> create(String password) async {
    await holdCreate?.future;
    return super.create(password);
  }

  @override
  Future<RestoreSummary> restore(List<int> bytes, String password) async {
    await holdRestore?.future;
    return super.restore(bytes, password);
  }
}

class _Files extends FakeFiles {
  Completer<void>? holdSave;
  Completer<void>? holdPick;

  @override
  Future<bool> save(String fileName, List<int> bytes) async {
    final ok = await super.save(fileName, bytes);
    await holdSave?.future;
    return ok;
  }

  @override
  Future<PickedBackup?> pick() async {
    await holdPick?.future;
    return super.pick();
  }
}

Future<_App> _pump(
  WidgetTester tester, {
  PhotoReader? reader,
  BackupController? backup,
  BackupFiles? files,
  SyncController? sync,
  QrScanner? scanner,
  required String tab,
}) async {
  final app = _App();
  tester.view.physicalSize = phoneSize;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    testApp(
      RemiHome(
        repository: app.repo,
        money: app.repo,
        settings: app.repo,
        clock: () => testNow,
        isLocked: () => app.locked,
        photoReader: reader,
        backup: backup,
        backupFiles: files,
        sync: sync,
        qrScanner: scanner,
      ),
      observers: [app.routes],
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text(tab));
  await tester.pumpAndSettle();
  return app;
}

Future<void> _openPlan(WidgetTester tester) async {
  await tapVisible(tester, find.text('Plan de pagos desde una foto'));
  await tester.tap(find.text('Sacar una foto'));
  await tester.pumpAndSettle();
}

Future<void> _type(WidgetTester tester, String label, String text) async {
  final f = find.widgetWithText(TextField, label);
  await tester.ensureVisible(f);
  await tester.enterText(f, text);
  await tester.pump();
}

Future<void> _startBackup(WidgetTester tester) async {
  await tapVisible(tester, find.text('Crear respaldo'));
  await _type(tester, 'Contraseña del respaldo (mínimo $kMinBackupPassword caracteres)', 'clave-inventada');
  await _type(tester, 'Repite la contraseña', 'clave-inventada');
  await tester.tap(find.text('Crear y guardar'));
}

void main() {
  testWidgets('la foto llega con Remi bloqueado: no se abre la revisión y se borra', (tester) async {
    final reader = _Reader()..holdPick = Completer<void>();
    final app = await _pump(tester, reader: reader, tab: 'Dinero');
    await _openPlan(tester);
    app.lock();
    reader.holdPick!.complete();
    await tester.pumpAndSettle();
    expect(reader.calls.last, 'discard');
    expect(reader.calls, isNot(contains('read')));
    expect(find.byType(PlanReviewScreen), findsNothing);
    app.expectOnlyRoot(tester);
  });

  testWidgets('el permiso negado llega con Remi bloqueado: sin aviso', (tester) async {
    final reader = _Reader()
      ..holdPick = Completer<void>()
      ..pickError = const PhotoReadException('Sin permiso.');
    final app = await _pump(tester, reader: reader, tab: 'Dinero');
    await _openPlan(tester);
    app.lock();
    reader.holdPick!.complete();
    await tester.pumpAndSettle();
    app.expectOnlyRoot(tester);
  });

  testWidgets('la lectura termina con Remi bloqueado', (tester) async {
    final reader = _Reader()..holdRead = Completer<void>();
    final app = await _pump(tester, reader: reader, tab: 'Dinero');
    await tapVisible(tester, find.text('Plan de pagos desde una foto'));
    await tester.tap(find.text('Sacar una foto'));
    // La rueda de "Leyendo…" no deja asentar.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PlanReviewScreen), findsOneWidget);
    app.lock();
    reader.holdRead!.complete();
    await tester.pumpAndSettle();
    app.expectOnlyRoot(tester);
  });

  testWidgets('las cuotas se terminan de guardar con Remi bloqueado: sin pop ni aviso', (tester) async {
    final app = await _pump(tester, reader: _Reader(), tab: 'Dinero');
    await _openPlan(tester);
    app.repo.holdSaves = Completer<void>();
    await tester.tap(find.text('Crear 3 cuotas'));
    app.lock();
    app.repo.holdSaves!.complete();
    await tester.pumpAndSettle();
    expect(app.repo.calls.where((c) => c.startsWith('saveAll')), ['saveAll:3']);
    app.expectOnlyRoot(tester);
  });

  testWidgets('respaldo: preparado con Remi bloqueado, no se abre el selector', (tester) async {
    final backup = _Backup()..holdCreate = Completer<void>();
    final files = _Files();
    final app = await _pump(tester, backup: backup, files: files, tab: 'Ajustes');
    await _startBackup(tester);
    app.lock();
    backup.holdCreate!.complete();
    await tester.pumpAndSettle();
    expect(files.savedName, isNull);
    app.expectOnlyRoot(tester);
  });

  testWidgets('respaldo: el selector de guardar vuelve con Remi bloqueado, sin pop de la raíz', (tester) async {
    final files = _Files()..holdSave = Completer<void>();
    final app = await _pump(tester, backup: _Backup(), files: files, tab: 'Ajustes');
    await _startBackup(tester);
    await tester.pump();
    app.lock();
    files.holdSave!.complete();
    await tester.pumpAndSettle();
    app.expectOnlyRoot(tester);
  });

  testWidgets('restaurar: el archivo y la restauración llegan con Remi bloqueado', (tester) async {
    final backup = _Backup()..holdRestore = Completer<void>();
    final files = _Files()..toPick = const PickedBackup('copia.remibak', [1]);
    final app = await _pump(tester, backup: backup, files: files, tab: 'Ajustes');
    await tapVisible(tester, find.text('Restaurar'));
    await tester.tap(find.text('Elegir archivo .remibak'));
    await tester.pumpAndSettle();
    await _type(tester, 'Contraseña del respaldo', 'clave-inventada');
    await tester.tap(find.widgetWithText(FilledButton, 'Restaurar').last);
    app.lock();
    backup.holdRestore!.complete();
    await tester.pumpAndSettle();
    app.expectOnlyRoot(tester);
  });

  testWidgets('escáner: el código llega con Remi bloqueado, no se abre el emparejamiento', (tester) async {
    final result = Completer<QrScanResult>();
    final sync = FakeSync();
    final app = await _pump(tester, sync: sync, scanner: (_) => result.future, tab: 'Ajustes');
    await tapVisible(tester, find.text('Emparejar con la PC'));
    app.lock();
    result.complete(const QrScanResult.scanned('REMI-QR'));
    await tester.pumpAndSettle();
    expect(find.byType(PairingDialog), findsNothing);
    expect(sync.pairedQr, isNull);
    app.expectOnlyRoot(tester);
  });

  test('bloqueado, el controlador no usa el repositorio aunque se cierre', () async {
    var locked = false;
    final repo = FakeReminderRepository(sampleForTests());
    final c = RemiController(repository: repo, money: repo, settings: repo, lockCheck: () => locked)..start();
    await Future<void>.delayed(Duration.zero);
    final r = c.all.first;
    repo.calls.clear();
    locked = true;
    await repo.close();
    expect(c.isDisposed, isTrue);
    await c.save(r);
    expect(await c.saveAll([r]), isEmpty);
    await c.delete(r);
    expect(await c.complete(r), isNull);
    await c.undoComplete(r.id);
    await c.setHideAmounts(true);
    await c.dismissSuggestion('x');
    c.tick();
    expect(repo.calls, isEmpty);
    c.dispose();
  });

  testWidgets('sin bloqueo, las mismas cuotas sí se crean', (tester) async {
    final app = await _pump(tester, reader: _Reader(invented()), tab: 'Dinero');
    await _openPlan(tester);
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    expect(created(app.repo), hasLength(3));
    expect(app.repo, isA<BatchReminderRepository>());
  });
}
