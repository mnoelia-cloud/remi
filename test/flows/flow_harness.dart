// Arnés de las pruebas de punta a punta (dueño: qa-tester).
//
// Monta RemiApp completo, como lo usa la persona, pero con dobles: seguridad
// con almacenamiento en memoria y Argon2id rápido, avisos con una plataforma
// falsa, bandeja y ventana falsas, y una "base" en memoria que sobrevive a
// bloquear (o una base cifrada real en una carpeta temporal).
//
// Nunca toca datos reales de esta PC: nada de almacenamiento seguro real,
// schtasks, registro ni la carpeta de soporte de la app.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:remi/app/remi_app.dart';
import 'package:remi/data/data.dart';
import 'package:remi/data/sync_store.dart';
import 'package:remi/domain/models.dart';
import 'package:remi/domain/money.dart';
import 'package:remi/domain/repository.dart';
import 'package:remi/notify/notification_plan.dart' show Notice;
import 'package:remi/notify/notify.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/security_service.dart';
import 'package:remi/security/testing.dart';
import 'package:remi/security/ui/pin_entry.dart';
import 'package:remi/ui/mobile/mobile_home.dart' show RemiTabBar;
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/widgets/reminder_detail.dart' show ReminderDetailView;
import 'package:remi/ui/widgets/reminder_row.dart' show CheckButton;

import '../notify/fakes.dart';

export '../notify/fakes.dart'
    show
        FakeNotificationPlatform,
        FakeStartupPort,
        FakeTrayPort,
        FakeWidgetPort,
        FakeWindowPort,
        initTimeZones;

/// PIN de prueba (no es fácil de adivinar, así que la política lo acepta).
const String testPin = '482913';
const String otherPin = '739164';
const String wrongPin = '111112';

const Size pcSize = Size(1400, 900);
const Size phoneSize = Size(412, 915);

/// Reloj que sigue la hora real con un desplazamiento que la prueba puede
/// cambiar (para "saltar" a las 00:00 sin esperar).
class ShiftClock {
  Duration offset = Duration.zero;

  DateTime call() => DateTime.now().add(offset);

  void jumpTo(DateTime wall) => offset = wall.difference(DateTime.now());
}

/// Hoy a las 00:00 (hora real de la PC que corre la prueba).
DateTime today() {
  final n = DateTime.now();
  return DateTime(n.year, n.month, n.day);
}

/// Un día relativo a hoy, con hora opcional.
DateTime day(int offset, [int hour = 0, int minute = 0]) {
  final t = today();
  return DateTime(t.year, t.month, t.day + offset, hour, minute);
}

Reminder item(
  String id,
  String title, {
  required DateTime due,
  ReminderType type = ReminderType.tarea,
  bool allDay = false,
  RepeatRule repeat = RepeatRule.none,
  int? amountCents,
  String currency = 'ARS',
  String? personId,
  ReminderStatus status = ReminderStatus.activo,
  String list = 'Personal',
  String notes = '',
}) =>
    Reminder(
      id: id,
      type: type,
      title: title,
      due: due,
      allDay: allDay,
      repeat: repeat,
      amountCents: amountCents,
      currency: currency,
      personId: personId,
      status: status,
      listName: list,
      notes: notes,
      updatedAt: DateTime.utc(2026, 1, 1),
    );

Person person(String id, String name, {String phone = '', String notes = ''}) =>
    Person(id: id, name: name, phone: phone, notes: notes);

Payment payment(String id, String reminderId, int amountCents, DateTime date, {String note = ''}) =>
    Payment(id: id, reminderId: reminderId, amountCents: amountCents, date: date, note: note);

// ---------------------------------------------------------------------------
// "Base" en memoria que sobrevive a bloquear
// ---------------------------------------------------------------------------

