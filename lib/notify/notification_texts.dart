// Textos de las notificaciones, en español y tratando de "tú".
//
// Por defecto son discretos (plan: "Notificaciones discretas"): no dicen el
// título, la persona ni el monto, solo que hay algo y cuándo vence. El modo
// detallado (opcional) muestra el título, el tipo y, si tiene, el monto con
// su moneda (`moneyText`, igual que en la app).
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/today.dart';
import 'time_math.dart';

/// Título y cuerpo de una notificación.
typedef NoticeText = ({String title, String body});

class NotificationTexts {
  const NotificationTexts();

  static const String appName = 'Remi';

  // Botones.
  static const String done = 'Hecho';
  static const String doneMedicine = 'Tomada';
  static const String donePaid = 'Pagado';
  static const String donePaidToMe = 'Me pagó';
  static const String doneReturned = 'Me lo devolvieron';
  static const String snooze = 'Posponer 1 h';
  static const String snoozeMedicine = 'Posponer 10 min';

  /// Texto del botón "posponer" según el tipo.
  static String snoozeLabel(ReminderType? type) =>
      type == ReminderType.medicina ? snoozeMedicine : snooze;

  // Aviso de compra (stock de medicinas). Nunca dice cuál ni cuánto queda.
  static const String restockTitle = 'Revisa tu stock';
  static const String restockBody = 'Abre Remi para ver qué comprar.';

  static const String open = 'Abrir';
  static const String remindAt8 = 'Recordar a las 8:00';

  /// Texto del botón "hecho" según el tipo (la acción es la misma: completa
  /// el recordatorio). Sin tipo conocido, "Hecho".
  static String doneLabel(ReminderType? type) => switch (type) {
        ReminderType.medicina => doneMedicine,
        ReminderType.factura || ReminderType.debo => donePaid,
        ReminderType.meDeben => donePaidToMe,
        ReminderType.prestado => doneReturned,
        ReminderType.tarea || ReminderType.fecha || ReminderType.documento || null => done,
      };

  // Canal de Android (se ve en Ajustes > Notificaciones).
  static const String channelName = 'Avisos';
  static const String channelDescription =
      'Recordatorios de Remi. Por defecto no muestran nombres ni montos.';

  // Bandeja del sistema (PC).
  static const String trayTooltip = 'Remi';
  static const String menuOpen = 'Abrir';
  static const String menuLock = 'Bloquear';
  static const String menuQuit = 'Salir';
  static const String trayHintTitle = 'Remi sigue abierto';
  static const String trayHintBody =
      'Está en la bandeja del sistema y te seguirá avisando. '
      'Para cerrarlo del todo, usa Salir en su menú.';

  // Resumen del día.
  static const String summaryTitle = 'Remi · Resumen del día';
  static const String summaryEmpty = 'Nada para hoy';
  static const String summaryUnknown = 'Abre Remi para ver tu día';

  // Revisión semanal (domingos).
  static const String reviewTitle = 'Revisión del domingo';
  static const String reviewBody = 'Toca para verla.';

  /// Texto de un aviso de [r]. [occurrenceDue] es el vencimiento al que
  /// pertenece el aviso (en algo que se repite puede ser uno siguiente).
  NoticeText alert(
    Reminder r,
    PlannedAlert a,
    DateTime occurrenceDue, {
    bool detailed = false,
  }) {
    final due = occurrenceDue;
    final days = calendarDays(a.at, due);
    final hora = r.allDay ? '' : ' a las ${hhmm(due)}';
    final atTime = !r.allDay && _sameMinute(a.at, due);

    String vence() {
      if (days <= 0) return 'hoy$hora';
      if (days == 1) return 'mañana$hora';
      return 'en $days días';
    }

    String vencio() {
      final ago = calendarDays(due, a.at);
      if (ago <= 0) return 'hoy';
      if (ago == 1) return 'ayer';
      return 'hace $ago días';
    }

    if (detailed) {
      final title = r.title.trim().isEmpty ? r.type.label : r.title.trim();
      final when = switch (a.kind) {
        AlertKind.insistir => 'venció ${vencio()}',
        _ when atTime => 'ahora',
        _ => 'vence ${vence()}',
      };
      final cents = r.amountCents;
      final amount =
          r.type.hasAmount && cents != null && cents > 0 ? ' · ${moneyText(cents, r.currency)}' : '';
      return (title: title, body: '${r.type.label}$amount · $when');
    }

    return switch (a.kind) {
      AlertKind.antes => (
          title: 'Se acerca un recordatorio',
          body: 'Vence ${vence()}',
        ),
      AlertKind.insistir => (
          title: 'Sigue pendiente un recordatorio',
          body: 'Venció ${vencio()}',
        ),
      _ => (
          title: 'Tienes un recordatorio',
          body: atTime ? 'Para ahora' : 'Para ${vence()}',
        ),
    };
  }

  /// Aviso de "Posponer". Siempre discreto: puede programarse con Remi
  /// bloqueado, sin acceso a los datos. Con [medicine], fueron 10 minutos.
  NoticeText snoozed({bool medicine = false}) => (
        title: 'Recordatorio pospuesto',
        body: medicine ? 'Lo pospusiste hace 10 minutos' : 'Lo pospusiste hace 1 hora',
      );

  /// Cuerpo del resumen: "3 para hoy · 2 vencidos" o "Nada para hoy".
  String summaryBody(DaySummary s) =>
      s.hoy.isEmpty && s.vencidos.isEmpty ? summaryEmpty : s.discreetLine;

  static bool _sameMinute(DateTime a, DateTime b) =>
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day &&
      a.hour == b.hour &&
      a.minute == b.minute;
}
