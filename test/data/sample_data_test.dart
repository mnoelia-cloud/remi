import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/sample_data.dart';
import 'package:remi/domain/alerts.dart';
import 'package:remi/domain/models.dart';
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
    final ids = {for (final r in sampleReminders(t0)) r.id};
    final people = {for (final p in samplePeople()) p.id};
    for (final r in sampleReminders(t0)) {
      if (r.personId != null) expect(people, contains(r.personId), reason: r.title);
    }
    for (final pay in samplePayments(t0)) {
      expect(ids, contains(pay.reminderId));
    }
  });

  test('todos los ejemplos activos tienen avisos válidos', () {
    for (final r in sampleReminders(t0).where((r) => r.isActive)) {
      final alerts = plannedAlertsFor(r, t0);
      expect(alerts.length, lessThanOrEqualTo(8), reason: r.title);
      expect(alerts.every((a) => a.at.isAfter(t0)), isTrue, reason: r.title);
    }
  });
}