/// Hace de base cifrada: solo se abre con la clave que entregó LockGate la
/// primera vez, y cada desbloqueo recibe una sesión nueva que deja de
/// funcionar al cerrarse (bloquear), como una base cerrada.
class MemoryVault {
  MemoryVault({
    Iterable<Reminder> initial = const [],
    Iterable<Person> people = const [],
    Iterable<Payment> payments = const [],
    DateTime Function()? clock,
  }) : store = InMemoryReminderRepository(
          deviceId: 'pc-prueba',
          clock: clock,
          initial: initial,
          people: people,
          payments: payments,
        );

  /// Los datos "en disco". Las pruebas los leen directo para comprobar qué
  /// quedó guardado sin pasar por la app.
  final InMemoryReminderRepository store;

  final List<VaultSession> sessions = [];
  /// Copias de las claves recibidas (para comparar entre aperturas).
  final List<List<int>> keysUsed = [];

  /// Las claves tal como las entregó RemiApp (la misma lista, sin copiar).
  final List<List<int>> keysGiven = [];
  List<int>? _key;

  /// Sesión abierta ahora (null si Remi está bloqueado).
  VaultSession? get openSession {
    for (final s in sessions.reversed) {
      if (!s.closed) return s;
    }
    return null;
  }

  bool get isOpen => openSession != null;

  /// La "base" quedó de una llave anterior: ninguna llave nueva la abre.
  void lockToForeignKey() => _key = List<int>.filled(32, 7);

  /// Como apartar la base: la próxima llave crea una nueva.
  void forgetKey() => _key = null;

  /// Lo que se pasa como `openRepository` a RemiApp.
  Future<ReminderRepository> open(List<int> key) async {
    keysGiven.add(key);
    keysUsed.add(List.of(key));
    if (key.length != 32) throw ArgumentError('La clave debe tener 32 bytes.');
    final known = _key;
    if (known == null) {
      _key = List.of(key);
    } else if (!_sameBytes(known, key)) {
      throw const WrongDatabaseKeyException();
    }
    final s = VaultSession(store);
    sessions.add(s);
    return s;
  }

  Future<Reminder?> read(String id) async {
    final all = await store.allIncludingDeleted();
    for (final r in all) {
      if (r.id == id) return r;
    }
    return null;
  }

  Future<List<Reminder>> all() => store.allIncludingDeleted();

  /// Personas y pagos "en disco", con los borrados.
  Future<List<Person>> people() => store.allPeopleIncludingDeleted();
  Future<List<Payment>> payments() => store.allPaymentsIncludingDeleted();

  /// Pagos no borrados de una deuda.
  Future<List<Payment>> livePaymentsOf(String reminderId) async =>
      [for (final p in await payments()) if (p.reminderId == reminderId && !p.deleted) p];
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Una apertura de la base. Cuenta quién la escucha y falla si se usa
/// después de cerrarla. Es un [RemiStore] completo (recordatorios, personas,
/// pagos y preferencias), como el repositorio real que abre RemiApp.
class VaultSession implements RemiStore {
  VaultSession(this._store);

  final InMemoryReminderRepository _store;
  bool closed = false;
  int activeListeners = 0;
  final List<String> calls = [];

  void _check(String what) {
    calls.add(what);
    if (closed) throw StateError('La base está cerrada ($what).');
  }

  Stream<List<T>> _track<T>(Stream<List<T>> Function() source) {
    if (closed) return Stream.error(StateError('La base está cerrada.'));
    return Stream<List<T>>.multi((c) {
      activeListeners++;
      var counted = true;
      void uncount() {
        if (counted) {
          counted = false;
          activeListeners--;
        }
      }

      final sub = source().listen(c.add, onError: c.addError, onDone: () {
        uncount();
        c.close();
      });
      c.onCancel = () {
        uncount();
        return sub.cancel();
      };
    });
  }

  @override
  Stream<List<Reminder>> watchAll() => _track(_store.watchAll);

  @override
  Stream<List<Reminder>> watchActive() => _track(_store.watchActive);

  @override
  Future<Reminder?> byId(String id) async {
    _check('byId');
    return _store.byId(id);
  }

