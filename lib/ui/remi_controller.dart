// Estado compartido de las pantallas: escucha el repositorio y expone las
// acciones. La UI solo habla con ReminderRepository (nunca con la base).
import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/postpone.dart';
import '../domain/repository.dart';
import 'views.dart';

class RemiController extends ChangeNotifier {
  RemiController({required this.repository, DateTime Function()? clock, this.onLock, this.personName})
    : clock = clock ?? DateTime.now;

  /// Nombre de una persona a partir de `Reminder.personId` (lo da quien tenga
  /// las personas, desde la fase 2). Null o sin nombre = no se muestra "Persona".
  String? Function(String personId)? personName;

  final ReminderRepository repository;

  /// Hora actual (en las pruebas, una fija). Se puede cambiar sin recrear el controlador.
  DateTime Function() clock;

  /// Bloquear ahora (lo entrega LockGate). Null = sin botón de candado.
  VoidCallback? onLock;

  List<Reminder> _all = const [];
  bool _loaded = false;
  bool _failed = false;
  bool _disposed = false;
  StreamSubscription<List<Reminder>>? _sub;

  /// Ya se desmontó (por ejemplo, al bloquear). Desde entonces las acciones no
  /// hacen nada y no lanzan errores, y las pantallas no deben mostrar avisos.
  bool get isDisposed => _disposed;

  /// Todos los no borrados (activos y hechos), por vencimiento.
  List<Reminder> get all => _all;

  /// Ya llegó la primera lista del repositorio.
  bool get loaded => _loaded;

  /// No se pudieron leer los recordatorios (no se guarda el detalle del error).
  bool get failed => _failed;

  void start() {
    if (_disposed) return;
    _sub ??= repository.watchAll().listen(
      (items) {
        if (_disposed) return;
        _all = List.unmodifiable(items.where((r) => !r.deleted));
        _loaded = true;
        _failed = false;
        notifyListeners();
      },
      onError: (Object _) {
        if (_disposed) return;
        _failed = true;
        _loaded = true;
        notifyListeners();
      },
    );
  }

  /// Avisa a las pantallas para que recalculen las fechas relativas.
  void tick() {
    if (!_disposed) notifyListeners();
  }

  Reminder? find(String? id) {
    if (id == null) return null;
    for (final r in _all) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Listas para elegir: las de siempre y las que ya existen en los datos.
  List<String> get listNames => [for (final l in listsFor(_all)) l.name];

  // Después de dispose (al bloquear) ninguna acción escribe: devuelven lo que
  // recibieron, o null, sin tocar el repositorio.

  /// Guarda [r]. Tras [dispose] no guarda y devuelve [r] tal cual.
  Future<Reminder> save(Reminder r) => _disposed ? Future.value(r) : repository.save(r);

  /// Marca como hecho; devuelve el siguiente si se repite (null tras [dispose]).
  Future<Reminder?> complete(Reminder r) => _disposed ? Future.value() : repository.complete(r.id);

  Future<void> undoComplete(String id, {String? createdNextId}) =>
      _disposed ? Future.value() : repository.undoComplete(id, createdNextId: createdNextId);

  Future<void> delete(Reminder r) => _disposed ? Future.value() : repository.delete(r.id);

  /// Deshace un borrado: vuelve a guardar el recordatorio como estaba.
  Future<Reminder> restore(Reminder r) => save(r.copyWith(deleted: false));

  /// Pospone solo esta repetición a [to] (con hora). Si se repite, el dominio
  /// guarda el ancla y la serie no se mueve. Para deshacer, guarda el original
  /// con [save] tal como estaba (con su ancla, si tenía).
  Future<Reminder> postpone(Reminder r, DateTime to) => save(postponeOccurrence(r, to));

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _sub = null;
    super.dispose();
  }
}

/// Da acceso al [RemiController] a los widgets de abajo.
class RemiScope extends InheritedNotifier<RemiController> {
  const RemiScope({super.key, required RemiController controller, required super.child})
    : super(notifier: controller);

  static RemiController of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<RemiScope>();
    assert(scope != null, 'Falta RemiScope arriba de este widget');
    return scope!.notifier!;
  }

  /// Sin suscribirse a los cambios (para usar en acciones).
  static RemiController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<RemiScope>();
    assert(scope != null, 'Falta RemiScope arriba de este widget');
    return scope!.notifier!;
  }
}

final Random _random = Random.secure();

/// Id nuevo al azar (formato UUID v4) para un recordatorio creado en la UI.
String newReminderId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}
