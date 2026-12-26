// Servicio de avisos de Remi (Android y Windows).
//
// - `reschedule(activos)` cancela y vuelve a programar con `plannedAlertsFor`:
//   ids estables, solo toca lo que cambió y con un tope de alarmas.
// - Texto discreto por defecto (sin títulos ni montos).
// - Botones "Hecho" y "Posponer 1 h" ("Tomada" y "Posponer 10 min" en las
//   medicinas), que llegan por `onAction` aunque Remi esté bloqueado o cerrado. Quedan guardados hasta que la app los confirma
//   con `acknowledge`; los que no se confirmaron se vuelven a entregar.
// - Resumen del día con "Abrir" y "Recordar a las 8:00" (lo usa DesktopShell).
// - "Revisión del domingo" (domingos 19:00), que se puede apagar.
// - Cantidades para el widget de Android y el toque en su botón (+).
import 'dart:async';
import 'dart:convert';
import 'dart:isolate';
import 'dart:ui' show DartPluginRegistrant, IsolateNameServer;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:timezone/timezone.dart' as tz;

import '../domain/doses.dart';
import '../domain/models.dart';
import 'device_store.dart';
import 'notification_action.dart';
import 'notification_ids.dart';
import 'notification_plan.dart';
import 'notification_platform.dart';
import 'notification_texts.dart';
import 'ports.dart';
import 'summary_cache.dart';
import 'time_math.dart';
import 'weekly_review.dart';
import 'widget_counts.dart';
import 'widget_port.dart';

/// Lo que hizo una reprogramación.
class RescheduleResult {
  const RescheduleResult({
    this.scheduled = 0,
    this.cancelled = 0,
    this.kept = 0,
    this.failed = 0,
  });

  /// Programados nuevos o cambiados.
  final int scheduled;

  /// Cancelados (ya no hacen falta o cambiaron).
  final int cancelled;

  /// Ya estaban bien y no se tocaron.
  final int kept;

  /// Operaciones que fallaron (se reintentan en la próxima reprogramación).
  final int failed;

  /// Avisos que quedan programados.
  int get total => scheduled + kept;

  @override
  String toString() =>
      'RescheduleResult(scheduled: $scheduled, cancelled: $cancelled, kept: $kept, failed: $failed)';
}

class NotificationService {
  NotificationService({
    required this._platform,
    required KeyValueStore store,
    SummaryCache? summaryCache,
    this._clock = DateTime.now,
    this.texts = const NotificationTexts(),
    this.detailed = false,
    this.maxScheduled = 150,
    this.maxPerReminder = 8,
    this.maxPerFrequent = 45,
    this.frequentHorizon = const Duration(days: 14),
    this.listenToBackground = true,
    this.refreshOnResume = false,
    this.scheduleWeeklyReview = false,
    this.widget,
  })  : _store = store,
        summaryCache = summaryCache ?? SummaryCache(store, texts: texts);

  /// El servicio real del dispositivo (Android o Windows).
  factory NotificationService.forDevice() => NotificationService(
        platform: FlutterNotificationPlatform(
          backgroundHandler: remiNotificationBackgroundHandler,
        ),
        store: deviceNotifyStore(),
        refreshOnResume: true,
        scheduleWeeklyReview: true,
        widget: deviceWidgetPort(),
      );

  // Claves en el almacenamiento de los avisos (sin títulos ni montos).
  static const String ledgerKey = 'remi.notify.avisos';
  static const String pendingActionsKey = 'remi.notify.acciones';
  static const String summaryLaterKey = 'remi.notify.recordar8';
  static const String modeKey = 'remi.notify.modo';

  /// Preferencia de la revisión del domingo ('no' = apagada).
  static const String weeklyReviewKey = 'remi.notify.revisionDomingo';

  /// Domingos programados (id → instante).
  static const String reviewsKey = 'remi.notify.revisiones';

  /// Nombre del puerto por el que el isolate de fondo de Android le pasa los
  /// botones al isolate principal si Remi está abierto.
  static const String portName = 'remi.notify.puerto';

  static const Duration snoozeDelay = Duration(hours: 1);
  static const Duration medicineSnoozeDelay = Duration(minutes: 10);

  /// Día del último aviso de compra ("Revisa tu stock"): como mucho uno.
  static const String restockKey = 'remi.notify.compra';

  final NotificationPlatform _platform;
  final KeyValueStore _store;
  final NowFn _clock;
  final NotificationTexts texts;

  /// Copia mínima para el resumen de las 00:00. Se actualiza en cada
  /// [reschedule] y al tocar "Hecho".
  final SummaryCache summaryCache;

  /// Texto detallado (con títulos). Por defecto false: el plan pide avisos
  /// discretos. Al cambiarlo, llama a [reschedule] con la lista completa: con
  /// el modo discreto el servicio no guarda títulos, así que [refresh] no los
  /// tiene.
  bool detailed;

  /// Tope de avisos programados a la vez (Samsung limita las alarmas por app).
  final int maxScheduled;

  /// Avisos por recordatorio: siempre los [maxPerReminder] más próximos...
  final int maxPerReminder;

