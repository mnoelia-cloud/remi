// Lo que la persona tocó en una notificación, y cómo se codifica en el
// payload y en los botones (Android y Windows).
import 'dart:convert';
import 'dart:math';

import 'time_math.dart';

/// Acción que el servicio entrega por `NotificationService.onAction`.
enum NotificationActionKind {
  /// Tocó la notificación o "Abrir". [NotificationAction.reminderId] es null
  /// si vino del resumen del día. No hace falta confirmarla.
  abrir,

  /// Botón "Hecho": hay que marcar el recordatorio como hecho
  /// (`ReminderRepository.complete`) si sigue activo y su vencimiento no es
  /// posterior a [NotificationAction.occurrence]. En una medicina ("Tomada")
  /// es `MedicineRepository.takeDose(id, at: occurrence)`, que no anota dos
  /// veces la misma toma. Después, confirmarla con
  /// `NotificationService.acknowledge`.
  hecho,

  /// Botón "Posponer 1 h" ("Posponer 10 min" en medicinas): el servicio ya
  /// programó el aviso de nuevo. Es informativo: no hace falta mover el
  /// vencimiento. También se confirma con `NotificationService.acknowledge`.
  posponer,

  /// Tocó (+) en el widget: abrir "anotar". Se entrega una sola vez (tras
  /// desbloquear) y no se confirma.
  nuevo,

  /// Tocó el aviso "Revisión del domingo". Como [nuevo], no se confirma.
  revision,
}

class NotificationAction {
  const NotificationAction(
    this.kind, {
    this.reminderId,
    required this.at,
    this.occurrence,
    this.id = '',
  });

  final NotificationActionKind kind;
  final String? reminderId;

  /// Cuándo se tocó.
  final DateTime at;

  /// Vencimiento (hora local de pared, como `Reminder.due`) de la repetición
  /// por la que avisó la notificación. Null si no se sabe (por ejemplo, en
  /// "Abrir" desde el resumen).
  ///
  /// La app aplica "Hecho" solo si el recordatorio sigue activo y
  /// `!reminder.due.isAfter(occurrence)`: así, si la acción llega dos veces
  /// (se reentrega hasta que se confirma), la segunda no hace nada.
  final DateTime? occurrence;

  /// Identificador único de la acción: se usa para confirmarla
  /// (`NotificationService.acknowledge`) y para no guardarla dos veces.
  /// Vacío solo si se creó a mano fuera del servicio.
  final String id;

  /// Hay que confirmarla con `NotificationService.acknowledge` (hecho y
  /// posponer). Hasta entonces se vuelve a entregar al próximo oyente.
  bool get needsAcknowledge =>
      kind == NotificationActionKind.hecho || kind == NotificationActionKind.posponer;

  static final Random _random = Random.secure();

  /// Id nuevo, aleatorio (no dice nada del recordatorio).
  static String newId() {
    String part() => _random.nextInt(1 << 32).toRadixString(36).padLeft(7, '0');
    return '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-${part()}${part()}';
  }

  NotificationAction withId(String id) => NotificationAction(
        kind,
        reminderId: reminderId,
        at: at,
        occurrence: occurrence,
        id: id,
      );

  Map<String, Object?> toJson() => {
        'k': kind.name,
        if (reminderId != null) 'r': reminderId,
        't': at.toUtc().millisecondsSinceEpoch,
        if (occurrence case final o?) 'o': encodeWall(o),
        if (id.isNotEmpty) 'i': id,
      };

