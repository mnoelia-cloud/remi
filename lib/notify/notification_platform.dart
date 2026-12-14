// El plugin de notificaciones detrás de una interfaz pequeña: el servicio se
// prueba con una plataforma falsa y en la app usa flutter_local_notifications
// (configurado según el README de la versión 23.0.4 instalada).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../theme/tokens.dart';
import 'notification_action.dart';
import 'notification_plan.dart';
import 'notification_texts.dart';
import 'tray_icon_png.dart';

/// Permisos que Remi necesita para avisar a tiempo.
class NotificationPermissions {
  const NotificationPermissions({required this.notifications, required this.exactAlarms});

  static const granted = NotificationPermissions(notifications: true, exactAlarms: true);

  /// Puede mostrar notificaciones (Android 13+: POST_NOTIFICATIONS).
  final bool notifications;

  /// Puede usar alarmas exactas ("Alarmas y recordatorios" en Android). Sin
  /// esto los avisos pueden llegar con minutos de atraso.
  final bool exactAlarms;

  bool get allGranted => notifications && exactAlarms;

  @override
  String toString() =>
      'NotificationPermissions(notifications: $notifications, exactAlarms: $exactAlarms)';
}

typedef ResponseHandler = void Function(ParsedResponse response);

abstract interface class NotificationPlatform {
  /// Prepara el plugin y la base de zonas horarias. Devuelve la zona local.
  /// [onResponse] recibe los toques con la app abierta (en Windows, todos).
  Future<tz.Location> initialize(ResponseHandler onResponse);

  /// Vuelve a leer la zona horaria del sistema (por si cambió de país o de
  /// zona con Remi abierto). Requiere [initialize] antes.
  Future<tz.Location> localLocation();

  /// Prepara el plugin dentro del isolate de fondo de Android (botones
  /// "Hecho" y "Posponer 1 h" con la app cerrada).
  Future<void> initializeBackground();

  /// Android: la notificación que abrió la app, si la abrió una.
  Future<ParsedResponse?> launchResponse();

  /// Estado de los permisos. Con [request], los pide si faltan.
  Future<NotificationPermissions> permissions({bool request = false});

  /// Programa [notice] para `notice.at` (o la muestra ya si `at` es null).
  Future<void> schedule(Notice notice);

  /// Muestra [notice] ahora.
  Future<void> show(Notice notice);

  Future<void> cancel(int id);

  /// Ids programados de verdad, o null si la plataforma no lo puede decir.
  Future<Set<int>?> pendingIds();

  /// Abre los ajustes de notificaciones de Remi (Android).
  Future<void> openSettings();
}

/// Implementación real con flutter_local_notifications.
class FlutterNotificationPlatform implements NotificationPlatform {
  FlutterNotificationPlatform({
    FlutterLocalNotificationsPlugin? plugin,
    this.backgroundHandler,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  /// GUID del activador de notificaciones de Windows. Tiene que ser el mismo
  /// que `kToastActivatorClsid` en `windows/runner/single_instance.cpp`.
  static const String windowsGuid = 'eaa373c4-4615-4a51-8595-c5889cd877cb';

  /// AppUserModelID con el que Windows agrupa las notificaciones de Remi.
  static const String windowsAppUserModelId = 'RemiApp.Remi';

  static const String androidChannelId = 'remi_avisos';

  /// Icono pequeño (silueta blanca) en `android/app/src/main/res/drawable`.
  static const String androidSmallIcon = 'ic_stat_remi';

  /// Función de nivel superior con `@pragma('vm:entry-point')` para los botones
  /// de Android con la app cerrada (ver `remiNotificationBackgroundHandler`).
  final DidReceiveBackgroundNotificationResponseCallback? backgroundHandler;

  final FlutterLocalNotificationsPlugin _plugin;
  bool _exact = false;

  bool get _isAndroid => !kIsWeb && Platform.isAndroid;
  bool get _isWindows => !kIsWeb && Platform.isWindows;

  AndroidFlutterLocalNotificationsPlugin? get _android => _plugin
      .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  @override
  Future<tz.Location> initialize(ResponseHandler onResponse) async {
    tzdata.initializeTimeZones();
    final location = await _localLocation();
    tz.setLocalLocation(location);
    await _plugin.initialize(
      settings: await _settings(),
      onDidReceiveNotificationResponse: (response) {
        final parsed = parseNotificationResponse(
          actionId: response.actionId,
          payload: response.payload,
        );
        if (parsed != null) onResponse(parsed);
      },
      onDidReceiveBackgroundNotificationResponse: backgroundHandler,
    );
    if (_isAndroid) {
      await _android?.createNotificationChannel(const AndroidNotificationChannel(
        androidChannelId,
        NotificationTexts.channelName,
        description: NotificationTexts.channelDescription,
        importance: Importance.high,
      ));
      _exact = await _android?.canScheduleExactNotifications() ?? false;
    }
    return location;
  }

  @override
  Future<void> initializeBackground() async {
    await _plugin.initialize(
      settings: await _settings(),
      onDidReceiveBackgroundNotificationResponse: backgroundHandler,
    );
    if (_isAndroid) {
      _exact = await _android?.canScheduleExactNotifications() ?? false;
    }
  }

  Future<InitializationSettings> _settings() async => InitializationSettings(
        android: const AndroidInitializationSettings(androidSmallIcon),
        windows: _isWindows
            ? WindowsInitializationSettings(
                appName: NotificationTexts.appName,
                appUserModelId: windowsAppUserModelId,
                guid: windowsGuid,
                iconPath: await _windowsIconPath(),
              )
            : null,
      );

  /// Escribe el icono de las notificaciones de Windows (PNG propio) en la
  /// carpeta de soporte de la app y devuelve su ruta.
  Future<String?> _windowsIconPath() async {
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}${Platform.pathSeparator}remi_icono.png');
      final png = remiSkullPng(scale: 4);
      if (!await file.exists() || await file.length() != png.length) {
        await file.create(recursive: true);
        await file.writeAsBytes(png, flush: true);
      }
      return file.path;
    } catch (_) {
      return null; // Sin icono propio, Windows usa uno genérico.
    }
  }

