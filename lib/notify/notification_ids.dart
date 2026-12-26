// Ids estables de las notificaciones.
//
// Android usa un entero de 32 bits con signo y Windows lo usa como etiqueta
// del aviso, así que todos los ids son positivos y menores que 2^31.
import 'dart:convert';

import '../domain/alerts.dart';
import '../domain/models.dart';
import 'time_math.dart';

abstract final class NotificationIds {
  /// Resumen del día (00:00 en la PC).
  static const int summary = 1;

  /// Resumen pospuesto a las 8:00 ("Recordar a las 8:00").
  static const int summaryLater = 2;

  /// Aviso de prueba (pantalla de ajustes, más adelante).
  static const int test = 3;

  /// Aviso de una sola vez: "Remi sigue abierto en la bandeja".
  static const int trayHint = 4;

  /// Aviso de compra ("Revisa tu stock").
  static const int restock = 5;

  /// Avisos de recordatorios: [alertBase, alertBase + alertSpan).
  static const int alertBase = 0x10000000;
  static const int alertSpan = 0x60000000;

  /// "Posponer 1 h": uno por recordatorio, [snoozeBase, snoozeBase + snoozeSpan).
  static const int snoozeBase = 0x70000000;
  static const int snoozeSpan = 0x0FFFFFFF;

  static bool isAlert(int id) => id >= alertBase && id < alertBase + alertSpan;
  static bool isSnooze(int id) => id >= snoozeBase && id < snoozeBase + snoozeSpan;

  /// Ids que maneja la reprogramación (los fijos 1..5 van aparte).
  static bool isManaged(int id) => isAlert(id) || isSnooze(id);

  /// Clave estable de un aviso: recordatorio, hora de pared y tipo. El de una
  /// toma que coincide con la pospuesta lleva una marca, para que no se pisen.
  static String alertKey(PlannedAlert a) =>
      '${a.reminderId}|${wallKey(a.at)}|${a.kind.name}'
      '${a is CoincidentDoseAlert ? '|toma' : ''}';

  /// Id de un aviso. El mismo aviso da siempre el mismo id, así reprogramar
  /// no duplica ni pierde nada.
  static int alertId(PlannedAlert a) => alertBase + fnv1a32(alertKey(a)) % alertSpan;

  /// Id del aviso pospuesto de un recordatorio.
  static int snoozeId(String reminderId) =>
      snoozeBase + fnv1a32('pospuesto|$reminderId') % snoozeSpan;

  /// Ids para un grupo de avisos sin choques: si dos claves distintas dan el
  /// mismo id (muy raro), la siguiente en orden de clave usa el id siguiente
  /// libre. El resultado no depende del orden de [alerts].
  static Map<String, int> assign(Iterable<PlannedAlert> alerts) {
    final keys = {for (final a in alerts) alertKey(a)}.toList()..sort();
    final used = <int>{};
    final out = <String, int>{};
    for (final key in keys) {
      var offset = fnv1a32(key) % alertSpan;
      while (used.contains(alertBase + offset)) {
        offset = (offset + 1) % alertSpan;
      }
      used.add(alertBase + offset);
      out[key] = alertBase + offset;
    }
    return out;
  }
}

/// FNV-1a de 32 bits sobre los bytes UTF-8 de [text]. Estable entre
/// versiones y plataformas (no usa `hashCode`).
int fnv1a32(String text) {
  var hash = 0x811c9dc5;
  for (final byte in utf8.encode(text)) {
    hash ^= byte;
    hash = (hash * 0x01000193) & 0xFFFFFFFF;
  }
  return hash;
}
