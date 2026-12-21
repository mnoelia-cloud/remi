// Estado compartido de las pantallas: escucha los repositorios y expone las
// acciones. La UI solo habla con ReminderRepository, MoneyRepository y
// SettingsStore (nunca con la base).
import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/postpone.dart';
import '../domain/repository.dart';
import 'format.dart';
import 'sync/sync_controller.dart';
import 'sync/sync_io.dart';
import 'views.dart';

/// Abre un enlace en otra app (WhatsApp, SMS). Devuelve false si no se pudo.
/// Las pruebas pasan uno falso que no abre nada.
typedef UrlOpener = Future<bool> Function(Uri uri);

class RemiController extends ChangeNotifier {
  RemiController({
    required this.repository,
    DateTime Function()? clock,
    this.onLock,
    this.personName,
    this.money,
    this.settings,
    this.openUrl,
    this.sync,
    this.backup,
    QrScanner? scanner,
    BackupFiles? files,
  }) : clock = clock ?? DateTime.now,
       scanner = scanner ?? scanQrWithCamera,
       files = files ?? const FilePickerBackupFiles();

  /// Sincronización (fase 3). Null = Ajustes muestra un aviso.
  SyncController? sync;

  /// Respaldo (fase 3). Null = Ajustes muestra un aviso.
  BackupController? backup;

  /// Escáner de QR (el celular); por omisión, la cámara.
  QrScanner scanner;

  /// Guardar y abrir el `.remibak`; por omisión, `file_picker`.
  BackupFiles files;

  /// Nombre de una persona a partir de `Reminder.personId`, si no hay [money]
  /// (con [money] se busca entre las personas). Null o vacío = sin "Persona".
  String? Function(String personId)? personName;

  /// Personas y pagos (fase 2). Sin esto, Dinero muestra un aviso.
  final MoneyRepository? money;

  /// Preferencias de este dispositivo (el ojito).
  final SettingsStore? settings;

  /// Quién abre WhatsApp o SMS. Null = no se puede abrir nada (solo Copiar).
  UrlOpener? openUrl;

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
  StreamSubscription<List<Person>>? _peopleSub;
  StreamSubscription<List<Payment>>? _paymentsSub;
  List<Person> _people = const [];
  List<Payment> _payments = const [];
  /// Mientras no se lee la preferencia, los montos van ocultos (así nunca se
  /// ven un instante de más). Sin [settings], a la vista.
  late bool _hideAmounts = settings != null;

  /// Ya se sabe qué mostrar: llegó la lectura o la persona tocó el ojito.
  late bool _hideKnown = settings == null;
  String? _pendingOpen;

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
    _startMoney();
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

  void _startMoney() {
    final m = money;
    if (m != null) {
      _peopleSub ??= m.watchPeople().listen((p) {
        if (_disposed) return;
        _people = List.unmodifiable(p);
        notifyListeners();
      }, onError: (Object _) {});
      _paymentsSub ??= m.watchPayments().listen((p) {
        if (_disposed) return;
        _payments = List.unmodifiable(p);
        notifyListeners();
      }, onError: (Object _) {});
    }
    final s = settings;
    if (s != null && !_hideKnown) {
      void settle(bool hide) {
        // Si la persona ya tocó el ojito, su elección manda.
        if (_disposed || _hideKnown) return;
        _hideKnown = true;
        if (hide == _hideAmounts) return;
        _hideAmounts = hide;
        notifyListeners();
      }

      Future<String?>.sync(() => s.readSetting(kSettingHideAmounts)).then(
        (v) => settle(v == 'si'),
        // Si no se pudo leer, a la vista (el valor por defecto).
        onError: (Object _) => settle(false),
      );
    }
  }

  // ---- Dinero (fase 2) ----

  /// Hay personas y pagos (si no, Dinero muestra un aviso).
  bool get hasMoney => money != null;

  /// Personas no borradas, por nombre.
  List<Person> get people => _people;