  /// ...y además los que caen dentro de [frequentHorizon], hasta
  /// [maxPerFrequent]. Con esto lo que se repite seguido (una medicina
  /// diaria, o varias por día) sigue avisando unas 2 semanas aunque Remi no
  /// se desbloquee; [maxScheduled] sigue mandando (se quedan los más
  /// próximos). En la PC, con Remi en la bandeja, se reprograma cada día; en
  /// Android, al abrir Remi o volver a él.
  final int maxPerFrequent;
  final Duration frequentHorizon;

  /// Escuchar el puerto del isolate de fondo (false en pruebas).
  final bool listenToBackground;

  /// Al volver a la app: releer la zona horaria y reprogramar ([refresh]).
  final bool refreshOnResume;

  /// Programar la "Revisión del domingo" (lo activa [forDevice]; las pruebas
  /// que solo miran avisos de recordatorios lo dejan apagado). La preferencia
  /// de la persona es [weeklyReview].
  final bool scheduleWeeklyReview;

  /// Widget de Android; null en la PC.
  final WidgetPort? widget;

  /// Se llama cuando la persona toca una notificación o "Abrir" (en la PC,
  /// DesktopShell muestra la ventana).
  VoidCallback? onOpenRequested;

  late final StreamController<NotificationAction> _actions =
      StreamController<NotificationAction>.broadcast(
    onListen: () => unawaited(_enqueue(_deliver)),
    onCancel: _delivered.clear,
  );

  /// Hecho y posponer sin confirmar, por id y en orden de llegada. Se guardan
  /// en [pendingActionsKey] antes de entregarlos.
  final Map<String, NotificationAction> _unacked = {};

  /// "Abrir", "nuevo" y "revisión" que llegaron sin nadie escuchando (no hace
  /// falta guardarlas).
  final List<NotificationAction> _openRequests = [];

  StreamSubscription<Uri?>? _widgetSub;

  /// Ids ya entregados a los oyentes de ahora. Se vacía cuando dejan de
  /// escuchar: el próximo oyente recibe otra vez lo que no se confirmó.
  final Set<String> _delivered = {};

  /// Confirmados en esta ejecución (una copia vieja guardada no los revive).
  final Set<String> _acked = {};

  tz.Location _location = tz.UTC;
  Map<int, LedgerEntry> _ledger = {};
  List<Reminder>? _latest;

  /// Hay alguna medicina para comprar, según las últimas tomas recibidas (no
  /// se guarda el historial).
  bool _restock = false;
  bool _ready = false;
  Future<void>? _initOnce;
  ReceivePort? _port;
  AppLifecycleListener? _lifecycle;
  DateTime? _lastResumeRefresh;

  Future<void> _tail = Future<void>.value();
  Future<RescheduleResult>? _queuedPass;

  /// Zona local con la que se programa.
  tz.Location get location => _location;

  bool get isReady => _ready;

  /// Almacenamiento de los avisos (DesktopShell usa el mismo).
  KeyValueStore get store => _store;

  /// "Hecho"/"Tomada", "Posponer", "Abrir", "nuevo" (botón + del widget) y
  /// "revisión" (aviso del domingo).
  ///
  /// - Escucha cuando la base esté abierta y deja de escuchar al bloquear.
  /// - Hecho y posponer quedan guardados hasta que la app llama a
  ///   [acknowledge]. Los que llegaron sin nadie escuchando, y los entregados
  ///   pero sin confirmar, llegan al próximo oyente (al desbloquear).
  /// - "Abrir", "nuevo" y "revisión" llegan una sola vez y no se confirman.
  ///   Con Remi bloqueado o cerrado quedan esperando a quien escuche.
  Stream<NotificationAction> get onAction => _actions.stream;

  /// Prepara el plugin, la zona horaria y lo guardado. Llamar una vez al
  /// iniciar la app, antes de `runApp` o justo después (llamarla de nuevo no
  /// hace nada). Con [requestPermissions] pide los permisos que falten
  /// (Android 13+: notificaciones; Android 12+: alarmas exactas).
  ///
  /// No lanza errores: devuelve false si el plugin no arrancó (entonces los
  /// avisos no se programan, pero la app sigue funcionando).
  Future<bool> init({bool requestPermissions = false}) async {
    await (_initOnce ??= _init());
    if (_ready && requestPermissions) {
      await _ignoreErrors(() => this.requestPermissions());
    }
    return _ready;
  }

  Future<void> _init() async {
    await _enqueue(() async {
      try {
        _location = await _platform.initialize(_onResponse);
        _ledger = NoticeLedger.decode(await _store.read(ledgerKey));
        await _mergeStoredActions();
        _ready = true;
        if (listenToBackground) _openPort();
        if (refreshOnResume) _listenToLifecycle();
      } catch (e) {
        debugPrint('Remi avisos: no se pudieron iniciar (${e.runtimeType}).');
      }
    });
    // El widget no depende del plugin de avisos.
    await _listenToWidget();
    await _enqueue(_publishWidget);
    if (!_ready) return;
    await _enqueue(_syncReviews);
    try {
      final launch = await _platform.launchResponse();
      if (launch != null) _onResponse(launch);
    } catch (_) {
      // Sin datos de la notificación que abrió la app: no pasa nada.
    }
    unawaited(_enqueue(_deliver));
  }

  /// Pide los permisos que falten (notificaciones y alarmas exactas).
  Future<NotificationPermissions> requestPermissions() =>
      _platform.permissions(request: true);