  @override
  Future<Reminder> save(Reminder reminder) async {
    _check('save');
    return _store.save(reminder);
  }

  @override
  Future<void> delete(String id) async {
    _check('delete');
    return _store.delete(id);
  }

  @override
  Future<Reminder?> complete(String id) async {
    _check('complete:$id');
    return _store.complete(id);
  }

  @override
  Future<void> undoComplete(String id, {String? createdNextId}) async {
    _check('undoComplete:$id');
    return _store.undoComplete(id, createdNextId: createdNextId);
  }

  @override
  Future<List<Reminder>> allIncludingDeleted() async {
    _check('allIncludingDeleted');
    return _store.allIncludingDeleted();
  }

  // ---- Personas y pagos ----

  @override
  Stream<List<Person>> watchPeople() => _track(_store.watchPeople);

  @override
  Future<Person?> personById(String id) async {
    _check('personById');
    return _store.personById(id);
  }

  @override
  Future<Person> savePerson(Person person) async {
    _check('savePerson');
    return _store.savePerson(person);
  }

  @override
  Future<void> deletePerson(String id) async {
    _check('deletePerson:$id');
    return _store.deletePerson(id);
  }

  @override
  Future<List<Person>> allPeopleIncludingDeleted() async {
    _check('allPeopleIncludingDeleted');
    return _store.allPeopleIncludingDeleted();
  }

  @override
  Stream<List<Payment>> watchPayments({String? reminderId}) =>
      _track(() => _store.watchPayments(reminderId: reminderId));

  @override
  Future<PaymentResult> addPayment(Payment payment) async {
    _check('addPayment:${payment.reminderId}:${payment.amountCents}');
    return _store.addPayment(payment);
  }

  @override
  Future<void> deletePayment(String id) async {
    _check('deletePayment');
    return _store.deletePayment(id);
  }

  @override
  Future<List<Payment>> allPaymentsIncludingDeleted() async {
    _check('allPaymentsIncludingDeleted');
    return _store.allPaymentsIncludingDeleted();
  }

  // ---- Preferencias de este dispositivo ----

  @override
  Future<String?> readSetting(String key) async {
    _check('readSetting:$key');
    return _store.readSetting(key);
  }

  @override
  Future<void> writeSetting(String key, String value) async {
    _check('writeSetting:$key=$value');
    return _store.writeSetting(key, value);
  }

  @override
  Future<Map<String, int>> versionVector() async {
    _check('versionVector');
    return _store.versionVector();
  }

  @override
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector) async {
    _check('rowsNewerThan');
    return _store.rowsNewerThan(vector);
  }

  @override
  Future<SyncApplyResult> applyRows(List<SyncRow> rows) async {
    _check('applyRows');
    return _store.applyRows(rows);
  }

  @override
  Future<List<SyncRow>> exportAll() async {
    _check('exportAll');
    return _store.exportAll();
  }

  // ---- Medicinas y fotos (fase 5) ----

  @override
  Stream<List<DoseEntry>> watchDoses({String? reminderId}) =>
      _track(() => _store.watchDoses(reminderId: reminderId));

  @override
  Future<DoseEntry?> takeDose(String reminderId, {DateTime? at}) async {
    _check('takeDose:$reminderId');
    return _store.takeDose(reminderId, at: at);
  }

  @override
  Future<DoseEntry?> skipDose(String reminderId, {DateTime? at}) async {
    _check('skipDose:$reminderId');
    return _store.skipDose(reminderId, at: at);
  }

  @override
  Future<void> undoDose(String doseId) async {
    _check('undoDose');
    return _store.undoDose(doseId);
  }

  @override
  Future<DoseEntry> addStock(String reminderId, int units) async {
    _check('addStock:$reminderId:$units');
    return _store.addStock(reminderId, units);
  }

  @override
  Future<DoseEntry> setStock(String reminderId, int units) async {
    _check('setStock:$reminderId:$units');
    return _store.setStock(reminderId, units);
  }

