// CONTRATO COMPARTIDO (ver PLAN.md, "Contratos"). Dueño: data-engineer.
import 'models.dart';

/// Acceso a los recordatorios. La UI y los avisos solo hablan con esta interfaz;
/// la base cifrada (drift + SQLite3 Multiple Ciphers) la implementa data-engineer.
abstract interface class ReminderRepository {
  /// Todos los no borrados, en cualquier estado, ordenados por [Reminder.due].
  Stream<List<Reminder>> watchAll();

  /// Solo los activos (no hechos, no archivados, no borrados), ordenados por [Reminder.due].
  Stream<List<Reminder>> watchActive();

  Future<Reminder?> byId(String id);

  /// Crea o actualiza. Pone `updatedAt` y `originDevice`. Devuelve lo guardado.
  Future<Reminder> save(Reminder reminder);

  /// Borrado lógico (marca `deleted` para que la sincronización no lo reviva).
  Future<void> delete(String id);

  /// Marca como hecho. Si se repite, crea el siguiente (p. ej. "Pagado" en una
  /// factura crea la del mes siguiente) y lo devuelve; si no, devuelve null.
  Future<Reminder?> complete(String id);

  /// Deshace [complete]: vuelve a activo y borra el siguiente que se creó, si existe.
  Future<void> undoComplete(String id, {String? createdNextId});

  Future<void> close();
}

/// Historial y stock de las medicinas (fase 5).
///
/// En una medicina, [ReminderRepository.complete] equivale a [takeDose] (avanza
/// `due` sin crear otro recordatorio y devuelve null) y `undoComplete` la
/// revierte.
abstract interface class MedicineRepository {
  /// Entradas no borradas (de [reminderId] o de todas), por hora y anotación.
  Stream<List<DoseEntry>> watchDoses({String? reminderId});

  /// Anota "Tomada". Sin [at], la toma pendiente (`pendingDoseSlot`); con [at]
  /// (la hora programada, p. ej. la del aviso o una "sin anotar"), esa. Si toca
  /// la toma pendiente o una posterior, adelanta `due` (o completa la medicina si
  /// no queda ninguna). Repetirla sobre una toma ya anotada igual no hace nada.
  /// Devuelve lo anotado, o null si no se anotó.
  Future<DoseEntry?> takeDose(String reminderId, {DateTime? at});

  /// Como [takeDose], pero "Saltear": no gasta stock.
  Future<DoseEntry?> skipDose(String reminderId, {DateTime? at});

  /// Borra una anotación o un movimiento de stock. Si la anotación adelantó
  /// `due` en las últimas 24 horas, lo devuelve a como estaba.
  Future<void> undoDose(String doseId);

  /// Suma [units] (> 0) al stock.
  Future<DoseEntry> addStock(String reminderId, int units);

  /// Deja el stock en [units] (>= 0) con un ajuste.
  Future<DoseEntry> setStock(String reminderId, int units);
}

/// Fotos de documentos (fase 5), siempre dentro de la base cifrada.
abstract interface class AttachmentRepository {
  /// Fotos no borradas (de [reminderId] o todas), de la más vieja a la más nueva.
  Stream<List<Attachment>> watchAttachments({String? reminderId});

  /// Guarda una foto ya reescalada y sin EXIF. Lanza [ArgumentError] si el
  /// recordatorio no existe, si está vacía o pasa de [kMaxPhotoBytes], si no es
  /// una imagen o si ya hay [kMaxPhotosPerReminder].
  Future<Attachment> addAttachment({
    required String reminderId,
    required List<int> bytes,
    String mime = 'image/jpeg',
  });

  /// Borrado lógico; el contenido se vacía y no se puede recuperar.
  Future<void> deleteAttachment(String id);
}

/// Un repositorio que además guarda varios recordatorios de una vez. Interfaz
/// aparte para no obligar a los dobles de prueba de [ReminderRepository].
abstract interface class BatchReminderRepository implements ReminderRepository {
  /// [ReminderRepository.save] de cada uno, en orden y en **una** transacción:
  /// si uno falla, no queda ninguno (y se relanza el error). Devuelve lo
  /// guardado; los avisos de [watchAll] llegan una sola vez, al final.
  Future<List<Reminder>> saveAll(List<Reminder> reminders);
}