  /// Estado de los permisos, sin pedir nada.
  Future<NotificationPermissions> checkPermissions() => _platform.permissions();

  /// Abre los ajustes de notificaciones de Remi (Android).
  Future<void> openSettings() => _platform.openSettings();

  /// Confirma que la app ya aplicó [action] (o que decidió no aplicarla
  /// porque el recordatorio ya no estaba activo o su vencimiento cambió).
  /// Recién entonces se borra de lo guardado. Confirmar dos veces, o una
  /// acción de "Abrir", no hace nada.
  Future<void> acknowledge(NotificationAction action) {
    if (action.id.isEmpty || !action.needsAcknowledge) return Future<void>.value();
    return _enqueue(() async {
      _acked.add(action.id);
      _unacked.remove(action.id);
      _delivered.remove(action.id);
      await _persistActions();
    });
  }

  /// Reprograma los avisos para [active] (los no activos se ignoran). Llamar
  /// cada vez que cambian los recordatorios (`watchActive`). Nunca lanza
  /// errores: si algo falla, lo cuenta en [RescheduleResult.failed] y lo
  /// reintenta la próxima vez. Varias llamadas seguidas se juntan en una.
  ///
  /// Solo se queda con lo necesario para programar (sin notas, personas ni
  /// listas; sin títulos ni montos salvo en modo [detailed]).
  ///
  /// [balances] (opcional, solo para el modo detallado): saldo pendiente de
  /// las deudas, id → centavos. Si está, el aviso muestra el saldo en vez del
  /// monto original.
  ///
  /// [doses] (opcional): historial de las medicinas (`watchDoses()`), para el
  /// aviso de compra. Llamar otra vez cuando cambie. Sin él se mantiene lo
  /// último que se supo.
  Future<RescheduleResult> reschedule(
    List<Reminder> active, {
    Map<String, int>? balances,
    List<DoseEntry>? doses,
  }) {
    if (doses != null) _restock = active.any((r) => needsRestock(r, doses));
    _latest = List.unmodifiable([
      for (final r in active)
        if (r.isActive) _forScheduling(r, balances?[r.id]),
    ]);
    return _queuedPass ??= _enqueue(() {
      _queuedPass = null;
      return _apply();
    });
  }

  /// Vuelve a leer la zona horaria y reprograma con la última lista recibida
  /// (al cambiar de día o de permisos, o al volver a la app).
  Future<RescheduleResult> refresh() async {
    await _enqueue(_reloadLocation);
    final latest = _latest;
    if (latest == null) {
      // Bloqueado desde que se abrió: igual se completan los domingos y el
      // widget.
      await _enqueue(() async {
        await _syncReviews();
        await _publishWidget();
      });
      return const RescheduleResult();
    }
    return reschedule(latest);
  }

  /// Revisión del domingo: activada salvo que la persona la apague.
  Future<bool> get weeklyReview async {
    try {
      return await _store.read(weeklyReviewKey) != 'no';
    } catch (_) {
      return true;
    }
  }

  /// Guarda la preferencia y programa o cancela los domingos en el momento.
  Future<void> setWeeklyReview(bool enabled) => _enqueue(() async {
        await _store.write(weeklyReviewKey, enabled ? 'si' : 'no');
        await _syncReviews();
      });

  /// Muestra ya el resumen del día con "Abrir" y "Recordar a las 8:00". Usa
  /// [summaryCache], así funciona con Remi bloqueado.
  Future<void> showDailySummary() => _enqueue(() async {
        if (!_ready) return;
        final line = await summaryCache.lineAt(_clock());
        await _platform.show(Notice(
          id: NotificationIds.summary,
          title: NotificationTexts.summaryTitle,
          body: line,
          payload: NotificationPayloads.summary,
          style: NoticeStyle.summary,
        ));
      });

  /// Programa el resumen para las próximas 8:00 ("Recordar a las 8:00").
  Future<void> remindSummaryAt8() => _enqueue(() async {
        if (!_ready) return;
        final now = _clock();
        await _scheduleSummaryLater(
          _platform,
          _store,
          summaryCache,
          toInstant(nextAt(now, 8), _location),
          nextAt(now, 8),
        );
      });

  /// Muestra un aviso informativo sin botones (por ejemplo, el de la bandeja).
  Future<void> showInfo({required int id, required String title, required String body}) =>
      _enqueue(() async {
        if (!_ready) return;
        await _platform.show(Notice(
          id: id,
          title: title,
          body: body,
          payload: NotificationPayloads.open,
          style: NoticeStyle.info,
        ));
      });

  /// Cancela todos los avisos futuros de Remi (no borra los que se ven).
  Future<void> cancelAll() => _enqueue(() async {
        if (!_ready) return;
        final nowMs = _nowMs();
        final ids = <int>{
          for (final MapEntry(key: id, value: e) in _ledger.entries)
            if (e.atMs > nowMs) id,
          ...?(await _platform.pendingIds())?.where(NotificationIds.isManaged),
          NotificationIds.summaryLater,
          for (final MapEntry(key: id, value: at)
              in decodeReviews(await _store.read(reviewsKey)).entries)
            if (at > nowMs) id,
        };
        for (final id in ids) {
          await _ignoreErrors(() => _platform.cancel(id));
        }
        _ledger = {};
        await _store.write(ledgerKey, NoticeLedger.encode(_ledger));
        await _store.delete(summaryLaterKey);
        await _store.delete(reviewsKey);
      });