  @override
  Stream<List<Attachment>> watchAttachments({String? reminderId}) =>
      _track(() => _store.watchAttachments(reminderId: reminderId));

  @override
  Future<Attachment> addAttachment({
    required String reminderId,
    required List<int> bytes,
    String mime = 'image/jpeg',
  }) async {
    _check('addAttachment:$reminderId');
    return _store.addAttachment(reminderId: reminderId, bytes: bytes, mime: mime);
  }

  @override
  Future<void> deleteAttachment(String id) async {
    _check('deleteAttachment');
    return _store.deleteAttachment(id);
  }

  @override
  Future<List<SyncRow>> rowsWithoutPhotos() async {
    _check('rowsWithoutPhotos');
    return _store.rowsWithoutPhotos();
  }

  @override
  Future<List<String>> photoIds() async {
    _check('photoIds');
    return _store.photoIds();
  }

  @override
  Future<List<SyncRow>> photoRows(Iterable<String> ids) async {
    _check('photoRows');
    return _store.photoRows(ids);
  }

  @override
  Future<void> close() async {
    calls.add('close');
    closed = true;
  }
}

// ---------------------------------------------------------------------------
// Todo lo que necesita RemiApp
// ---------------------------------------------------------------------------

class Harness {
  Harness({
    this.platform = SecurityPlatform.windows,
    FakeBiometrics? biometrics,
    Iterable<Reminder> initial = const [],
    Iterable<Person> people = const [],
    Iterable<Payment> payments = const [],
    MemorySecureStore? secureStore,
    MemoryBackupStore? backup,
    MemoryKeyValueStore? notifyStore,
    MemoryVault? vault,
    FakeClock? securityClock,
    ShiftClock? clock,
    this.widgetPort,
    this.weeklyReview = false,
  })  : biometrics = biometrics ?? FakeBiometrics(available: false),
        secureStore = secureStore ?? MemorySecureStore(),
        backup = backup ?? MemoryBackupStore(),
        notifyStore = notifyStore ?? MemoryKeyValueStore(),
        vault = vault ?? MemoryVault(initial: initial, people: people, payments: payments),
        securityClock = securityClock ?? FakeClock(),
        clock = clock ?? ShiftClock();

  final SecurityPlatform platform;
  final FakeBiometrics biometrics;

  /// Widget de Android falso (null = sin widget, como en la PC).
  final FakeWidgetPort? widgetPort;

  /// Programar la "Revisión del domingo", como el servicio real.
  final bool weeklyReview;

  /// Almacenamiento seguro de la seguridad (DPAPI / Keystore de mentira).
  final MemorySecureStore secureStore;
  final MemoryBackupStore backup;

  /// Almacenamiento seguro de los avisos (registro, resumen, acciones).
  final MemoryKeyValueStore notifyStore;
  final MemoryVault vault;

  /// Reloj de la seguridad (esperas tras fallos).
  final FakeClock securityClock;

  /// Reloj de los avisos y de la bandeja (hora real + desplazamiento).
  final ShiftClock clock;

  late final FakeNotificationPlatform notifyPlatform =
      FakeNotificationPlatform(clock: clock.call);

  late SecurityService security = newSecurity();

  late final NotificationService notifications = NotificationService(
    platform: notifyPlatform,
    store: notifyStore,
    clock: clock.call,
    listenToBackground: false,
    scheduleWeeklyReview: weeklyReview,
    widget: widgetPort,
  );

  FakeWindowPort? window;
  FakeTrayPort? tray;
  FakeStartupPort? startup;
  DesktopShell? shell;

  /// Servicio nuevo sobre el mismo almacenamiento (como reabrir la app).
  SecurityService newSecurity() => testSecurityService(
        platform: platform,
        store: secureStore,
        backup: backup,
        biometrics: biometrics,
        clock: securityClock.call,
      );