  @override
  Future<tz.Location> localLocation() async {
    final location = await _localLocation();
    tz.setLocalLocation(location);
    return location;
  }

  Future<tz.Location> _localLocation() async {
    String? name;
    try {
      name = (await FlutterTimezone.getLocalTimezone()).identifier;
    } catch (_) {
      name = null;
    }
    return resolveLocalLocation(name, DateTime.now().timeZoneOffset);
  }

  @override
  Future<ParsedResponse?> launchResponse() async {
    // En Windows el toque llega por el callback normal al iniciar el plugin.
    if (!_isAndroid) return null;
    final details = await _plugin.getNotificationAppLaunchDetails();
    final response = details?.notificationResponse;
    if (details == null || !details.didNotificationLaunchApp || response == null) {
      return null;
    }
    return parseNotificationResponse(actionId: response.actionId, payload: response.payload);
  }

  @override
  Future<NotificationPermissions> permissions({bool request = false}) async {
    if (!_isAndroid) return NotificationPermissions.granted;
    final android = _android;
    if (android == null) {
      return const NotificationPermissions(notifications: false, exactAlarms: false);
    }
    var notifications = await android.areNotificationsEnabled() ?? false;
    if (!notifications && request) {
      notifications = await android.requestNotificationsPermission() ?? false;
    }
    var exact = await android.canScheduleExactNotifications() ?? false;
    if (!exact && request) {
      await android.requestExactAlarmsPermission();
      exact = await android.canScheduleExactNotifications() ?? false;
    }
    _exact = exact;
    return NotificationPermissions(notifications: notifications, exactAlarms: exact);
  }

  @override
  Future<void> schedule(Notice notice) async {
    final at = notice.at;
    if (at == null) return show(notice);
    await _plugin.zonedSchedule(
      id: notice.id,
      scheduledDate: at,
      notificationDetails: detailsFor(notice),
      androidScheduleMode: _exact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      title: notice.title,
      body: notice.body,
      payload: notice.payload,
    );
  }

  @override
  Future<void> show(Notice notice) => _plugin.show(
        id: notice.id,
        title: notice.title,
        body: notice.body,
        notificationDetails: detailsFor(notice),
        payload: notice.payload,
      );

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<Set<int>?> pendingIds() async {
    try {
      final pending = await _plugin.pendingNotificationRequests();
      return {for (final p in pending) p.id};
    } catch (_) {
      return null;
    }
  }

  @override
  Future<void> openSettings() async {
    if (_isAndroid) await _android?.openAppNotificationSettings();
  }

  /// Detalles de Android y Windows de [n]: botones, canal, visibilidad.
  @visibleForTesting
  static NotificationDetails detailsFor(Notice n) {
    final reminderId = n.reminderId;
    final reminderButtons = n.hasReminderButtons;
    // "Hecho", "Tomada", "Pagado", "Me pagó" o "Me lo devolvieron": cambia el
    // texto, no el id ni el payload del botón.
    final doneLabel = n.doneLabel;

    final androidActions = <AndroidNotificationAction>[
      if (reminderButtons && reminderId != null) ...[
        AndroidNotificationAction(AndroidActionIds.done, doneLabel),
        const AndroidNotificationAction(AndroidActionIds.snooze, NotificationTexts.snooze),
      ],
      if (n.style == NoticeStyle.summary || n.style == NoticeStyle.summaryLater)
        const AndroidNotificationAction(
          AndroidActionIds.open,
          NotificationTexts.open,
          showsUserInterface: true,
        ),
      if (n.style == NoticeStyle.summary)
        const AndroidNotificationAction(AndroidActionIds.remindAt8, NotificationTexts.remindAt8),
    ];

    final windowsActions = <WindowsAction>[
      if (reminderButtons && reminderId != null) ...[
        WindowsAction(
          content: doneLabel,
          arguments: NotificationPayloads.done(reminderId, n.occurrence),
        ),
        WindowsAction(
          content: NotificationTexts.snooze,
          arguments: NotificationPayloads.snooze(reminderId, n.occurrence),
        ),
      ],
      if (n.style == NoticeStyle.summary || n.style == NoticeStyle.summaryLater)
        const WindowsAction(content: NotificationTexts.open, arguments: NotificationPayloads.open),
      if (n.style == NoticeStyle.summary)
        const WindowsAction(
          content: NotificationTexts.remindAt8,
          arguments: NotificationPayloads.remindAt8,
        ),
    ];

    return NotificationDetails(
      android: AndroidNotificationDetails(
        androidChannelId,
        NotificationTexts.channelName,
        channelDescription: NotificationTexts.channelDescription,
        icon: androidSmallIcon,
        importance: Importance.high,
        priority: Priority.high,
        category: AndroidNotificationCategory.reminder,
        visibility: n.sensitive ? NotificationVisibility.private : NotificationVisibility.public,
        color: RemiColors.red,
        styleInformation: BigTextStyleInformation(n.body),
        actions: androidActions,
      ),
      windows: WindowsNotificationDetails(
        actions: windowsActions,
        duration: WindowsNotificationDuration.long,
        scenario: windowsActions.isEmpty ? null : WindowsNotificationScenario.reminder,
      ),
    );
  }
}
