// Une las piezas de cada agente (dueño: líder).
//
// Orden: LockGate (seguridad) → al desbloquear, abre la base cifrada (datos) →
// RemiHome (interfaz) y conecta los avisos (notificaciones) y la bandeja de la PC.
import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:material_ui/material_ui.dart';

import '../data/data.dart';
import '../domain/models.dart';
import '../domain/money.dart';
import '../domain/repository.dart';
import '../notify/notify.dart';
import '../security/security.dart';
import '../sync/sync_service.dart';
import '../theme/remi_theme.dart';
import '../theme/tokens.dart';
import '../ui/remi_controller.dart' show UrlOpener;
import '../ui/remi_home.dart';
import 'sync_wiring.dart';

/// Abre el repositorio con la clave de la base que entrega LockGate.
typedef OpenRepository = Future<ReminderRepository> Function(List<int> dbKey);

/// Aparta (renombra, nunca borra) una base que no abre con la llave actual.
/// Devuelve la ruta nueva o null si no había base.
typedef SetAsideDatabase = Future<String?> Function();

/// Lo normal: la base cifrada en la carpeta de soporte de la app. Las pruebas
/// pueden pasar otra [path] (una carpeta temporal).
///
/// Devuelve un [RemiStore]: recordatorios, personas, pagos y preferencias.
Future<RemiStore> openDeviceRepository(List<int> dbKey, {String? path}) async {
  final zone = await _localZoneName();
  final db = await openRemiDatabase(key: dbKey, path: path);
  try {
    final deviceId = await db.ensureThisDevice(
      platform: kIsWeb ? 'web' : Platform.operatingSystem,
      name: kIsWeb ? '' : (Platform.isWindows ? 'PC' : 'Celular'),
    );
    return DriftReminderRepository(db, deviceId: deviceId, localTimeZone: () => zone);
  } catch (_) {
    await db.close();
    rethrow;
  }
}

/// Zona horaria IANA de este equipo ("America/Argentina/Buenos_Aires"), que se
/// guarda en los recordatorios nuevos. Vacía si no se puede saber.
Future<String> _localZoneName() async {
  try {
    return (await FlutterTimezone.getLocalTimezone()).identifier;
  } catch (_) {
    return '';
  }
}

class RemiApp extends StatefulWidget {
  const RemiApp({
    super.key,
    required this.notifications,
    this.shell,
    this.security,
    this.openRepository = openDeviceRepository,
    this.setAsideDatabase = setAsideRemiDatabase,
    this.autoLockAfter = const Duration(minutes: 5),
    this.clock,
    this.openUrl,
  });

  final NotificationService notifications;

  /// Solo en Windows: bandeja, inicio con Windows y resumen de las 00:00.
  final DesktopShell? shell;

  /// Por defecto, [SecurityService.forThisDevice] (lo elige LockGate). Las
  /// pruebas pasan uno con almacenamiento en memoria.
  final SecurityService? security;

  /// Las pruebas pasan uno en memoria o con una base en una carpeta temporal.
  final OpenRepository openRepository;

  /// Las pruebas pasan uno falso: el real renombra el archivo de la base.
  final SetAsideDatabase setAsideDatabase;

  /// Bloqueo por inactividad (`null` lo desactiva).
  final Duration? autoLockAfter;

  /// Hora "de ahora" para las pantallas (las pruebas pasan una fija).
  final DateTime Function()? clock;

  /// Quién abre WhatsApp y SMS (las pruebas pasan uno falso). Por defecto,
  /// url_launcher, que solo acepta whatsapp: y sms:.
  final UrlOpener? openUrl;

  @override
  State<RemiApp> createState() => _RemiAppState();
}

class _RemiAppState extends State<RemiApp> {
  final LockController _lock = LockController();
  final GlobalKey<NavigatorState> _navigator = GlobalKey<NavigatorState>();
  final GlobalKey<ScaffoldMessengerState> _messenger = GlobalKey<ScaffoldMessengerState>();
  final _RouteTracker _routes = _RouteTracker();

