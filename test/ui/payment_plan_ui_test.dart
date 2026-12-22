// Plan de pagos desde una foto, con un lector falso y tablas inventadas.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/payment_plan.dart';
import 'package:remi/ui/plan/plan_review_screen.dart';
import 'package:remi/ui/remi_home.dart';

import 'fake_repository.dart';
import 'ui_test_helpers.dart';

/// Tabla inventada de 3 cuotas; con [bad], la 2 no cuadra y la 3 no tiene cuota.
PaymentPlan invented({bool bad = false}) => validatePlan(PaymentPlan(
  loanCents: 3000000,
  loanDate: DateTime(2026, 11, 20),
  totalCents: 3600000,
  proposedDay: 20,
  rows: [
    const PlanRow(number: 1, capitalCents: 1000000, interestCents: 300000, installmentCents: 1300000, month: 12),
    PlanRow(number: 2, capitalCents: 1000000, interestCents: 200000, installmentCents: bad ? 1900000 : 1200000, month: 1),
    PlanRow(number: 3, capitalCents: 1000000, interestCents: 100000, installmentCents: bad ? null : 1100000, month: 2),
  ],
));

class FakeReader implements PhotoReader {
  FakeReader([PaymentPlan? plan]) : plan = plan ?? invented();

  PaymentPlan plan;
  final List<String> calls = [];
  Completer<void>? holdPick;
  PhotoReadException? pickError;
  bool cancel = false;

  @override
  Future<PickedPhoto?> pick(PhotoSource source) async {
    calls.add('pick:${source.name}');
    await holdPick?.future;
    if (pickError != null) throw pickError!;
    return cancel ? null : const PickedPhoto('foto');
  }

  @override
  Future<PaymentPlan> read(PickedPhoto photo, {required DateTime now}) async {
    calls.add('read');
    return plan;
  }

  @override
  Future<void> discard(PickedPhoto photo) async => calls.add('discard');

  @override
  Future<void> discardLost() async => calls.add('lost');
}

Future<FakeReminderRepository> pumpMoney(
  WidgetTester tester,
  FakeReader reader, {
  double textScale = 1,
  KeepUnlocked? keepUnlocked,
  FakeReminderRepository? repo,
  Size size = phoneSize,
  DateTime? now,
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
        clock: () => now ?? testNow,
        photoReader: reader,
        keepUnlocked: keepUnlocked,
      ),
      textScale: textScale,
    ),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Dinero'));
  await tester.pumpAndSettle();
  return repository;
}

Future<void> openPlan(WidgetTester tester, {String source = 'Sacar una foto'}) async {
  await tapVisible(tester, find.text('Plan de pagos desde una foto'));
  await tester.tap(find.text(source));
  await tester.pumpAndSettle();
}

List<Reminder> created(FakeReminderRepository repo) =>
    repo.items.where((r) => r.title.contains('(cuota') && !r.deleted).toList()
      ..sort((a, b) => a.due.compareTo(b.due));

