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

/// Un repositorio que además guarda varios recordatorios de una vez. Interfaz
/// aparte para no obligar a los dobles de prueba de [ReminderRepository].
abstract interface class BatchReminderRepository implements ReminderRepository {
  /// [ReminderRepository.save] de cada uno, en orden y en **una** transacción:
  /// si uno falla, no queda ninguno (y se relanza el error). Devuelve lo
  /// guardado; los avisos de [watchAll] llegan una sola vez, al final.
  Future<List<Reminder>> saveAll(List<Reminder> reminders);
}