  @override
  void initState() {
    super.initState();
    // "Bloquear" del menú de la bandeja.
    widget.shell?.onLock = _lock.lock;
  }

  @override
  void dispose() {
    widget.shell?.onLock = null;
    _lock.dispose();
    super.dispose();
  }

  /// LockGate es la ruta raíz: el detalle, el editor, los diálogos, las hojas
  /// y los selectores se apilan encima y seguirían a la vista tras bloquear.
  /// Se quitan sin animación (un `pop` dejaría ver el contenido mientras se
  /// anima) y también los SnackBar con "Deshacer".
  void _clearAboveLock() {
    final navigator = _navigator.currentState;
    if (navigator != null) {
      for (final route in _routes.routes.reversed.toList()) {
        if (!route.isFirst) navigator.removeRoute(route);
      }
    }
    _messenger.currentState
      ?..clearSnackBars()
      ..removeCurrentSnackBar()
      ..clearMaterialBanners()
      ..removeCurrentMaterialBanner();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Remi',
      debugShowCheckedModeBanner: false,
      theme: remiTheme(),
      locale: remiLocale,
      supportedLocales: remiSupportedLocales,
      localizationsDelegates: remiLocalizationsDelegates,
      navigatorKey: _navigator,
      scaffoldMessengerKey: _messenger,
      navigatorObservers: [_routes],
      home: LockGate(
        controller: _lock,
        service: widget.security,
        autoLockAfter: widget.autoLockAfter,
        onLocked: _clearAboveLock,
        builder: (context, dbKey, lockNow) => UnlockedSession(
          dbKey: dbKey,
          session: _lock.session!,
          lockNow: lockNow,
          keepUnlocked: _lock.pauseBackgroundLock,
          notifications: widget.notifications,
          shell: widget.shell,
          openRepository: widget.openRepository,
          setAsideDatabase: widget.setAsideDatabase,
          clock: widget.clock,
          openUrl: widget.openUrl,
        ),
      ),
    );
  }
}

/// Las rutas del Navigator principal, en orden, para quitarlas al bloquear.
class _RouteTracker extends NavigatorObserver {
  final List<Route<dynamic>> routes = [];

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.add(route);

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => routes.remove(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : routes.indexOf(oldRoute);
    if (newRoute == null) {
      if (i >= 0) routes.removeAt(i);
    } else if (i >= 0) {
      routes[i] = newRoute;
    } else {
      routes.add(newRoute);
    }
  }
}

/// Lo que vive mientras Remi está desbloqueado: la base abierta, el
/// repositorio y las suscripciones de avisos. Al bloquear, LockGate quita este
/// widget y [dispose] cierra todo.
class UnlockedSession extends StatefulWidget {
  const UnlockedSession({
    super.key,
    required this.dbKey,
    required this.session,
    required this.lockNow,
    required this.notifications,
    this.shell,
    this.openRepository = openDeviceRepository,
    this.setAsideDatabase = setAsideRemiDatabase,
    this.clock,
    this.openUrl,
    this.keepUnlocked,
  });

  final List<int> dbKey;

  /// La sesión de desbloqueo: queda bloqueada en el mismo instante del
  /// bloqueo, aunque en segundo plano este widget siga montado un rato.
  final LockSession session;
  final VoidCallback lockNow;
  final NotificationService notifications;
  final DesktopShell? shell;
  final OpenRepository openRepository;
  final SetAsideDatabase setAsideDatabase;
  final DateTime Function()? clock;
  final UrlOpener? openUrl;
  final KeepUnlocked? keepUnlocked;

  @override
  State<UnlockedSession> createState() => _UnlockedSessionState();
}

class _UnlockedSessionState extends State<UnlockedSession> {
  ReminderRepository? _repo;
  Object? _error;
  StreamSubscription<List<Reminder>>? _activeSub;
  StreamSubscription<List<DoseEntry>>? _doseSub;