void main() {
  testWidgets('crea una "Debo" por cuota con el día elegido, y Deshacer las quita', (tester) async {
    final reader = FakeReader();
    final keeps = <String>[];
    Future<T> keep<T>(Future<T> Function() action) async {
      keeps.add('pausa');
      final r = await action();
      keeps.add('fin');
      return r;
    }

    final repo = await pumpMoney(tester, reader, keepUnlocked: keep);
    await openPlan(tester, source: 'Elegir de la galería');
    expect(reader.calls, ['lost', 'lost', 'pick:gallery', 'read']);
    expect(keeps, ['pausa', 'fin']);
    expect(find.byType(PlanReviewScreen), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Día del mes de todas las cuotas'), '31');
    await tapVisible(tester, find.text('Carla'));
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();

    final list = created(repo);
    expect(list.map((r) => r.due), [DateTime(2026, 12, 31), DateTime(2027, 1, 31), DateTime(2027, 2, 28)]);
    expect(list.map((r) => r.amountCents), [1300000, 1200000, 1100000]);
    expect(list.every((r) => r.type == ReminderType.debo && r.currency == 'ARS' && r.personId == 'p-carla'), isTrue);
    expect(list.first.title, 'Préstamo (cuota 1/3)');
    expect(find.text('Se crearon 3 cuotas'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(created(repo), isEmpty);
  });

  testWidgets('filas que no cuadran: se avisa cuántas quedan fuera y se confirma', (tester) async {
    final repo = await pumpMoney(tester, FakeReader(invented(bad: true)));
    await openPlan(tester);
    expect(find.text('Capital más interés no da la cuota'), findsOneWidget);
    expect(find.text('Falta la cuota'), findsOneWidget);
    expect(find.text('1 fila queda fuera: le falta la cuota o el mes.'), findsOneWidget);

    await tester.tap(find.text('Crear 2 cuotas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('¿Crear 2 cuotas igual?'), findsOneWidget);
    expect(find.textContaining('1 fila queda fuera'), findsWidgets);
    await tester.tap(find.text('Seguir revisando'));
    await tester.pumpAndSettle();
    expect(created(repo), isEmpty);

    // Se corrigen las dos filas y ya no hay nada que confirmar.
    await tapVisible(tester, find.textContaining('Cuota 2 ·'));
    await tester.enterText(find.widgetWithText(TextField, 'Cuota'), '12.000');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    await tapVisible(tester, find.textContaining('Cuota 3 ·'));
    await tester.enterText(find.widgetWithText(TextField, 'Cuota'), '11000');
    await tester.tap(find.text('Aceptar'));
    await tester.pumpAndSettle();
    expect(find.text('Capital más interés no da la cuota'), findsNothing);
    expect(find.textContaining('queda fuera'), findsNothing);
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    expect(created(repo), hasLength(3));
  });

  testWidgets('confirmando, se guardan las que se pueden', (tester) async {
    final repo = await pumpMoney(tester, FakeReader(invented(bad: true)));
    await openPlan(tester);
    await tester.tap(find.text('Crear 2 cuotas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear igual'));
    await tester.pumpAndSettle();
    expect(created(repo), hasLength(2));
  });

  testWidgets('con el ojito cerrado la tabla no muestra montos', (tester) async {
    final repo = sampleRepository()..settings[kSettingHideAmounts] = 'si';
    await pumpMoney(tester, FakeReader(), repo: repo);
    await openPlan(tester);
    expect(find.textContaining('13.000'), findsNothing);
    expect(find.textContaining('36.000'), findsNothing);
    expect(find.textContaining('••••'), findsWidgets);
  });

  testWidgets('si falla un guardado no queda ninguna cuota', (tester) async {
    final repo = await pumpMoney(tester, FakeReader());
    await openPlan(tester);
    repo.failSaves = true;
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    expect(find.text('No se pudo guardar. Intenta de nuevo.'), findsOneWidget);
    expect(created(repo), isEmpty);
  });

  testWidgets('cuotas vencidas: avisa cuántas y deja omitirlas', (tester) async {
    // La primera vence en diciembre de 2026 y "hoy" es enero de 2027.
    final repo = await pumpMoney(tester, FakeReader(), now: DateTime(2027, 1, 10));
    await openPlan(tester);
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 cuota ya venció'), findsOneWidget);
    await tester.tap(find.text('Seguir revisando'));
    await tester.pumpAndSettle();
    expect(created(repo), isEmpty);

    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Omitir vencidas'));
    await tester.pumpAndSettle();
    expect(created(repo).map((r) => r.due), [DateTime(2027, 1, 20), DateTime(2027, 2, 20)]);
    expect(find.text('Se crearon 2 cuotas'), findsOneWidget);
    await tester.tap(find.text('Deshacer'));
    await tester.pumpAndSettle();
    expect(created(repo), isEmpty);
  });

  testWidgets('cuotas vencidas: se pueden crear todas igual', (tester) async {
    final repo = await pumpMoney(tester, FakeReader(), now: DateTime(2027, 1, 10));
    await openPlan(tester);
    await tester.tap(find.text('Crear 3 cuotas'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crear todas'));
    await tester.pumpAndSettle();
    expect(created(repo), hasLength(3));
    expect(repo.calls.where((c) => c.startsWith('saveAll')), ['saveAll:3']);
  });

  testWidgets('cancelar la cámara no abre nada; el permiso negado se explica', (tester) async {
    final reader = FakeReader()..cancel = true;
    await pumpMoney(tester, reader);
    await openPlan(tester);
    expect(find.byType(PlanReviewScreen), findsNothing);
    reader
      ..cancel = false
      ..pickError = const PhotoReadException('Remi no tiene permiso para usar la cámara.');
    await openPlan(tester);
    expect(find.text('Remi no tiene permiso para usar la cámara.'), findsOneWidget);
  });

  testWidgets('si la pantalla ya no está al volver, la foto se borra igual', (tester) async {
    final reader = FakeReader()..holdPick = Completer<void>();
    await pumpMoney(tester, reader);
    await tapVisible(tester, find.text('Plan de pagos desde una foto'));
    await tester.tap(find.text('Sacar una foto'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox()); // Remi se bloqueó.
    reader.holdPick!.complete();
    await tester.pumpAndSettle();
    expect(reader.calls.last, 'discard');
    expect(reader.calls, isNot(contains('read')));
  });

  testWidgets('tabla vacía: se dice y no se puede crear', (tester) async {
    await pumpMoney(tester, FakeReader(validatePlan(const PaymentPlan())));
    await openPlan(tester);
    expect(find.text('No se encontraron cuotas en la foto'), findsOneWidget);
    expect(find.textContaining('Crear '), findsNothing);
  });

  testWidgets('a 1,3x en pantalla angosta no se desborda y los toques miden 48', (tester) async {
    await pumpMoney(tester, FakeReader(invented(bad: true)), textScale: 1.3, size: const Size(360, 700));
    await openPlan(tester);
    expect(tester.takeException(), isNull);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tapVisible(tester, find.textContaining('Cuota 2 ·'));
    expect(tester.takeException(), isNull);
  });
}