  static NotificationAction? fromJson(Object? json) {
    if (json is! Map) return null;
    final kind = NotificationActionKind.values
        .where((k) => k.name == json['k'])
        .firstOrNull;
    final t = json['t'];
    final r = json['r'];
    final o = json['o'];
    final i = json['i'];
    if (kind == null || t is! int) return null;
    return NotificationAction(
      kind,
      reminderId: r is String ? r : null,
      at: DateTime.fromMillisecondsSinceEpoch(t, isUtc: true).toLocal(),
      occurrence: o is String ? decodeWall(o) : null,
      id: i is String ? i : '',
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NotificationAction &&
      other.kind == kind &&
      other.reminderId == reminderId &&
      other.at == at &&
      other.occurrence == occurrence &&
      other.id == id;

  @override
  int get hashCode => Object.hash(kind, reminderId, at, occurrence, id);

  @override
  String toString() => 'NotificationAction(${kind.name}, $reminderId, $id)';
}

/// Respuesta interna, antes de decidir qué hacer.
enum ResponseKind { ver, hecho, posponer, resumen, abrir, recordar8, revision }

class ParsedResponse {
  const ParsedResponse(this.kind, [this.reminderId, this.occurrence, this.medicine = false]);

  final ResponseKind kind;
  final String? reminderId;

  /// Vencimiento de la repetición por la que avisó la notificación (ver
  /// [NotificationAction.occurrence]), si el payload lo trae. En una medicina
  /// es la hora de la toma.
  final DateTime? occurrence;

  /// El aviso es de una medicina (decide cuánto se pospone, también con Remi
  /// bloqueado).
  final bool medicine;

  /// Para enviarla entre isolates (Android: del isolate de fondo al principal).
  String encode() => jsonEncode([
        kind.name,
        reminderId,
        if (occurrence != null || medicine)
          occurrence == null ? null : encodeWall(occurrence!),
        if (medicine) 'm',
      ]);

  static ParsedResponse? decode(Object? message) {
    if (message is! String) return null;
    try {
      final list = jsonDecode(message);
      if (list is! List || list.isEmpty) return null;
      final kind = ResponseKind.values.where((k) => k.name == list[0]).firstOrNull;
      if (kind == null) return null;
      final id = list.length > 1 && list[1] is String ? list[1] as String : null;
      final occurrence =
          list.length > 2 && list[2] is String ? decodeWall(list[2] as String) : null;
      return ParsedResponse(kind, id, occurrence, list.length > 3 && list[3] == 'm');
    } on FormatException {
      return null;
    }
  }

  @override
  bool operator ==(Object other) =>
      other is ParsedResponse &&
      other.kind == kind &&
      other.reminderId == reminderId &&
      other.occurrence == occurrence &&
      other.medicine == medicine;

  @override
  int get hashCode => Object.hash(kind, reminderId, occurrence, medicine);

  @override
  String toString() => 'ParsedResponse(${kind.name}, $reminderId)';
}

/// Textos de payload y de los argumentos de los botones. Solo llevan el id
/// del recordatorio (aleatorio, sin datos personales), si se sabe el
/// vencimiento de la repetición (`remi:hecho:<id>:<vencimiento>`, ver
/// [encodeWall]) y, en una medicina, una `:m` al final.
abstract final class NotificationPayloads {
  static const String prefix = 'remi:';
  static const String summary = 'remi:resumen';
  static const String open = 'remi:abrir';
  static const String remindAt8 = 'remi:recordar8';
  static const String review = 'remi:revision';

  static String view(String reminderId, [DateTime? occurrence, bool medicine = false]) =>
      'remi:ver:${_ref(reminderId, occurrence, medicine)}';
  static String done(String reminderId, [DateTime? occurrence, bool medicine = false]) =>
      'remi:hecho:${_ref(reminderId, occurrence, medicine)}';
  static String snooze(String reminderId, [DateTime? occurrence, bool medicine = false]) =>
      'remi:posponer:${_ref(reminderId, occurrence, medicine)}';

  static String _ref(String reminderId, DateTime? occurrence, bool medicine) {
    final wall = occurrence == null ? '' : encodeWall(occurrence);
    final tail = medicine ? ':$wall:m' : (occurrence == null ? '' : ':$wall');
    return '${Uri.encodeComponent(reminderId)}$tail';
  }
}

/// Ids de los botones en Android (el recordatorio va en el payload).
abstract final class AndroidActionIds {
  static const String done = 'hecho';
  static const String snooze = 'posponer';
  static const String open = 'abrir';
  static const String remindAt8 = 'recordar8';
}

/// Interpreta una respuesta del plugin.
///
/// - Windows: el botón llega en [actionId] con el texto completo
///   (`remi:hecho:<id>:<vencimiento>`); al tocar el cuerpo llega el payload.
/// - Android: [actionId] es el id corto del botón ("hecho") y el recordatorio
///   (y su vencimiento) va en el [payload] de la notificación
///   (`remi:ver:<id>:<vencimiento>`).
ParsedResponse? parseNotificationResponse({String? actionId, String? payload}) {
  if (actionId != null && actionId.startsWith(NotificationPayloads.prefix)) {
    return _parsePayload(actionId);
  }
  if (actionId != null && actionId.isNotEmpty) {
    final fromPayload = payload == null ? null : _parsePayload(payload);
    final id = fromPayload?.reminderId;
    final occurrence = fromPayload?.occurrence;
    final medicine = fromPayload?.medicine ?? false;
    return switch (actionId) {
      AndroidActionIds.done =>
        id == null ? null : ParsedResponse(ResponseKind.hecho, id, occurrence, medicine),
      AndroidActionIds.snooze =>
        id == null ? null : ParsedResponse(ResponseKind.posponer, id, occurrence, medicine),
      AndroidActionIds.open => const ParsedResponse(ResponseKind.abrir),
      AndroidActionIds.remindAt8 => const ParsedResponse(ResponseKind.recordar8),
      _ => null,
    };
  }
  return payload == null ? null : _parsePayload(payload);
}

ParsedResponse? _parsePayload(String text) {
  if (!text.startsWith(NotificationPayloads.prefix)) return null;
  // El id va codificado con Uri.encodeComponent: no tiene ":" sueltos.
  final parts = text.substring(NotificationPayloads.prefix.length).split(':');
  final kind = ResponseKind.values.where((k) => k.name == parts[0]).firstOrNull;
  if (kind == null) return null;
  String? id;
  if (parts.length > 1) {
    try {
      id = Uri.decodeComponent(parts[1]);
    } catch (_) {
      return null; // "%" mal formado
    }
    if (id.isEmpty) id = null;
  }
  final needsId = kind == ResponseKind.ver ||
      kind == ResponseKind.hecho ||
      kind == ResponseKind.posponer;
  if (needsId && id == null) return null;
  // Un vencimiento ilegible no invalida la respuesta: queda sin vencimiento.
  final occurrence = needsId && parts.length > 2 ? decodeWall(parts[2]) : null;
  final medicine = needsId && parts.length > 3 && parts[3] == 'm';
  return ParsedResponse(kind, needsId ? id : null, occurrence, medicine);
}