  /// Lo último que se supo, para reprogramar con los dos datos juntos.
  List<Reminder>? _active;
  List<DoseEntry>? _doses;
  StreamSubscription<NotificationAction>? _actionSub;
  VoidCallback? _removeLockListener;

  bool get _locked => widget.session.isLocked;

  /// Sincronización y respaldo: solo con la base real (Drift).
  SyncService? _syncService;
  SyncUiController? _syncUi;
  BackupUiController? _backupUi;

  /// Los permisos de Android se piden una vez por ejecución, ya con el PIN creado.
  static bool _askedPermissions = false;

  @override
  void initState() {
    super.initState();
    // Al bloquear en segundo plano no se dibujan cuadros y [dispose] tarda:
    // todo se corta y se cierra en el mismo instante del bloqueo.
    _removeLockListener = widget.session.addLockListener(_shutdown);
    if (!_locked) _open();
  }

  /// Corta avisos y sincronización y cierra la base. Solo actúa una vez.
  void _shutdown() {
    if (_disposed) return;
    _disposed = true;
    _openReminder.close();
    _requests.close();
    // Las miniaturas y fotos ampliadas no quedan en memoria tras bloquear.
    PaintingBinding.instance.imageCache
      ..clear()
      ..clearLiveImages();
    _syncUi?.close();
    final sync = _syncService;
    final syncClosed = sync?.dispose() ?? Future<void>.value();
    _activeSub?.cancel();
    _doseSub?.cancel();
    // Sin suscripción, un toque del widget o de un aviso queda pendiente para
    // la sesión siguiente.
    _actionSub?.cancel();
    widget.shell?.onQuit = null;
    final repo = _repo;
    if (repo != null) {
      // Una acción a medio aplicar termina antes de cerrar la base.
      unawaited(Future.wait([...List.of(_inFlight), syncClosed]).whenComplete(repo.close));
    }
  }