  /// Deja de escuchar el isolate de fondo y la app, y cierra [onAction].
  Future<void> dispose() async {
    if (_port != null) {
      IsolateNameServer.removePortNameMapping(portName);
      _port?.close();
      _port = null;
    }
    _lifecycle?.dispose();
    _lifecycle = null;
    await _widgetSub?.cancel();
    _widgetSub = null;
    await _tail;
    await _actions.close();
  }

  // ---------------------------------------------------------------------------

  Future<T> _enqueue<T>(Future<T> Function() job) {
    final run = _tail.then((_) => job());
    _tail = run.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return run;
  }

  int _nowMs() => toInstant(_clock(), _location).millisecondsSinceEpoch;

  static final DateTime _epoch = DateTime.utc(2000);

  /// Copia con lo que usan `plannedAlertsFor`, los textos y el resumen. El
  /// título y el monto solo en modo [detailed] ([balanceCents], si se sabe).
  Reminder _forScheduling(Reminder r, [int? balanceCents]) => Reminder(
        id: r.id,
        type: r.type,
        title: detailed ? r.title : '',
        due: r.due,
        updatedAt: _epoch,
        allDay: r.allDay,
        repeat: r.repeat,
        alertOffsetsMinutes: r.alertOffsetsMinutes,
        status: r.status,
        deleted: r.deleted,
        anchorDue: r.anchorDue,
        anchorAllDay: r.anchorAllDay,
        amountCents: detailed ? (balanceCents ?? r.amountCents) : null,
        currency: r.currency,
        doseTimes: r.doseTimes,
        doseUnits: r.doseUnits,
        stockWarnDays: r.stockWarnDays,
        lentOn: r.lentOn,
      );

  /// Tipo de [reminderId] (para el botón del aviso pospuesto).
  ReminderType? _typeOf(String reminderId) =>
      _latest?.where((r) => r.id == reminderId).firstOrNull?.type ??
      ledgerTypeOf(_ledger, reminderId);

  Future<void> _reloadLocation() async {
    if (!_ready) return;
    try {
      final location = await _platform.localLocation();
      if (location.name != _location.name) _location = location;
    } catch (_) {
      // Sigue con la zona que tenía.
    }
  }

  void _listenToLifecycle() {
    try {
      _lifecycle = AppLifecycleListener(onResume: _onResume);
    } catch (_) {
      // Sin WidgetsBinding (pruebas sin interfaz): no hace falta.
    }
  }

  void _onResume() {
    // En la PC "resumed" llega con cada foco de la ventana: como mucho una
    // vez cada 15 segundos.
    final now = DateTime.now();
    final last = _lastResumeRefresh;
    if (last != null && now.difference(last) < const Duration(seconds: 15)) return;
    _lastResumeRefresh = now;
    unawaited(refresh());
  }