  /// Bandeja, ventana e inicio con Windows falsos (sin tarea programada).
  DesktopShell makeShell() {
    window = FakeWindowPort();
    tray = FakeTrayPort();
    startup = FakeStartupPort();
    return shell = DesktopShell(
      notifications: notifications,
      window: window!,
      tray: tray!,
      startup: startup!,
      store: notifyStore,
      clock: clock.call,
      tickEvery: const Duration(hours: 12),
    );
  }

  /// Veces que RemiApp pidió apartar la base. El falso no toca ningún archivo
  /// (el real renombraría la base de la carpeta de soporte de esta PC).
  int setAsideCalls = 0;

  Future<String?> fakeSetAside() async {
    setAsideCalls++;
    return null;
  }

  /// Avisos que hay programados para [reminderId].
  List<Notice> scheduledFor(String reminderId) => [
        for (final n in notifyPlatform.scheduled.values)
          if (n.reminderId == reminderId) n,
      ];
}

/// Muestra RemiApp completo.
Future<void> pumpApp(
  WidgetTester tester,
  Harness h, {
  Size size = pcSize,
  OpenRepository? openRepository,
  SetAsideDatabase? setAsideDatabase,
  Duration? autoLockAfter = const Duration(minutes: 5),
  bool withShell = false,
  DateTime Function()? appClock,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await h.notifications.init();
  await tester.pumpWidget(RemiApp(
    notifications: h.notifications,
    security: h.security,
    shell: withShell ? h.shell : null,
    openRepository: openRepository ?? h.vault.open,
    // Nunca el real: renombraría la base de esta PC.
    setAsideDatabase: setAsideDatabase ?? h.fakeSetAside,
    autoLockAfter: autoLockAfter,
    clock: appClock,
  ));
  await settle(tester);
}

/// Deja correr cuadros sin esperar a que todo quede quieto (hay indicadores
/// de progreso que giran para siempre).
Future<void> settle(WidgetTester tester, {int frames = 25}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// La base real trabaja en otro isolate: hay que dejar correr el tiempo de
/// verdad entre cuadro y cuadro.
Future<void> pumpRealIo(WidgetTester tester, {int rounds = 6}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// Espera (con E/S real) hasta que aparezca [f].
Future<void> pumpUntilFound(WidgetTester tester, Finder f, {int maxRounds = 1200}) async {
  for (var i = 0; i < maxRounds; i++) {
    if (f.evaluate().isNotEmpty) return;
    await pumpRealIo(tester, rounds: 1);
  }
  throw TestFailure('No apareció a tiempo: $f');
}

/// Espera (con E/S real) hasta que [condition] sea cierta.
Future<void> pumpUntil(WidgetTester tester, bool Function() condition,
    {int maxRounds = 1200, String what = 'la condición'}) async {
  for (var i = 0; i < maxRounds; i++) {
    if (condition()) return;
    await pumpRealIo(tester, rounds: 1);
  }
  throw TestFailure('No se cumplió a tiempo: $what');
}

/// Espera [future] (creado en la zona de la prueba) dejando correr cuadros y
/// temporizadores falsos, sin `runAsync`. Para la base drift en memoria, que
/// trabaja en este mismo isolate: mezclar `runAsync` con cuadros falsos puede
/// trabarla (una operación espera a otra que solo avanza al hacer pump).
///
/// Con [realIo] deja correr también el tiempo real entre cuadros (para la base
/// cifrada real, que trabaja en otro isolate).
Future<T> pumpFuture<T>(WidgetTester tester, Future<T> future, {int maxFrames = 1500, bool realIo = false}) async {
  late T value;
  Object? error;
  StackTrace? stack;
  var done = false;
  future.then((v) {
    value = v;
    done = true;
  }, onError: (Object e, StackTrace s) {
    error = e;
    stack = s;
    done = true;
  });
  for (var i = 0; i < maxFrames && !done; i++) {
    if (realIo) {
      await pumpRealIo(tester, rounds: 1);
    } else {
      await tester.pump(const Duration(milliseconds: 10));
    }
  }
  if (!done) throw TestFailure('No terminó a tiempo.');
  if (error != null) Error.throwWithStackTrace(error!, stack!);
  return value;
}

Future<void> typePin(WidgetTester tester, String pin) async {
  for (final d in pin.split('')) {
    await tester.tap(find.widgetWithText(PadKey, d));
    await tester.pump();
  }
}

Future<void> tapText(WidgetTester tester, String text, {bool real = false}) async {
  final f = find.text(text);
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  if (real) {
    await pumpRealIo(tester);
  } else {
    await settle(tester);
  }
}

/// Lee el código de recuperación de la pantalla (grupos de 4).
String shownRecoveryCode(WidgetTester tester) => tester
    .widgetList<Text>(find.byType(Text))
    .map((t) => t.data ?? '')
    .where((s) => RegExp(r'^[0-9A-Z]{4}$').hasMatch(s))
    .join('-');

/// Primera vez, con la interfaz: crea el PIN, lo repite, anota y confirma el
/// código. Devuelve el código mostrado.
Future<String> firstRunThroughUi(WidgetTester tester, {String pin = testPin, bool real = false}) async {
  expect(find.text('Crea tu PIN'), findsOneWidget);
  await typePin(tester, pin);
  await tapText(tester, 'Siguiente');
  expect(find.text('Repite tu PIN'), findsOneWidget);
  await typePin(tester, pin);
  await tapText(tester, 'Siguiente');
  expect(find.text('Tu código de recuperación'), findsOneWidget);
  final code = shownRecoveryCode(tester);
  expect(code, hasLength(29), reason: 'seis grupos de cuatro: $code');
  await tapText(tester, 'Ya lo anoté');
  expect(find.text('Confirma tu código'), findsOneWidget);
  await tester.enterText(find.byKey(const ValueKey('codigo')), code);
  await tapText(tester, 'Confirmar', real: real);
  if (real) {
    await pumpUntilFound(tester, find.byType(RemiHome));
  } else {
    await settle(tester);
  }
  return code;
}

/// En la pantalla de bloqueo: escribe el PIN y toca "Entrar".
Future<void> unlockWithPin(WidgetTester tester, {String pin = testPin, bool real = false}) async {
  expect(find.text('Remi está bloqueado'), findsOneWidget);
  await typePin(tester, pin);
  await tapText(tester, 'Entrar', real: real);
  if (real) {
    await pumpUntilFound(tester, find.byType(RemiHome));
  } else {
    await settle(tester);
  }
}

/// El candado de la barra de arriba (PC) o "Bloquear ahora" (celular).
Future<void> lockWithButton(WidgetTester tester, {bool real = false}) async {
  await tester.tap(find.byTooltip('Bloquear Remi').first);
  if (real) {
    await pumpRealIo(tester);
  } else {
    await settle(tester);
  }
  expect(find.text('Remi está bloqueado'), findsOneWidget);
}

bool get isUnlocked => find.byType(RemiHome).evaluate().isNotEmpty;

/// El círculo de "hecho" de una fila (se busca el widget, no la etiqueta de
/// accesibilidad: ver la falla de semántica en reminders_flow_test.dart).
Finder checkButtonOf(String title, {bool done = false}) => find.byWidgetPredicate(
      (w) => w is CheckButton && w.label == '${done ? 'Volver a pendiente' : 'Marcar como hecho'}: $title',
    );

Future<void> tapCheckButton(WidgetTester tester, String title) async {
  final f = checkButtonOf(title).first;
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester);
}

/// Deja que el SnackBar anterior se vaya y entre el nuevo (varios cuadros).
Future<void> waitSnack(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

const _lifecycleOrder = [
  AppLifecycleState.resumed,
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];

/// Recorre el ciclo de vida paso a paso, como lo hace el sistema.
void moveLifecycle(WidgetTester tester, AppLifecycleState target) {
  var i = _lifecycleOrder.indexOf(tester.binding.lifecycleState ?? AppLifecycleState.resumed);
  if (i < 0) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    i = 0;
  }
  final j = _lifecycleOrder.indexOf(target);
  while (i != j) {
    i += i < j ? 1 : -1;
    tester.binding.handleAppLifecycleStateChanged(_lifecycleOrder[i]);
  }
}

/// Desmonta la app (como cerrarla) para poder montar otra "ejecución".
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settle(tester, frames: 3);
}

// ---------------------------------------------------------------------------
// Fase 2 (Dinero)
// ---------------------------------------------------------------------------

/// Dentro del detalle (panel de la PC o página del celular).
Finder inDetail(Finder f) => find.descendant(of: find.byType(ReminderDetailView), matching: f);

/// Dentro del último cuadro de alerta (pago, persona, confirmación).
Finder inAlert(Finder f) => find.descendant(of: find.byType(AlertDialog).last, matching: f);

/// Campo de texto por su etiqueta.
Finder field(String label) => find.widgetWithText(TextField, label);

/// Lleva a la vista y toca el primero que encuentre [f]. Antes deja terminar
/// el desplazamiento que empieza al escribir en un campo (si no, el toque cae
/// donde estaba el botón un cuadro antes).
Future<void> tapFinder(WidgetTester tester, Finder f, {bool real = false}) async {
  await settle(tester, frames: 10);
  await tester.ensureVisible(f.first);
  await settle(tester, frames: 5);
  await tester.tap(f.first);
  if (real) {
    await pumpRealIo(tester);
  } else {
    await settle(tester);
  }
}

/// Pestaña de abajo del celular ("Hoy", "Dinero", "Ajustes"…).
Future<void> phoneTab(WidgetTester tester, String label, {bool real = false}) =>
    tapFinder(tester, find.descendant(of: find.byType(RemiTabBar), matching: find.text(label)), real: real);

/// Renglones de la pantalla que muestran un monto (tienen "$").
List<String> moneyOnScreen(WidgetTester tester) => [
      for (final line in allVisibleText(tester).split('\n'))
        if (line.contains(r'$')) line,
    ];

/// Montos con cifras ("$ 200", "US$ 30"); no cuenta el símbolo solo, como el
/// "$ " delante del campo de monto que se está escribiendo.
List<String> amountsOnScreen(WidgetTester tester) => [
      for (final line in allVisibleText(tester).split('\n'))
        if (RegExp(r'\$\s*\d').hasMatch(line)) line,
    ];

/// Desbloquea con el PIN mirando cada cuadro, hasta que aparece [ready] y un
/// rato más. Devuelve los renglones con "$" que se vieron en algún cuadro
/// (con el ojito cerrado debe quedar vacío: ni un parpadeo de montos).
Future<List<String>> unlockWatchingMoney(WidgetTester tester, Finder ready, {bool real = false}) async {
  expect(find.text('Remi está bloqueado'), findsOneWidget);
  final seen = <String>{};
  await typePin(tester, testPin);
  await tester.tap(find.text('Entrar'));
  var after = -1;
  for (var i = 0; i < 400 && after < 30; i++) {
    if (real) await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
    await tester.pump(const Duration(milliseconds: 16));
    seen.addAll(moneyOnScreen(tester));
    if (after >= 0) {
      after++;
    } else if (ready.evaluate().isNotEmpty) {
      after = 0;
    }
  }
  if (after < 0) throw TestFailure('No apareció a tiempo: $ready');
  return seen.toList();
}

/// Todos los textos visibles en pantalla, juntos (para buscar fugas).
String allVisibleText(WidgetTester tester) {
  final parts = <String>[];
  for (final e in find.byType(RichText).evaluate()) {
    parts.add((e.widget as RichText).text.toPlainText());
  }
  for (final e in find.byType(EditableText).evaluate()) {
    parts.add((e.widget as EditableText).controller.text);
  }
  return parts.join('\n');
}