  Future<void> _open() async {
    try {
      final repo = await widget.openRepository(widget.dbKey);
      if (!mounted || _locked) {
        await repo.close();
        return;
      }
      // Cada cambio en los activos reprograma los avisos (y el resumen de las 00:00).
      _activeSub = repo.watchActive().listen((items) {
        _active = items;
        _reschedule();
      });
      // Cargar stock no cambia los recordatorios: las tomas se escuchan aparte.
      if (repo is MedicineRepository) {
        _doseSub = (repo as MedicineRepository).watchDoses().listen((doses) {
          _doses = doses;
          _reschedule();
        });
      }
      // Botones de las notificaciones. Las que llegaron con Remi bloqueado
      // esperan guardadas y llegan aquí al suscribirse.
      _actionSub = widget.notifications.onAction.listen((a) => _handleAction(repo, a));
      widget.shell?.onQuit = repo.close;
      setState(() => _repo = repo);
      unawaited(_askAndroidPermissions());
      unawaited(_startSync(repo));
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _reschedule() {
    final active = _active;
    if (active != null) widget.notifications.reschedule(active, doses: _doses);
  }

  /// Crea la sincronización con la base real. Si algo falla (p. ej. en pruebas
  /// sin almacenamiento seguro), Remi sigue sin esa sección.
  Future<void> _startSync(ReminderRepository repo) async {
    if (repo is! DriftReminderRepository) return;
    try {
      const secure = FlutterSecureStore();
      // Copia: LockGate pone en ceros la clave original al bloquear.
      final keys = await DeviceKeys.loadOrCreate(secure, wrapKey: List<int>.of(widget.dbKey));
      if (!mounted || _disposed || _locked) return;
      final devices = DriftDevicesStore(repo.db);
      final service = SyncService(store: repo, keys: keys, devices: devices, addressStore: FileAddressStore.inAppSupportDir());
      _syncService = service;
      // Los cambios que llegan pasan por watchActive, que reprograma los avisos.
      _syncUi = SyncUiController(service, devices, isHost: !kIsWeb && Platform.isWindows);
      _backupUi = BackupUiController(repo);
      setState(() {});
    } catch (_) {
      // Sin sincronización; el resto de Remi no depende de ella.
    }
  }

  /// Acciones de notificaciones que se están aplicando; [dispose] espera a que
  /// terminen antes de cerrar la base.
  final Set<Future<void>> _inFlight = {};
  bool _disposed = false;

  /// Ids de recordatorios que hay que abrir porque se tocó su aviso. Los
  /// toques con Remi bloqueado llegan antes de que exista la pantalla: el
  /// último espera en [_pendingOpen] hasta que alguien escucha.
  late final StreamController<String> _openReminder = StreamController<String>.broadcast(
    onListen: () {
      final id = _pendingOpen;
      _pendingOpen = null;
      if (id != null) scheduleMicrotask(() => _emitOpen(id));
    },
  );
  String? _pendingOpen;

  /// Lo mismo para "anotar" (widget) y la revisión del domingo (su aviso).
  late final StreamController<HomeRequest> _requests = StreamController<HomeRequest>.broadcast(
    onListen: () {
      final request = _pendingRequest;
      _pendingRequest = null;
      if (request != null) scheduleMicrotask(() => _emitRequest(request));
    },
  );
  HomeRequest? _pendingRequest;

  void _emitRequest(HomeRequest request) {
    if (_requests.isClosed) return;
    if (_requests.hasListener) {
      _requests.add(request);
    } else {
      _pendingRequest = request;
    }
  }

  void _emitOpen(String id) {
    if (_openReminder.isClosed) return;
    if (_openReminder.hasListener) {
      _openReminder.add(id);
    } else {
      _pendingOpen = id;
    }
  }

  void _handleAction(ReminderRepository repo, NotificationAction a) {
    final op = _onAction(repo, a);
    _inFlight.add(op);
    op.whenComplete(() => _inFlight.remove(op));
  }

  /// "Hecho" y "Posponer" quedan guardados en NotificationService hasta que se
  /// confirman con `acknowledge`; si algo falla o Remi se bloquea antes, se
  /// vuelven a entregar en el próximo desbloqueo. Por eso aplicarlos dos veces
  /// no puede hacer daño: "Hecho" solo completa si el recordatorio sigue
  /// activo y su vencimiento actual no es posterior al que avisó.
  Future<void> _onAction(ReminderRepository repo, NotificationAction a) async {
    if (_locked) return;
    try {
      if (a.kind == NotificationActionKind.nuevo) return _emitRequest(HomeRequest.nuevo);
      if (a.kind == NotificationActionKind.revision) return _emitRequest(HomeRequest.revision);
      final id = a.reminderId;
      // Tocar el aviso de un recordatorio lo abre (el resumen solo abre Remi).
      if (a.kind == NotificationActionKind.abrir && id != null) {
        _emitOpen(id);
        return;
      }
      if (a.kind == NotificationActionKind.hecho && id != null) {
        final r = await repo.byId(id);
        final avisado = a.occurrence;
        // Sin mirar `isActive`: con el tratamiento ya terminado puede faltar
        // anotar una toma anterior.
        if (r != null && r.type == ReminderType.medicina && avisado != null && repo is MedicineRepository) {
          // Se anota la toma que avisó (puede ser anterior a la pendiente);
          // `takeDose` no anota dos veces la misma.
          if (_disposed || _locked) return;
          await (repo as MedicineRepository).takeDose(id, at: avisado);
        } else if (r != null && r.isActive && (avisado == null || !r.seriesDue.isAfter(avisado))) {
          if (_disposed || _locked) return; // Bloqueado a mitad de camino: llegará otra vez.
          await repo.complete(id);
        }
      }
      // "Posponer": el aviso ya se reprogramó 1 h más tarde y el vencimiento
      // no se mueve. "Abrir" no necesita confirmación.
      if (a.needsAcknowledge) await widget.notifications.acknowledge(a);
    } catch (_) {
      // Sin confirmar: se vuelve a entregar en el próximo desbloqueo.
    }
  }

  /// Vuelve a intentar abrir la base (p. ej. si otro programa la tenía tomada).
  void _retry() {
    setState(() => _error = null);
    _open();
  }

  Future<void> _askAndroidPermissions() async {
    if (kIsWeb || !Platform.isAndroid || _askedPermissions) return;
    _askedPermissions = true;
    try {
      final now = await widget.notifications.checkPermissions();
      if (!now.allGranted) await widget.notifications.requestPermissions();
    } catch (_) {
      // Sin permisos la app sigue funcionando; Ajustes los puede pedir después.
    }
  }

  @override
  void dispose() {
    _removeLockListener?.call();
    _shutdown();
    _syncUi?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final repo = _repo;
    if (repo != null) {
      // El repositorio real es un RemiStore (también personas, pagos y
      // preferencias); uno de pruebas que no lo sea deja Dinero en aviso.
      return RemiHome(
        repository: repo,
        money: repo is MoneyRepository ? repo as MoneyRepository : null,
        settings: repo is SettingsStore ? repo as SettingsStore : null,
        openReminder: _openReminder.stream,
        requests: _requests.stream,
        keepUnlocked: widget.keepUnlocked,
        isLocked: () => widget.session.isLocked,
        loadWeeklyReview: () => widget.notifications.weeklyReview,
        setWeeklyReview: widget.notifications.setWeeklyReview,
        clock: widget.clock,
        openUrl: widget.openUrl,
        onLock: widget.lockNow,
        sync: _syncUi,
        backup: _backupUi,
      );
    }
    final error = _error;
    return Material(
      color: RemiColors.bg,
      child: Center(
        child: error == null
            ? const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(strokeWidth: 2, color: RemiColors.red),
              )
            : _errorView(error),
      ),
    );
  }

  Widget _errorView(Object error) {
    const body = TextStyle(fontFamily: RemiFonts.body, fontSize: 18, color: RemiColors.bone);
    const muted = TextStyle(fontFamily: RemiFonts.body, fontSize: 15, color: RemiColors.muted);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(32),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_errorText(error), textAlign: TextAlign.center, style: body),
            if (error is WrongDatabaseKeyException) ...[
              const SizedBox(height: 16),
              const Text(
                'Pasa si se borró la llave guardada en este equipo y Remi creó una nueva: '
                'la base anterior solo abre con la llave anterior.',
                textAlign: TextAlign.center,
                style: muted,
              ),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _confirmSetAside,
                child: const Text('Apartar la base anterior y empezar de cero'),
              ),
            ],
            const SizedBox(height: 12),
            TextButton(onPressed: _retry, child: const Text('Reintentar')),
          ],
        ),
      ),
    );
  }

  /// La base que no abre se renombra (nunca se borra) y se crea una nueva vacía.
  Future<void> _confirmSetAside() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Empezar de cero?'),
        content: const Text(
          'Remi guarda la base anterior aparte, en su misma carpeta y sin borrarla, '
          'y crea una nueva vacía. Lo que tenía la anterior no se verá en Remi.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Apartar y empezar'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _locked) return;
    setState(() => _error = null);
    try {
      final movedTo = await widget.setAsideDatabase();
      if (!mounted) return;
      await _open();
      if (!mounted || movedTo == null) return;
      final name = movedTo.split(RegExp(r'[\\/]')).last;
      // El Scaffold de RemiHome aparece recién en el próximo cuadro.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(content: Text('La base anterior quedó guardada como $name.')),
        );
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  static String _errorText(Object e) => switch (e) {
        WrongDatabaseKeyException() =>
          'No se pudo abrir tu base de datos con esta clave. Tus datos siguen cifrados y a salvo.',
        CipherUnavailableException() =>
          'Falta el componente de cifrado. Remi no abre tus datos sin cifrar.',
        _ => 'No se pudo abrir tu base de datos.',
      };
}