  Future<RescheduleResult> _apply() async {
    if (!_ready) {
      debugPrint('Remi avisos: falta llamar a init() antes de reprogramar.');
      return const RescheduleResult(failed: 1);
    }
    try {
      final now = _clock();
      final nowMs = toInstant(now, _location).millisecondsSinceEpoch;
      final reminders = _latest ?? const <Reminder>[];
      await _ignoreErrors(() => summaryCache.save(reminders));
      // Con Remi bloqueado, `refresh` usa una lista vieja: los "Hecho" sin
      // confirmar se vuelven a descontar para que no reaparezcan en el resumen
      // ni en el widget.
      await _ignoreErrors(_discountPendingDone);
      await _publishWidget();

      var rescheduleAll = false;
      await _ignoreErrors(() async {
        final perms = await _platform.permissions();
        final mode = perms.exactAlarms ? 'exacta' : 'inexacta';
        final previous = await _store.read(modeKey);
        if (previous != mode) {
          rescheduleAll = previous != null;
          await _store.write(modeKey, mode);
        }
      });

      // Pospuestos de una toma que ya se anotó (desde la app): sobran.
      final series = {
        for (final r in reminders)
          if (r.type == ReminderType.medicina) r.id: r.seriesDue,
      };
      final staleSnoozes = <int>{
        for (final MapEntry(key: id, value: e) in _ledger.entries)
          if (e.snooze &&
              e.atMs > nowMs &&
              e.occurrence != null &&
              (series[e.reminderId]?.isAfter(e.occurrence!) ?? false))
            id,
      };
      final snoozed = <String, int>{
        for (final MapEntry(key: id, value: e) in _ledger.entries)
          if (e.snooze && e.atMs > nowMs && !staleSnoozes.contains(id)) e.reminderId: e.atMs,
      };
      // Toma que pospuso cada uno: el aviso de otra toma a esa hora no sobra.
      final snoozedOccurrences = <String, DateTime>{
        for (final MapEntry(key: id, value: e) in _ledger.entries)
          if (e.snooze && e.atMs > nowMs && !staleSnoozes.contains(id))
            e.reminderId: ?e.occurrence,
      };
      // "Tomada" sin confirmar: esa toma ya no se vuelve a programar.
      final doneDoses = {
        for (final a in _unacked.values)
          if (a.kind == NotificationActionKind.hecho &&
              a.reminderId != null &&
              a.occurrence != null)
            doneDoseKey(a.reminderId!, a.occurrence!),
      };
      final desired = planNotices(
        reminders: reminders,
        now: now,
        location: _location,
        texts: texts,
        detailed: detailed,
        maxTotal: maxScheduled - snoozed.length,
        maxPerReminder: maxPerReminder,
        maxPerFrequent: maxPerFrequent,
        frequentHorizon: frequentHorizon,
        snoozedAtMs: snoozed,
        snoozedOccurrences: snoozedOccurrences,
        doneDoses: doneDoses,
      );
      final pending = await _platform.pendingIds();
      final plan = reconcile(
        desired: desired,
        ledger: _ledger,
        nowMs: nowMs,
        activeIds: {for (final r in reminders) r.id},
        pendingIds: pending,
        rescheduleAll: rescheduleAll,
        staleSnoozes: staleSnoozes,
      );

      final ledger = Map<int, LedgerEntry>.of(plan.ledger);
      final rescheduled = {for (final n in plan.schedule) n.id};
      var cancelled = 0;
      var scheduled = 0;
      var failed = 0;
      for (final id in plan.cancel) {
        try {
          await _platform.cancel(id);
          cancelled++;
        } catch (_) {
          failed++;
          final old = _ledger[id];
          // Se reintenta la próxima vez.
          if (old != null && !rescheduled.contains(id)) ledger[id] = old;
        }
      }
      for (final n in plan.schedule) {
        try {
          await _platform.schedule(n);
          ledger[n.id] = LedgerEntry.of(n);
          scheduled++;
        } catch (_) {
          failed++;
        }
      }
      _ledger = ledger;
      await _store.write(ledgerKey, NoticeLedger.encode(_ledger));
      await _ignoreErrors(() => _refreshSummaryLater(now, nowMs));
      await _syncReviews(force: rescheduleAll);
      await _ignoreErrors(() => _notifyRestock(now));
      return RescheduleResult(
        scheduled: scheduled,
        cancelled: cancelled,
        kept: plan.kept,
        failed: failed,
      );
    } catch (e) {
      // Sin datos del recordatorio en el registro: solo el tipo de error.
      debugPrint('Remi avisos: no se pudo reprogramar (${e.runtimeType}).');
      return const RescheduleResult(failed: 1);
    }
  }

  /// "Revisa tu stock", sin nombres ni cantidades, como mucho una vez por día.
  Future<void> _notifyRestock(DateTime now) async {
    if (!_restock) return;
    final today = wallKey(localDay(now));
    if (await _store.read(restockKey) == today) return;
    await _platform.show(const Notice(
      id: NotificationIds.restock,
      title: NotificationTexts.restockTitle,
      body: NotificationTexts.restockBody,
      payload: NotificationPayloads.open,
      style: NoticeStyle.info,
    ));
    await _store.write(restockKey, today);
  }

  Future<void> _discountPendingDone() async {
    await _mergeStoredActions();
    for (final a in _unacked.values.toList()) {
      final id = a.reminderId;
      final occurrence = a.occurrence;
      // Sin vencimiento no se sabe si ya se descontó.
      if (a.kind != NotificationActionKind.hecho || id == null || occurrence == null) continue;
      await summaryCache.markDone(id, occurrence: occurrence, now: a.at);
    }
  }

  /// Programa los próximos domingos (o los cancela si la persona apagó la
  /// revisión). Con [force] vuelve a programar aunque no haya cambios (cambió
  /// el permiso de alarmas exactas). Nunca lanza errores.
  Future<void> _syncReviews({bool force = false}) async {
    if (!_ready || !scheduleWeeklyReview) return;
    await _ignoreErrors(() async {
      final now = _clock();
      final nowMs = toInstant(now, _location).millisecondsSinceEpoch;
      final desired = <int, DateTime>{
        if (await weeklyReview)
          for (final sunday in upcomingReviews(now)) reviewId(sunday): sunday,
      };
      final stored = decodeReviews(await _store.read(reviewsKey));
      final pending = await _platform.pendingIds();
      final next = <int, int>{};
      // Sobran: solo los que todavía no sonaron (cancelar uno que ya sonó
      // borraría la notificación que se está viendo).
      final extra = <int>{
        for (final MapEntry(key: id, value: at) in stored.entries)
          if (!desired.containsKey(id) && at > nowMs) id,
        ...?pending?.where((id) => isReviewId(id) && !desired.containsKey(id)),
      };
      for (final id in extra) {
        try {
          await _platform.cancel(id);
        } catch (_) {
          next[id] = stored[id] ?? nowMs + 1; // Se reintenta la próxima vez.
        }
      }
      for (final MapEntry(key: id, value: sunday) in desired.entries) {
        final at = toInstant(sunday, _location);
        final ms = at.millisecondsSinceEpoch;
        final present = pending == null || pending.contains(id);
        if (!force && stored[id] == ms && present) {
          next[id] = ms;
          continue;
        }
        await _ignoreErrors(() async {
          // Windows duplica un id que se programa dos veces.
          if ((stored[id] ?? 0) > nowMs || (pending?.contains(id) ?? false)) {
            await _platform.cancel(id);
          }
          await _platform.schedule(Notice(
            id: id,
            at: at,
            title: NotificationTexts.reviewTitle,
            body: NotificationTexts.reviewBody,
            payload: NotificationPayloads.review,
            style: NoticeStyle.review,
          ));
          next[id] = ms;
        });
      }
      await _store.write(reviewsKey, encodeReviews(next));
    });
  }

