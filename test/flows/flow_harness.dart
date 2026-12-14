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
import 'package:remi/domain/models.dart';
import 'package:remi/domain/repository.dart';
import 'package:remi/notify/notification_plan.dart' show Notice;
import 'package:remi/notify/notify.dart';
import 'package:remi/security/platform.dart';
import 'package:remi/security/security_service.dart';
import 'package:remi/security/testing.dart';
import 'package:remi/security/ui/pin_entry.dart';
import 'package:remi/ui/remi_home.dart';
import 'package:remi/ui/widgets/reminder_row.dart' show CheckButton;

import '../notify/fakes.dart';

export '../notify/fakes.dart'
    show
        FakeNotificationPlatform,
        FakeStartupPort,
        FakeTrayPort,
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
      status: status,
      listName: list,
      notes: notes,
      updatedAt: DateTime.utc(2026, 1, 1),
    );

// ---------------------------------------------------------------------------
// "Base" en memoria que sobrevive a bloquear
// ---------------------------------------------------------------------------

/// Hace de base cifrada: solo se abre con la clave que entregó LockGate la
/// primera vez, y cada desbloqueo recibe una sesión nueva que deja de
/// funcionar al cerrarse (bloquear), como una base cerrada.
class MemoryVault {
  MemoryVault({Iterable<Reminder> initial = const []})
      : store = InMemoryReminderRepository(deviceId: 'pc-prueba', initial: initial);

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
}

bool _sameBytes(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Una apertura de la base. Cuenta quién la escucha y falla si se usa
/// después de cerrarla.
class VaultSession implements ReminderRepository {
  VaultSession(this._store);

  final InMemoryReminderRepository _store;
  bool closed = false;
  int activeListeners = 0;
  final List<String> calls = [];

  void _check(String what) {
    calls.add(what);
    if (closed) throw StateError('La base está cerrada ($what).');
  }

  Stream<List<Reminder>> _track(Stream<List<Reminder>> Function() source) {
    if (closed) return Stream.error(StateError('La base está cerrada.'));
    return Stream<List<Reminder>>.multi((c) {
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
    MemorySecureStore? secureStore,
    MemoryBackupStore? backup,
    MemoryKeyValueStore? notifyStore,
    MemoryVault? vault,
    FakeClock? securityClock,
    ShiftClock? clock,
  })  : biometrics = biometrics ?? FakeBiometrics(available: false),
        secureStore = secureStore ?? MemorySecureStore(),
        backup = backup ?? MemoryBackupStore(),
        notifyStore = notifyStore ?? MemoryKeyValueStore(),
        vault = vault ?? MemoryVault(initial: initial),
        securityClock = securityClock ?? FakeClock(),
        clock = clock ?? ShiftClock();

  final SecurityPlatform platform;
  final FakeBiometrics biometrics;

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
Future<void> pumpUntilFound(WidgetTester tester, Finder f, {int maxRounds = 200}) async {
  for (var i = 0; i < maxRounds; i++) {
    if (f.evaluate().isNotEmpty) return;
    await pumpRealIo(tester, rounds: 1);
  }
  throw TestFailure('No apareció a tiempo: $f');
}

/// Espera (con E/S real) hasta que [condition] sea cierta.
Future<void> pumpUntil(WidgetTester tester, bool Function() condition,
    {int maxRounds = 200, String what = 'la condición'}) async {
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
Future<T> pumpFuture<T>(WidgetTester tester, Future<T> future, {int maxFrames = 300, bool realIo = false}) async {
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
