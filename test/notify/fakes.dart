// Falsos para probar lib/notify sin plugins, sin bandeja y sin schtasks.
import 'dart:async';

import 'package:remi/domain/models.dart';
import 'package:remi/notify/desktop_ports.dart';
import 'package:remi/notify/notification_action.dart';
import 'package:remi/notify/notification_plan.dart';
import 'package:remi/notify/notification_platform.dart';
import 'package:remi/notify/ports.dart';
import 'package:remi/notify/widget_port.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

bool _tzReady = false;

/// Base de zonas horarias (una vez por archivo de prueba).
void initTimeZones() {
  if (_tzReady) return;
  tzdata.initializeTimeZones();
  _tzReady = true;
}

/// Zona sin cambio de horario: las cuentas de las pruebas son exactas.
tz.Location get buenosAires => tz.getLocation('America/Argentina/Buenos_Aires');

/// Reloj que la prueba puede mover.
class TestClock {
  TestClock(this.now);
  DateTime now;
  DateTime call() => now;
}

Reminder reminder(
  String id, {
  ReminderType type = ReminderType.tarea,
  String title = 'Algo privado',
  required DateTime due,
  bool allDay = false,
  RepeatRule repeat = RepeatRule.none,
  List<int>? offsets,
  ReminderStatus status = ReminderStatus.activo,
  int? amountCents,
}) =>
    Reminder(
      id: id,
      type: type,
      title: title,
      due: due,
      allDay: allDay,
      repeat: repeat,
      alertOffsetsMinutes: offsets,
      status: status,
      amountCents: amountCents,
      updatedAt: DateTime.utc(2026),
    );

/// Plataforma de notificaciones en memoria. Falla como el plugin real si se
/// programa una hora pasada, y cuenta los duplicados (en Windows, programar
/// dos veces el mismo id sin cancelar lo duplica).
class FakeNotificationPlatform implements NotificationPlatform {
  FakeNotificationPlatform({tz.Location? location, this.clock})
      : location = location ?? buenosAires;

  /// Zona del "sistema". Se puede cambiar para simular un viaje.
  tz.Location location;
  final DateTime Function()? clock;
  int localLocationCalls = 0;

  ResponseHandler? onResponse;
  final Map<int, Notice> scheduled = {};
  final List<Notice> shown = [];
  final List<int> cancelled = [];
  final Set<int> failOnSchedule = {};
  NotificationPermissions permissionsState = NotificationPermissions.granted;
  NotificationPermissions? afterRequest;
  ParsedResponse? launch;
  bool knowsPending = true;
  int duplicateSchedules = 0;
  int initializeCalls = 0;
  int backgroundInitializeCalls = 0;
  int permissionRequests = 0;

  /// Simula un toque del usuario.
  void tap(ParsedResponse response) => onResponse!(response);

  @override
  Future<tz.Location> initialize(ResponseHandler onResponse) async {
    initializeCalls++;
    this.onResponse = onResponse;
    return location;
  }

  @override
  Future<tz.Location> localLocation() async {
    localLocationCalls++;
    return location;
  }

  @override
  Future<void> initializeBackground() async => backgroundInitializeCalls++;

  @override
  Future<ParsedResponse?> launchResponse() async => launch;

  @override
  Future<NotificationPermissions> permissions({bool request = false}) async {
    if (request) {
      permissionRequests++;
      permissionsState = afterRequest ?? permissionsState;
    }
    return permissionsState;
  }

  @override
  Future<void> schedule(Notice notice) async {
    if (failOnSchedule.contains(notice.id)) throw StateError('falla programada');
    final at = notice.at;
    final now = clock?.call();
    if (at != null && now != null) {
      final nowMs = toInstant(now, location).millisecondsSinceEpoch;
      if (at.millisecondsSinceEpoch <= nowMs) {
        throw ArgumentError('La hora tiene que ser futura');
      }
    }
    if (scheduled.containsKey(notice.id)) duplicateSchedules++;
    scheduled[notice.id] = notice;
  }

  @override
  Future<void> show(Notice notice) async => shown.add(notice);

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }

  @override
  Future<Set<int>?> pendingIds() async => knowsPending ? scheduled.keys.toSet() : null;

  @override
  Future<void> openSettings() async {}
}

/// Registra los comandos en vez de ejecutarlos (nunca corre schtasks).
class FakeCommandRunner implements CommandRunner {
  FakeCommandRunner([this.respond]);

  final CommandResult Function(String exe, List<String> args)? respond;
  final List<(String, List<String>)> calls = [];

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    calls.add((executable, List.of(arguments)));
    return respond?.call(executable, arguments) ?? const CommandResult(0);
  }
}

class FakeTrayPort implements TrayPort {
  bool visible = false;
  bool disposed = false;
  String? tooltip;
  List<TrayMenuEntry> menu = [];
  void Function()? onActivate;

  @override
  Future<bool> show({
    required String tooltip,
    required List<TrayMenuEntry> menu,
    required void Function() onActivate,
  }) async {
    visible = true;
    this.tooltip = tooltip;
    this.menu = menu;
    this.onActivate = onActivate;
    return true;
  }

  @override
  Future<void> dispose() async {
    visible = false;
    disposed = true;
  }

  /// Toca una opción del menú por su texto.
  void select(String label) =>
      menu.firstWhere((e) => e.label == label).onSelected!.call();
}

class FakeWindowPort implements WindowPort {
  final List<String> calls = [];
  bool visible = true;
  bool closeToTray = false;
  void Function(List<String> args)? onSecondInstance;
  void Function()? onHidden;

  @override
  void setHandlers({
    void Function(List<String> args)? onSecondInstance,
    void Function()? onHidden,
  }) {
    this.onSecondInstance = onSecondInstance;
    this.onHidden = onHidden;
  }

  @override
  Future<void> setCloseToTray(bool enabled) async {
    calls.add('cerrarAlTray:$enabled');
    closeToTray = enabled;
  }

  @override
  Future<void> show() async {
    calls.add('mostrar');
    visible = true;
  }

  @override
  Future<void> hide() async {
    calls.add('ocultar');
    visible = false;
  }

  @override
  Future<bool> isVisible() async => visible;

  @override
  Future<void> quit() async => calls.add('salir');

  @override
  Future<void> ready() async => calls.add('listo');

  /// Simula la X de la ventana con "cerrar a la bandeja" activo (lo hace C++).
  void closeButton() {
    if (!closeToTray) return;
    visible = false;
    onHidden?.call();
  }
}

class FakeStartupPort implements StartupPort {
  bool enabled = false;
  final List<bool> calls = [];

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<bool> setEnabled(bool enabled) async {
    calls.add(enabled);
    this.enabled = enabled;
    return true;
  }
}

class FakeWidgetPort implements WidgetPort {
  final List<String> published = [];
  Uri? launch;
  final StreamController<Uri?> taps = StreamController<Uri?>.broadcast();

  @override
  Future<void> publish(String data) async {
    if (published.lastOrNull != data) published.add(data);
  }

  @override
  Future<Uri?> launchUri() async => launch;

  @override
  Stream<Uri?> get clicks => taps.stream;
}

/// Espera a que se procesen las tareas encoladas del servicio.
Future<void> settle() async {
  for (var i = 0; i < 20; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}