  /// Cantidades para el widget, a partir de lo guardado para el resumen.
  Future<void> _publishWidget() => _publishTo(widget, summaryCache, _clock());

  static Future<void> _publishTo(WidgetPort? port, SummaryCache cache, DateTime now) async {
    if (port == null) return;
    await _ignoreErrors(() async {
      final dues = await cache.load();
      if (dues == null) return;
      await port.publish(encodeWidgetCounts(widgetCounts(dues, now)));
    });
  }

  Future<void> _listenToWidget() async {
    final port = widget;
    if (port == null) return;
    await _ignoreErrors(() async {
      _widgetSub = port.clicks.listen(_onWidgetUri, onError: (Object _) {});
    });
    await _ignoreErrors(() async => _onWidgetUri(await port.launchUri()));
  }

  /// Solo se acepta la Uri exacta del botón (+): cualquier otra app puede
  /// mandar un intent a la actividad, y esto no hace más que abrir "anotar"
  /// después de desbloquear. Tocar el resto del widget solo abre Remi.
  void _onWidgetUri(Uri? uri) {
    if (uri?.toString() != kWidgetNewUri) return;
    _openRequested(NotificationAction(
      NotificationActionKind.nuevo,
      at: _clock(),
      id: NotificationAction.newId(),
    ));
  }

  /// Si hay un "Recordar a las 8:00" pendiente, actualiza sus números.
  Future<void> _refreshSummaryLater(DateTime now, int nowMs) async {
    final saved = _SummaryLater.decode(await _store.read(summaryLaterKey));
    if (saved == null) return;
    if (saved.atMs <= nowMs) {
      await _store.delete(summaryLaterKey);
      return;
    }
    final wall = DateTime.fromMillisecondsSinceEpoch(saved.atMs, isUtc: true);
    final at = tz.TZDateTime.from(wall, _location);
    final localWall = DateTime(at.year, at.month, at.day, at.hour, at.minute);
    final line = await summaryCache.lineAt(localWall);
    if (fnv1a32(line) == saved.fingerprint) return;
    await _scheduleSummaryLater(_platform, _store, summaryCache, at, localWall);
  }

  void _openPort() {
    final port = ReceivePort();
    port.listen((message) {
      if (message is List && message.length >= 2 && message[1] is SendPort) {
        (message[1] as SendPort).send(true);
        final parsed = ParsedResponse.decode(message[0]);
        final actionId = message.length > 2 && message[2] is String ? message[2] as String : null;
        if (parsed != null) _onResponse(parsed, actionId: actionId);
      }
    });
    IsolateNameServer.removePortNameMapping(portName);
    IsolateNameServer.registerPortWithName(port.sendPort, portName);
    _port = port;
  }

  void _onResponse(ParsedResponse response, {String? actionId}) {
    unawaited(_enqueue(() => _handle(response, actionId)).catchError((Object e) {
      debugPrint('Remi avisos: no se pudo atender un botón (${e.runtimeType}).');
    }));
  }

  Future<void> _handle(ParsedResponse response, String? actionId) async {
    final now = _clock();
    final id = response.reminderId;
    NotificationAction action(NotificationActionKind kind, {String? reminderId}) =>
        NotificationAction(
          kind,
          reminderId: reminderId,
          at: now,
          occurrence: reminderId == null ? null : response.occurrence,
          id: actionId ?? NotificationAction.newId(),
        );
    switch (response.kind) {
      case ResponseKind.ver:
        _openRequested(action(NotificationActionKind.abrir, reminderId: id));
      case ResponseKind.resumen:
      case ResponseKind.abrir:
        _openRequested(action(NotificationActionKind.abrir));
      case ResponseKind.revision:
        _openRequested(action(NotificationActionKind.revision));
      case ResponseKind.recordar8:
        await _scheduleSummaryLater(
          _platform,
          _store,
          summaryCache,
          toInstant(nextAt(now, 8), _location),
          nextAt(now, 8),
        );
      case ResponseKind.hecho:
        if (id == null) return;
        final done = action(NotificationActionKind.hecho, reminderId: id);
        // Primero queda guardado: si Remi se cierra ahora, no se pierde.
        if (!await _remember(done)) return;
        await _ignoreErrors(() async {
          await _cancelCurrent(_platform, _ledger, id, _nowMs(), response.occurrence);
          await _store.write(ledgerKey, NoticeLedger.encode(_ledger));
        });
        await _ignoreErrors(
            () => summaryCache.markDone(id, occurrence: response.occurrence, now: now));
        await _publishWidget();
        await _deliver();
        await _ignoreErrors(() => _refreshSummaryLater(now, _nowMs()));
      case ResponseKind.posponer:
        if (id == null) return;
        final snoozed = action(NotificationActionKind.posponer, reminderId: id);
        if (!await _remember(snoozed)) return;
        await _ignoreErrors(() async {
          await _snooze(
            _platform,
            _ledger,
            id,
            toInstant(now, _location).add(_delayFor(response)),
            texts,
            response,
            _typeOf(id),
          );
          await _store.write(ledgerKey, NoticeLedger.encode(_ledger));
        });
        await _deliver();
    }
  }

