import 'package:flutter_test/flutter_test.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/ui/actions.dart';
import 'package:remi/ui/views.dart';

import 'ui_test_helpers.dart';

void main() {
  final all = sampleForTests();

  List<String> ids(ReminderGroup g) => [for (final r in g.items) r.id];

  test('Hoy: vencidos, hoy y próximos 30 días', () {
    final v = buildView(HomeView.hoy, all, testNow);
    expect(v.title, 'Hoy');
    expect(v.subtitle, 'sábado 12 de diciembre');
    expect([for (final g in v.groups) g.title], ['Vencidos', 'Hoy', 'Próximos 30 días']);
    expect(v.groups.first.late, isTrue);
    expect(ids(v.groups[0]), ['carla', 'tel']);
    expect(ids(v.groups[1]), ['mama', 'dent', 'pild']);
    expect(ids(v.groups[2]), ['talad', 'alq', 'juan', 'luz', 'marcos', 'seguro']);
  });

  test('números de las tarjetas', () {
    expect(tileCount(SmartView.hoy, all, testNow), '3');
    expect(tileCount(SmartView.programados, all, testNow), '11');
    expect(tileCount(SmartView.deudas, all, testNow), r'$ 350');
    expect(tileCount(SmartView.pagos, all, testNow), '3');
    expect(tileCount(SmartView.urgentes, all, testNow), '2');
    expect(tileCount(SmartView.hechos, all, testNow), '2');
    // A las 11:00 ya pasó la hora del cumpleaños y del dentista.
    expect(tileCount(SmartView.urgentes, all, DateTime(2026, 12, 12, 11)), '4');
  });

  test('Programados agrupa por cercanía', () {
    final v = buildView(const HomeView.smart(SmartView.programados), all, testNow);
    expect([for (final g in v.groups) g.title], ['Vencidos', 'Hoy', 'Esta semana', 'Más adelante']);
    expect(ids(v.groups[2]), ['talad', 'alq', 'juan', 'luz']);
  });

  test('Deudas, Pagos, Urgentes y Hechos', () {
    final deudas = buildView(const HomeView.smart(SmartView.deudas), all, testNow);
    // Sin personas: "Me deben" y "Debo" como antes.
    expect(deudas.subtitle, 'me deben y debo');
    expect(deudas.totals, [('Te deben', r'$ 350'), ('Debes', r'$ 120')]);
    expect(ids(deudas.groups[0]), ['carla', 'juan']);
    expect(ids(deudas.groups[1]), ['marcos']);

    final pagos = buildView(const HomeView.smart(SmartView.pagos), all, testNow);
    expect(pagos.subtitle, 'facturas de diciembre');
    expect([for (final g in pagos.groups) g.title], ['Pendientes', 'Pagadas']);
    expect(ids(pagos.groups[0]), ['tel', 'alq', 'luz']);
    expect(ids(pagos.groups[1]), ['gas']);
    expect(pagos.totals, [('Faltan', r'$ 365'), ('Pagadas', r'$ 18')]);

    final urg = buildView(const HomeView.smart(SmartView.urgentes), all, DateTime(2026, 12, 12, 11));
    expect(ids(urg.groups[0]), ['carla', 'tel']);
    expect(ids(urg.groups[1]), ['mama', 'dent']);

    final hechos = buildView(const HomeView.smart(SmartView.hechos), all, testNow);
    expect(ids(hechos.groups.single), ['regalo', 'gas']);
  });

  group('Dinero (fase 2)', () {
    final names = {for (final p in samplePeople()) p.id: p.name};
    String? personName(String id) => names[id];
    Reminder debt(String id, ReminderType type, int cents, {String? person, String currency = 'ARS'}) => Reminder(
      id: id,
      type: type,
      title: id,
      due: DateTime(2026, 12, 20),
      updatedAt: DateTime.utc(2026),
      amountCents: cents,
      personId: person,
      currency: currency,
    );

    test('Deudas por persona, con saldo y cada moneda por separado', () {
      final extra = [...all, debt('usd', ReminderType.meDeben, 5000, person: 'p-carla', currency: 'USD')];
      final pay = Payment(id: 'x', reminderId: 'carla', amountCents: 5000, date: DateTime(2026, 12, 11));
      final v = buildView(
        const HomeView.smart(SmartView.deudas),
        extra,
        testNow,
        payments: [pay],
        personName: personName,
      );
      expect(v.subtitle, 'por persona');
      expect([for (final g in v.groups) g.title], ['Carla', 'Marcos', 'Sin persona']);
      expect(ids(v.groups[0]), ['carla', 'usd']);
      expect(v.groups[0].trailing, r'te debe $ 150 + US$ 50');
      expect(v.groups[1].trailing, r'le debes $ 120');
      expect(ids(v.groups[2]), ['juan']);
      expect(v.totals, [('Te deben', r'$ 300 + US$ 50'), ('Debes', r'$ 120')]);
    });

    test('una persona borrada pasa a "Sin persona"', () {
      final v = buildView(
        const HomeView.smart(SmartView.deudas),
        all,
        testNow,
        personName: (id) => id == 'p-carla' ? null : names[id],
      );
      expect([for (final g in v.groups) g.title], ['Marcos', 'Sin persona']);
      expect(ids(v.groups[1]), ['carla', 'juan']);
    });

    test(r'tarjeta Deudas: pesos, "+ US$" y solo dólares', () {
      expect(tileExtra(SmartView.deudas, all, testNow), isNull);
      final both = [...all, debt('usd', ReminderType.meDeben, 5000, currency: 'USD')];
      expect(tileCount(SmartView.deudas, both, testNow), r'$ 350');
      expect(tileExtra(SmartView.deudas, both, testNow), r'+ US$');
      final onlyUsd = [debt('usd', ReminderType.meDeben, 5000, currency: 'USD')];
      expect(tileCount(SmartView.deudas, onlyUsd, testNow), r'US$ 50');
      expect(tileExtra(SmartView.deudas, onlyUsd, testNow), isNull);
      // Con pagos cuenta el saldo; con el ojito, "••••".
      final pay = Payment(id: 'x', reminderId: 'carla', amountCents: 20000, date: DateTime(2026, 12, 11));
      expect(tileCount(SmartView.deudas, all, testNow, payments: [pay]), r'$ 150');
      expect(tileCount(SmartView.deudas, all, testNow, fmt: (_, _) => '••••'), '••••');
    });

    test('Pagos: las de meses anteriores que siguen pendientes van primero', () {
      final extra = [
        ...all,
        Reminder(
          id: 'nov',
          type: ReminderType.factura,
          title: 'Agua',
          due: DateTime(2026, 11, 20),
          updatedAt: DateTime.utc(2026),
          amountCents: 1000,
        ),
        Reminder(
          id: 'ene',
          type: ReminderType.factura,
          title: 'Internet',
          due: DateTime(2027, 1, 3),
          updatedAt: DateTime.utc(2026),
          amountCents: 1000,
        ),
      ];
      final v = buildView(const HomeView.smart(SmartView.pagos), extra, testNow);
      expect([for (final g in v.groups) g.title], ['De meses anteriores', 'Pendientes', 'Pagadas']);
      expect(v.groups.first.late, isTrue);
      expect(ids(v.groups.first), ['nov']);
      expect(ids(v.groups[1]), ['tel', 'alq', 'luz']);
      expect(tileCount(SmartView.pagos, extra, testNow), '4');
    });
  });

  test('vista de una lista', () {
    final casa = buildView(const HomeView.list('Casa'), all, testNow);
    expect(casa.title, 'Casa');
    expect(ids(casa.groups[0]), ['alq', 'luz']);
    expect(ids(casa.groups[1]), ['gas']);
    final vacia = buildView(const HomeView.list('Trabajo'), all, testNow);
    expect(vacia.isEmpty, isTrue);
  });

  test('Mis listas: las de siempre y las nuevas', () {
    final extra = [
      ...all,
      Reminder(
        id: 'z',
        type: ReminderType.tarea,
        title: 'Informe',
        due: DateTime(2026, 12, 20),
        listName: 'Trabajo',
        updatedAt: DateTime.utc(2026),
      ),
    ];
    final lists = listsFor(extra);
    expect([for (final l in lists) l.name], ['Personal', 'Dinero', 'Casa', 'Salud', 'Documentos', 'Trabajo']);
    expect(lists.firstWhere((l) => l.name == 'Dinero').pending, 4);
    expect(lists.firstWhere((l) => l.name == 'Casa').pending, 2);
  });

  group('posponer', () {
    test('destinos desde el sábado a las 08:00', () {
      expect(postponeTarget(PostponeOption.unaHora, testNow), DateTime(2026, 12, 12, 9));
      expect(postponeTarget(PostponeOption.estaNoche, testNow), DateTime(2026, 12, 12, 20));
      expect(postponeTarget(PostponeOption.manana, testNow), DateTime(2026, 12, 13, 9));
      expect(postponeTarget(PostponeOption.proximaSemana, testNow), DateTime(2026, 12, 14, 9));
    });

    test('la próxima semana desde un lunes es el lunes siguiente', () {
      expect(postponeTarget(PostponeOption.proximaSemana, DateTime(2026, 12, 14, 10)), DateTime(2026, 12, 21, 9));
    });

    test('a fin de mes y de año', () {
      expect(postponeTarget(PostponeOption.manana, DateTime(2026, 12, 31, 22)), DateTime(2027, 1, 1, 9));
      expect(postponeTarget(PostponeOption.unaHora, DateTime(2026, 12, 31, 23, 30)), DateTime(2027, 1, 1, 0, 30));
    });

    test('"Esta noche" solo antes de las 20:00', () {
      expect(postponeOptions(testNow), PostponeOption.values);
      expect(postponeOptions(DateTime(2026, 12, 12, 21)), isNot(contains(PostponeOption.estaNoche)));
      expect(whenText(DateTime(2026, 12, 12, 20), testNow), 'hoy 20:00');
      expect(whenText(DateTime(2026, 12, 13, 9), testNow), 'dom 13 dic · 09:00');
    });

    test('botón principal según el tipo', () {
      expect(primaryActionLabel(ReminderType.factura), 'Marcar pagado');
      expect(primaryActionLabel(ReminderType.medicina), 'Tomada');
      expect(primaryActionLabel(ReminderType.tarea), 'Hecho');
    });
  });
}