  /// Pagos no borrados de todas las deudas.
  List<Payment> get payments => _payments;

  /// Pagos de una deuda, del más viejo al más nuevo.
  List<Payment> paymentsFor(String reminderId) =>
      [for (final p in _payments) if (p.reminderId == reminderId) p]..sort((a, b) => a.date.compareTo(b.date));

  Person? personById(String? id) {
    if (id == null) return null;
    for (final p in _people) {
      if (p.id == id) return p;
    }
    return null;
  }

  /// Nombre para la fila "Persona" (null si no tiene o no se encuentra).
  String? personNameFor(String? id) {
    if (id == null) return null;
    final name = (money != null ? personById(id)?.name : personName?.call(id))?.trim();
    return name == null || name.isEmpty ? null : name;
  }

  /// Totales por moneda y por persona, y facturas del mes.
  MoneySummary moneySummary() => summarizeMoney(_all, _payments, clock());

  /// Monto de la fila y el detalle: el saldo de una deuda, o el de la factura.
  int? amountFor(Reminder r) => displayAmount(r, _payments);

  /// Ojito cerrado: los montos se ven "••••".
  bool get hideAmounts => _hideAmounts;

  /// Abre o cierra el ojito y lo recuerda en este dispositivo.
  Future<void> setHideAmounts(bool hide) async {
    if (_disposed || (_hideKnown && hide == _hideAmounts)) return;
    _hideKnown = true;
    _hideAmounts = hide;
    notifyListeners();
    try {
      await settings?.writeSetting(kSettingHideAmounts, hide ? 'si' : 'no');
    } catch (_) {
      // Si no se pudo guardar, igual queda así hasta cerrar Remi.
    }
  }

  /// Texto de un monto respetando el ojito.
  String moneyLabel(int cents, String currency) => _hideAmounts ? kHiddenAmount : formatMoney(cents, currency: currency);

  /// Registra un pago (null tras [dispose]).
  Future<PaymentResult?> addPayment(Payment p) {
    final m = money;
    return _disposed || m == null ? Future.value() : m.addPayment(p);
  }

  Future<void> deletePayment(String id) {
    final m = money;
    return _disposed || m == null ? Future.value() : m.deletePayment(id);
  }

  /// Crea o actualiza una persona. Tras [dispose] devuelve [p] sin guardar.
  Future<Person> savePerson(Person p) {
    final m = money;
    return _disposed || m == null ? Future.value(p) : m.savePerson(p);
  }

  Future<void> deletePerson(String id) {
    final m = money;
    return _disposed || m == null ? Future.value() : m.deletePerson(id);
  }

  // ---- Abrir un recordatorio desde su notificación ----

  /// Id que hay que abrir (se tocó su notificación). Las pantallas lo abren
  /// cuando ya está cargado y llaman a [takeOpenRequest].
  String? get pendingOpen => _pendingOpen;

  void requestOpen(String id) {
    if (_disposed) return;
    _pendingOpen = id;
    notifyListeners();
  }

  /// Devuelve el recordatorio pedido si ya está, y olvida el pedido.
  Reminder? takeOpenRequest() {
    final r = find(_pendingOpen);
    if (r != null) _pendingOpen = null;
    return r;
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
    _peopleSub?.cancel();
    _paymentsSub?.cancel();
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

  /// Como [of], pero null si no hay RemiScope arriba (piezas sueltas).
  static RemiController? maybeOf(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RemiScope>()?.notifier;

  /// Sin suscribirse a los cambios (para usar en acciones).
  static RemiController read(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<RemiScope>();
    assert(scope != null, 'Falta RemiScope arriba de este widget');
    return scope!.notifier!;
  }
}

final Random _random = Random.secure();

/// Id nuevo al azar (formato UUID v4) para algo creado en la UI.
String newReminderId() {
  final b = List<int>.generate(16, (_) => _random.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final hex = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
      '${hex.substring(16, 20)}-${hex.substring(20)}';
}