  void _openRequested(NotificationAction action) {
    if (_actions.hasListener) {
      _actions.add(action);
    } else {
      // Tocar (+) o el aviso varias veces estando bloqueado abre una sola vez.
      if (!action.needsAcknowledge && action.reminderId == null) {
        _openRequests.removeWhere((a) => a.kind == action.kind && a.reminderId == null);
      }
      _openRequests.add(action);
    }
    onOpenRequested?.call();
  }

  /// Guarda [action] como pendiente de confirmar. false si ya estaba
  /// confirmada (llegó dos veces).
  Future<bool> _remember(NotificationAction action) async {
    if (_acked.contains(action.id)) return false;
    // Primero lo que ya estaba guardado, así se entregan en orden de llegada.
    await _mergeStoredActions();
    _unacked[action.id] = action;
    await _persistActions();
    return true;
  }

  /// Entrega a los oyentes lo que todavía no recibieron.
  Future<void> _deliver() async {
    if (!_actions.hasListener) return;
    await _mergeStoredActions();
    final opens = List.of(_openRequests);
    _openRequests.clear();
    opens.forEach(_actions.add);
    for (final a in _unacked.values.toList()) {
      if (!_actions.hasListener) return;
      if (_delivered.add(a.id)) _actions.add(a);
    }
  }

  /// Suma lo guardado por otro isolate (Android: botones con Remi cerrado).
  Future<void> _mergeStoredActions() async {
    final List<NotificationAction> stored;
    try {
      stored = _decodeActions(await _store.read(pendingActionsKey));
    } catch (_) {
      return;
    }
    for (final a in stored) {
      if (!_acked.contains(a.id)) _unacked.putIfAbsent(a.id, () => a);
    }
  }

  /// Escribe lo pendiente de confirmar, combinado con lo que haya guardado.
  Future<void> _persistActions() async {
    await _mergeStoredActions();
    await _ignoreErrors(() => _unacked.isEmpty
        ? _store.delete(pendingActionsKey)
        : _store.write(pendingActionsKey, _encodeActions(_unacked.values)));
  }

  // --- Isolate de fondo (Android, botones con la app cerrada) ---------------

  /// Si Remi está abierto, le pasa [response] al isolate principal y espera
  /// que confirme. Devuelve false si no hay nadie (o no contestó a tiempo).
  /// [actionId] viaja con la respuesta: si los dos isolates la atienden (por
  /// una demora), queda una sola acción guardada.
  static Future<bool> forwardToRunningApp(
    ParsedResponse response, {
    Duration timeout = const Duration(seconds: 3),
    String? actionId,
  }) async {
    final port = IsolateNameServer.lookupPortByName(portName);
    if (port == null) return false;
    final reply = ReceivePort();
    try {
      port.send([response.encode(), reply.sendPort, ?actionId]);
      final ack = await reply.first.timeout(timeout, onTimeout: () => false);
      return ack == true;
    } catch (_) {
      return false;
    } finally {
      reply.close();
    }
  }

  /// Atiende un botón sin el isolate principal: guarda la acción para cuando
  /// se abra Remi y cancela o pospone usando el registro guardado.
  static Future<void> handleInBackground(
    ParsedResponse response, {
    required NotificationPlatform platform,
    required KeyValueStore store,
    NowFn clock = DateTime.now,
    NotificationTexts texts = const NotificationTexts(),
    String? actionId,
    WidgetPort? widget,
  }) async {
    final now = clock();
    final nowUtc = tz.TZDateTime.from(now, tz.UTC);
    final id = response.reminderId;
    NotificationAction action(NotificationActionKind kind) => NotificationAction(
          kind,
          reminderId: id,
          at: now,
          occurrence: response.occurrence,
          id: actionId ?? NotificationAction.newId(),
        );
    switch (response.kind) {
      case ResponseKind.hecho when id != null:
        await _storeAction(store, action(NotificationActionKind.hecho));
        final ledger = NoticeLedger.decode(await store.read(ledgerKey));
        await _cancelCurrent(
            platform, ledger, id, nowUtc.millisecondsSinceEpoch, response.occurrence);
        await store.write(ledgerKey, NoticeLedger.encode(ledger));
        final cache = SummaryCache(store, texts: texts);
        await _ignoreErrors(
            () => cache.markDone(id, occurrence: response.occurrence, now: now));
        await _publishTo(widget, cache, now);
      case ResponseKind.posponer when id != null:
        await _storeAction(store, action(NotificationActionKind.posponer));
        final ledger = NoticeLedger.decode(await store.read(ledgerKey));
        await _snooze(platform, ledger, id, nowUtc.add(_delayFor(response)), texts, response,
            ledgerTypeOf(ledger, id));
        await store.write(ledgerKey, NoticeLedger.encode(ledger));
      case ResponseKind.recordar8:
        final wall = nextAt(now, 8);
        await _scheduleSummaryLater(
          platform,
          store,
          SummaryCache(store, texts: texts),
          tz.TZDateTime.from(wall, tz.UTC),
          wall,
        );
      default:
        return;
    }
  }

