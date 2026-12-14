// CONTRATO COMPARTIDO (firma fija). Dueño: data-engineer.
// La pantalla Hoy (ui-builder) y el resumen de las 00:00 (notifications-engineer) lo usan.
import 'models.dart';

/// Recordatorios activos agrupados como en la pantalla Hoy.
class DaySummary {
  const DaySummary({
    required this.day,
    required this.vencidos,
    required this.hoy,
    required this.proximos,
  });

  /// Medianoche del día resumido.
  final DateTime day;

  /// Vencidos antes de hoy y no hechos (del más viejo al más nuevo).
  final List<Reminder> vencidos;

  /// Vencen hoy (aunque la hora ya haya pasado), por hora.
  final List<Reminder> hoy;

  /// Vencen en los próximos días (sin incluir hoy), por fecha.
  final List<Reminder> proximos;

  /// Total de recordatorios en los tres grupos.
  int get total => vencidos.length + hoy.length + proximos.length;

  /// No hay nada vencido, ni para hoy, ni próximo.
  bool get isEmpty => total == 0;

  /// Texto discreto para notificaciones: sin nombres ni montos.
  /// Ejemplo: "3 para hoy · 2 vencidos".
  String get discreetLine {
    final parts = <String>['${hoy.length} para hoy'];
    if (vencidos.isNotEmpty) {
      parts.add('${vencidos.length} ${vencidos.length == 1 ? 'vencido' : 'vencidos'}');
    }
    return parts.join(' · ');
  }
}

/// Agrupa [items] para el día de [now]. Ignora los no activos (hechos,
/// archivados y borrados).
///
/// - Vencidos: fecha anterior a hoy.
/// - Hoy: cualquier hora de hoy, también si ya pasó (la pantalla la marca).
/// - Próximos: de mañana hasta [proximosDias] días después de hoy, inclusive
///   (con 30, el día +30 entra y el +31 no). Un valor negativo cuenta como 0.
///
/// Cada grupo va ordenado por vencimiento; a igual hora, los de "todo el día"
/// primero y luego por título e id, para que el orden sea estable.
DaySummary summarize(List<Reminder> items, DateTime now, {int proximosDias = 30}) {
  final dias = proximosDias < 0 ? 0 : proximosDias;
  final start = DateTime(now.year, now.month, now.day);
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  final limit = DateTime(now.year, now.month, now.day + 1 + dias);
  final active = items.where((r) => r.isActive).toList()..sort(_byDue);
  return DaySummary(
    day: start,
    vencidos: [for (final r in active) if (r.due.isBefore(start)) r],
    hoy: [
      for (final r in active)
        if (!r.due.isBefore(start) && r.due.isBefore(tomorrow)) r,
    ],
    proximos: [
      for (final r in active)
        if (!r.due.isBefore(tomorrow) && r.due.isBefore(limit)) r,
    ],
  );
}

int _byDue(Reminder a, Reminder b) {
  final byDue = a.due.compareTo(b.due);
  if (byDue != 0) return byDue;
  if (a.allDay != b.allDay) return a.allDay ? -1 : 1;
  final byTitle = a.title.compareTo(b.title);
  if (byTitle != 0) return byTitle;
  return a.id.compareTo(b.id);
}
