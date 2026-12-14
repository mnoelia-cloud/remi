import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/sample_data.dart';
import 'package:remi/domain/alerts.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/today.dart';

List<String> titles(List<Reminder> l) => [for (final r in l) r.title];

void main() {
  // "Hoy" de la maqueta del plan: sábado 12 de diciembre de 2026.
  final t0 = DateTime(2026, 12, 12, 10);

  test('la pantalla Hoy queda como en la maqueta', () {
    final s = summarize(sampleReminders(t0), t0);
    expect(titles(s.vencidos), ['Carla te debe', 'Factura de teléfono']);
    expect(titles(s.hoy), ['Cumpleaños de mamá', 'Pastillas', 'Llamar al dentista']);
    expect(titles(s.proximos), [
      'Taladro prestado a Luis',
      'Alquiler',
      'Juan te debe',
      'Luz',
      'Pagarle a Marcos',
      'Internet',
      'Vence el seguro del auto',
      'Renovar pasaporte',
    ]);
    expect(s.discreetLine, '3 para hoy · 2 vencidos');
  });

  test('las fechas se corren con now', () {
    final other = DateTime(2027, 3, 1, 9);
    final s = summarize(sampleReminders(other), other);
    expect([s.vencidos.length, s.hoy.length, s.proximos.length], [2, 3, 8]);
    final luz = sampleReminders(other).firstWhere((r) => r.title == 'Luz');
    expect(luz.due, DateTime(2027, 3, 8));
  });

  test('fechas y montos de la maqueta', () {
    final byTitle = {for (final r in sampleReminders(t0)) r.title: r};
    expect(byTitle['Factura de teléfono']!.due, DateTime(2026, 12, 11));
    expect(byTitle['Factura de teléfono']!.amountCents, 2500);
    expect(byTitle['Carla te debe']!.amountCents, 30000);
    expect(byTitle['Cumpleaños de mamá']!.due, DateTime(2026, 12, 12, 8));
    expect(byTitle['Cumpleaños de mamá']!.repeat.freq, RepeatFreq.anual);
    expect(byTitle['Alquiler']!.repeat, const RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: 15));
    expect(byTitle['Taladro prestado a Luis']!.notes, 'Se lo presté el 30 de noviembre.');
    expect(byTitle['Renovar pasaporte']!.due, DateTime(2027, 1, 11));
  });

  test('3 hechos, ids únicos y montos solo donde corresponde', () {
    final items = sampleReminders(t0);
    expect(items.where((r) => r.status == ReminderStatus.hecho), hasLength(3));
    expect(items.map((r) => r.id).toSet(), hasLength(items.length));
    for (final r in items) {
      if (r.amountCents != null) expect(r.type.hasAmount, isTrue, reason: r.title);
    }
  });

  test('personas y pagos de ejemplo apuntan a recordatorios que existen', () {
    final byId = {for (final r in sampleReminders(t0)) r.id: r};
    final people = {for (final p in samplePeople()) p.id};
    expect(people, hasLength(samplePeople().length));
    expect(people.intersection(byId.keys.toSet()), isEmpty, reason: 'ids de personas y de recordatorios distintos');
    final named = <String>{};
    for (final r in sampleReminders(t0)) {
      if (r.personId != null) {
        expect(people, contains(r.personId), reason: r.title);
        named.add(r.personId!);
      }
    }
    expect(named, people, reason: 'toda persona de ejemplo tiene algo');
    for (final pay in samplePayments(t0)) {
      expect(byId.keys, contains(pay.reminderId));
      expect(isDebt(byId[pay.reminderId]!), isTrue);
      expect(pay.date.isBefore(t0), isTrue);
    }
    expect(samplePayments(t0).single.reminderId, 'ejemplo-carla');
    expect(byId['ejemplo-carla']!.personId, 'ejemplo-persona-carla');
  });

  test('dinero de ejemplo: una deuda en dólares y totales por moneda como en la maqueta', () {
    final items = sampleReminders(t0);
    final pedro = items.firstWhere((r) => r.title == 'Pedro te debe');
    expect(pedro.currency, 'USD');
    expect(pedro.amountCents, 10000);
    expect(pedro.due, DateTime(2027, 1, 21));

    final s = summarizeMoney(items, samplePayments(t0), t0);
    final ars = s.totalsFor('ARS');
    expect(ars.owedToMeCents, 20000 + 15000, reason: 'Carla (300 − 100) y Juan');
    expect(ars.iOweCents, 12000, reason: 'Marcos');
    expect(ars.billsDueCents, 2500 + 30000 + 4000 + 3000, reason: 'teléfono, alquiler, luz e internet');
    expect(ars.billsPaidCents, 1800 + 2200, reason: 'gas y agua');
    expect(s.totalsFor('USD').owedToMeCents, 10000);
    expect([for (final p in s.people) p.personId], [
      'ejemplo-persona-carla',
      'ejemplo-persona-juan',
      'ejemplo-persona-marcos',
      'ejemplo-persona-pedro',
    ]);
    final carla = sampleReminders(t0).firstWhere((r) => r.id == 'ejemplo-carla');
    expect(paidFraction(carla, samplePayments(t0)), closeTo(1 / 3, 1e-9));
  });

  test('todos los ejemplos activos tienen avisos válidos', () {
    for (final r in sampleReminders(t0).where((r) => r.isActive)) {
      final alerts = plannedAlertsFor(r, t0);
      expect(alerts.length, lessThanOrEqualTo(8), reason: r.title);
      expect(alerts.every((a) => a.at.isAfter(t0)), isTrue, reason: r.title);
    }
  });
}