  /// Agrega [action] a lo guardado sin pisar lo que ya había.
  static Future<void> _storeAction(KeyValueStore store, NotificationAction action) async {
    final pending = _decodeActions(await store.read(pendingActionsKey));
    if (pending.any((a) => a.id == action.id)) return;
    await store.write(pendingActionsKey, _encodeActions([...pending, action]));
  }

  // --- Piezas comunes a los dos isolates --------------------------------------

  static Future<void> _cancelCurrent(
    NotificationPlatform platform,
    Map<int, LedgerEntry> ledger,
    String reminderId,
    int nowMs,
    DateTime? occurrence,
  ) async {
    for (final id in currentOccurrenceIds(ledger, reminderId, nowMs, occurrence)) {
      try {
        await platform.cancel(id);
        ledger.remove(id);
      } catch (_) {
        // Queda en el registro y se reintenta al reprogramar.
      }
    }
  }

  static Future<void> _snooze(
    NotificationPlatform platform,
    Map<int, LedgerEntry> ledger,
    String reminderId,
    tz.TZDateTime at,
    NotificationTexts texts,
    ParsedResponse response,
    ReminderType? knownType,
  ) async {
    final id = NotificationIds.snoozeId(reminderId);
    final occurrence = response.occurrence;
    final type = response.medicine ? ReminderType.medicina : knownType;
    final text = texts.snoozed(medicine: response.medicine);
    final notice = Notice(
      id: id,
      at: at,
      title: text.title,
      body: text.body,
      payload: NotificationPayloads.view(reminderId, occurrence, response.medicine),
      style: NoticeStyle.snooze,
      reminderId: reminderId,
      current: true,
      occurrence: occurrence,
      reminderType: type,
    );
    if (ledger.containsKey(id)) await _ignoreErrors(() => platform.cancel(id));
    await platform.schedule(notice);
    ledger[id] = LedgerEntry.of(notice);
  }

  static Duration _delayFor(ParsedResponse response) =>
      response.medicine ? medicineSnoozeDelay : snoozeDelay;

  static Future<void> _scheduleSummaryLater(
    NotificationPlatform platform,
    KeyValueStore store,
    SummaryCache cache,
    tz.TZDateTime at,
    DateTime wall,
  ) async {
    final line = await cache.lineAt(wall);
    await _ignoreErrors(() => platform.cancel(NotificationIds.summaryLater));
    await platform.schedule(Notice(
      id: NotificationIds.summaryLater,
      at: at,
      title: NotificationTexts.summaryTitle,
      body: line,
      payload: NotificationPayloads.summary,
      style: NoticeStyle.summaryLater,
    ));
    await store.write(
      summaryLaterKey,
      _SummaryLater(at.millisecondsSinceEpoch, fnv1a32(line)).encode(),
    );
  }

  static String _encodeActions(Iterable<NotificationAction> actions) =>
      jsonEncode([for (final a in actions) a.toJson()]);

  /// Lee las acciones guardadas. Las de "Abrir" no se guardan; las de una
  /// versión sin ids reciben uno.
  static List<NotificationAction> _decodeActions(String? text) {
    if (text == null || text.isEmpty) return [];
    try {
      final json = jsonDecode(text);
      if (json is! List) return [];
      return [
        for (final item in json)
          if (NotificationAction.fromJson(item) case final a? when a.needsAcknowledge)
            a.id.isEmpty ? a.withId('v0-${fnv1a32(jsonEncode(item)).toRadixString(36)}') : a,
      ];
    } on FormatException {
      return [];
    }
  }
}

/// "Recordar a las 8:00" pendiente: instante y huella del texto.
class _SummaryLater {
  const _SummaryLater(this.atMs, this.fingerprint);

  final int atMs;
  final int fingerprint;

  String encode() => '$atMs|$fingerprint';

  static _SummaryLater? decode(String? text) {
    final parts = text?.split('|');
    if (parts == null || parts.length != 2) return null;
    final at = int.tryParse(parts[0]);
    final fp = int.tryParse(parts[1]);
    return at == null || fp == null ? null : _SummaryLater(at, fp);
  }
}

Future<void> _ignoreErrors(Future<void> Function() job) async {
  try {
    await job();
  } catch (_) {
    // Lo que falla aquí se reintenta en la próxima reprogramación.
  }
}

/// Botones "Hecho" y "Posponer 1 h" en Android cuando Remi no está en primer
/// plano: el plugin los entrega en un isolate de fondo. Se pasa a
/// `FlutterNotificationPlatform(backgroundHandler: ...)`.
@pragma('vm:entry-point')
Future<void> remiNotificationBackgroundHandler(NotificationResponse response) async {
  final parsed = parseNotificationResponse(
    actionId: response.actionId,
    payload: response.payload,
  );
  if (parsed == null) return;
  final actionId = NotificationAction.newId();
  if (await NotificationService.forwardToRunningApp(parsed, actionId: actionId)) return;
  DartPluginRegistrant.ensureInitialized();
  final platform = FlutterNotificationPlatform(
    backgroundHandler: remiNotificationBackgroundHandler,
  );
  await platform.initializeBackground();
  await NotificationService.handleInBackground(
    parsed,
    platform: platform,
    store: deviceNotifyStore(),
    actionId: actionId,
    widget: deviceWidgetPort(),
  );
}
