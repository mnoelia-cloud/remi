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
import '../domain/streak.dart';
import '../domain/suggestions.dart';
import 'documents/photo_source.dart';
import 'format.dart';
import 'home_request.dart';
import 'plan/photo_reader.dart';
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
    this.keepUnlocked,
    this.photos,
    this.documentPhotos,
    this.loadWeeklyReview,
    this.setWeeklyReview,
    this.lockCheck,
  }) : clock = clock ?? DateTime.now,
       scanner = scanner ?? scanQrWithCamera,
       files = files ?? const FilePickerBackupFiles();

  /// Dice si Remi ya se bloqueó (lo entrega lib/app). Hace falta porque en
  /// segundo plano no se dibujan cuadros y las pantallas siguen montadas.
  bool Function()? lockCheck;

  /// Bloqueado en este mismo instante, aunque nada se haya desmontado todavía.
  bool get isLocked => lockCheck?.call() ?? false;

  /// Pausa del bloqueo al abrir otra app (cámara, galería, archivos).
  KeepUnlocked? keepUnlocked;

  /// Lector de fotos del plan de pagos. Null = no se ofrece.
  PhotoReader? photos;

  /// Cámara, galería o archivo para las fotos de documentos. Null = no se
  /// pueden agregar.
  DocumentPhotoSource? documentPhotos;

  /// Interruptor "Revisión del domingo". Sin las dos, no se muestra.
  Future<bool> Function()? loadWeeklyReview;
  Future<void> Function(bool)? setWeeklyReview;

  bool get hasWeeklyReview => loadWeeklyReview != null && setWeeklyReview != null;

  /// Ejecuta [action] sin que Remi se bloquee por irse a segundo plano. La
  /// acción puede terminar con la pantalla ya desmontada.
  Future<T> unlocked<T>(Future<T> Function() action) {
    final keep = keepUnlocked;
    return keep == null ? action() : keep<T>(action);
  }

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

  /// Remi se bloqueó o el controlador se desmontó. Desde entonces las acciones
  /// no hacen nada y las pantallas, tras cada `await`, no deben navegar, mostrar
  /// avisos ni usar el repositorio (ya puede estar cerrado).
  bool get isDisposed => _disposed || isLocked;

  /// Todos los no borrados (activos y hechos), por vencimiento.
  List<Reminder> get all => _all;

  /// Ya llegó la primera lista del repositorio.
  bool get loaded => _loaded;

  /// No se pudieron leer los recordatorios (no se guarda el detalle del error).
  bool get failed => _failed;

  void start() {
    if (isDisposed) return;
    _startMoney();
    _startExtras();
    _startMedicines();
    _sub ??=repository.watchAll().listen(
      (items) {
        if (isDisposed) return;
        _all = List.unmodifiable(items.where((r) => !r.deleted));
        _loaded = true;
        _failed = false;
        _refreshStreak();
        notifyListeners();
      },
      onError: (Object _) {
        if (isDisposed) return;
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
        if (isDisposed) return;
        _people = List.unmodifiable(p);
        notifyListeners();
      }, onError: (Object _) {});
      _paymentsSub ??= m.watchPayments().listen((p) {
        if (isDisposed) return;
        _payments = List.unmodifiable(p);
        notifyListeners();
      }, onError: (Object _) {});
    }
    final s = settings;
    if (s != null && !_hideKnown) {
      void settle(bool hide) {
        // Si la persona ya tocó el ojito, su elección manda.
        if (isDisposed || _hideKnown) return;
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

  // ---- Medicinas y fotos (fase 5) ----

  List<DoseEntry> _doses = const [];
  StreamSubscription<List<DoseEntry>>? _dosesSub;

  MedicineRepository? get _medicines {
    final Object r = repository;
    return r is MedicineRepository ? r : null;
  }

  AttachmentRepository? get _attachments {
    final Object r = repository;
    return r is AttachmentRepository ? r : null;
  }

  /// Hay historial y stock de medicinas.
  bool get hasMedicines => _medicines != null;

  /// Hay dónde guardar fotos.
  bool get hasAttachments => _attachments != null;

  void _startMedicines() {
    _dosesSub ??= _medicines?.watchDoses().listen((d) {
      if (isDisposed) return;
      _doses = List.unmodifiable(d);
      notifyListeners();
    }, onError: (Object _) {});
  }

  /// Anotaciones y movimientos de stock de una medicina.
  List<DoseEntry> dosesFor(String reminderId) => [for (final d in _doses) if (d.reminderId == reminderId) d];

  Future<Reminder?> byId(String id) => isDisposed ? Future.value() : repository.byId(id);

  Future<DoseEntry?> takeDose(String id, {DateTime? at}) {
    final m = _medicines;
    return isDisposed || m == null ? Future.value() : m.takeDose(id, at: at);
  }

  Future<DoseEntry?> skipDose(String id, {DateTime? at}) {
    final m = _medicines;
    return isDisposed || m == null ? Future.value() : m.skipDose(id, at: at);
  }

  Future<void> undoDose(String doseId) {
    final m = _medicines;
    return isDisposed || m == null ? Future.value() : m.undoDose(doseId);
  }

  Future<DoseEntry?> addStock(String id, int units) async {
    final m = _medicines;
    return isDisposed || m == null ? null : await m.addStock(id, units);
  }

  Future<DoseEntry?> setStock(String id, int units) async {
    final m = _medicines;
    return isDisposed || m == null ? null : await m.setStock(id, units);
  }

  /// Fotos de un recordatorio; null si no hay dónde o si está bloqueado.
  Stream<List<Attachment>>? watchAttachments(String reminderId) =>
      isDisposed ? null : _attachments?.watchAttachments(reminderId: reminderId);

  Future<void> addAttachment(String reminderId, List<int> bytes) async {
    final a = _attachments;
    if (isDisposed || a == null) return;
    await a.addAttachment(reminderId: reminderId, bytes: bytes);
  }

  Future<void> deleteAttachment(String id) {
    final a = _attachments;
    return isDisposed || a == null ? Future.value() : a.deleteAttachment(id);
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
    if (isDisposed || (_hideKnown && hide == _hideAmounts)) return;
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
    return isDisposed || m == null ? Future.value() : m.addPayment(p);
  }

  Future<void> deletePayment(String id) {
    final m = money;
    return isDisposed || m == null ? Future.value() : m.deletePayment(id);
  }

  /// Crea o actualiza una persona. Tras [dispose] devuelve [p] sin guardar.
  Future<Person> savePerson(Person p) {
    final m = money;
    return isDisposed || m == null ? Future.value(p) : m.savePerson(p);
  }

  Future<void> deletePerson(String id) {
    final m = money;
    return isDisposed || m == null ? Future.value() : m.deletePerson(id);
  }

  // ---- Abrir un recordatorio desde su notificación ----

  /// Id que hay que abrir (se tocó su notificación). Las pantallas lo abren
  /// cuando ya está cargado y llaman a [takeOpenRequest].
  String? get pendingOpen => _pendingOpen;

  void requestOpen(String id) {
    if (isDisposed) return;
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
    if (isDisposed) return;
    _refreshStreak();
    notifyListeners();
  }

  // ---- Pedidos del widget y del aviso del domingo ----

  HomeRequest? _pendingRequest;

  /// Lo que hay que abrir; las pantallas lo toman cuando ya hay datos.
  HomeRequest? get pendingRequest => _pendingRequest;

  void requestHome(HomeRequest request) {
    if (isDisposed) return;
    _pendingRequest = request;
    notifyListeners();
  }

  HomeRequest? takeHomeRequest() {
    final r = _pendingRequest;
    _pendingRequest = null;
    return r;
  }

  // ---- Sugerencias y racha (de este dispositivo) ----

  final Set<String> _dismissed = {};

  /// Hasta leer las descartadas no se sugiere nada (no reaparecen un instante).
  late bool _dismissedReady = settings == null;

  /// Null hasta leer la guardada (o sin [settings]).
  StreakState? _streak;

  void _startExtras() {
    final s = settings;
    if (s == null) return;
    Future<String?>.sync(() => s.readSetting(kSettingDismissedSuggestions)).then(
      (text) {
        if (isDisposed) return;
        _dismissed.addAll(decodeDismissed(text));
        _dismissedReady = true;
        notifyListeners();
      },
      // Sin poder leerlas no se sugiere (ni se pisan).
      onError: (Object _) {},
    );
    Future<String?>.sync(() => s.readSetting(kSettingStreak)).then(
      (text) {
        if (isDisposed) return;
        _streak = StreakState.decode(text);
        _refreshStreak();
        notifyListeners();
      },
      // Sin poder leerla no se escribe: se perdería la mejor racha.
      onError: (Object _) {},
    );
  }

  /// Solo con los recordatorios ya cargados: con la lista vacía de antes de
  /// cargar empezaría una racha falsa.
  void _refreshStreak() {
    final previous = _streak;
    if (isDisposed || previous == null || !_loaded || _failed) return;
    final now = clock();
    final next = updateStreak(previous, hasOverdue: hasOverdue(_all, now), now: now);
    if (next == previous) return;
    _streak = next;
    unawaited(_write(kSettingStreak, next.encode()));
  }

  Future<void> _write(String key, String value) async {
    try {
      await settings?.writeSetting(key, value);
    } catch (_) {
      // Queda en memoria hasta cerrar Remi.
    }
  }

  /// Días de la racha (0 = cortada); null si todavía no se sabe.
  int? get streakLength {
    final s = _streak;
    return s == null || !_loaded || _failed ? null : streakDays(s, clock());
  }

  int get bestStreak => _streak?.best ?? 0;

  List<Suggestion> get suggestions => !_dismissedReady || !_loaded || _failed
      ? const []
      : suggestionsFor(_all, clock(), dismissed: _dismissed);

  /// "No, gracias": no vuelve.
  Future<void> dismissSuggestion(String key) => _setDismissed(() => _dismissed.add(key));

  Future<void> restoreSuggestion(String key) => _setDismissed(() => _dismissed.remove(key));

  Future<void> _setDismissed(bool Function() change) async {
    if (isDisposed || !change()) return;
    notifyListeners();
    await _write(kSettingDismissedSuggestions, encodeDismissed(_dismissed));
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

  // Bloqueado o desmontado, ninguna acción escribe: devuelven lo que
  // recibieron, o null, sin tocar el repositorio.

  /// Guarda [r]. Tras [dispose] no guarda y devuelve [r] tal cual.
  Future<Reminder> save(Reminder r) => isDisposed ? Future.value(r) : repository.save(r);

  /// Guarda todos o ninguno: en una transacción si el repositorio sabe; si no,
  /// de a uno y, si uno falla, borra los anteriores y relanza el error.
  Future<List<Reminder>> saveAll(List<Reminder> reminders) async {
    if (isDisposed) return const [];
    final repo = repository;
    if (repo is BatchReminderRepository) return repo.saveAll(reminders);
    final saved = <Reminder>[];
    try {
      for (final r in reminders) {
        if (isDisposed) break;
        saved.add(await repo.save(r));
      }
    } catch (_) {
      for (final r in saved) {
        if (isDisposed) break;
        try {
          await repo.delete(r.id);
        } catch (_) {}
      }
      rethrow;
    }
    return saved;
  }

  /// Marca como hecho; devuelve el siguiente si se repite (null tras [dispose]).
  Future<Reminder?> complete(Reminder r) => isDisposed ? Future.value() : repository.complete(r.id);

  Future<void> undoComplete(String id, {String? createdNextId}) =>
      isDisposed ? Future.value() : repository.undoComplete(id, createdNextId: createdNextId);

  Future<void> delete(Reminder r) => isDisposed ? Future.value() : repository.delete(r.id);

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
    _dosesSub?.cancel();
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
