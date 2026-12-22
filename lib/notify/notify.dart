/// Avisos de Remi: notificaciones (Android y Windows), resumen del día y
/// escritorio de Windows (bandeja, inicio con Windows, tarea programada).
library;

export 'desktop_ports.dart'
    show
        LaunchAtLoginStartupPort,
        RunnerWindowPort,
        StartupPort,
        TrayManagerPort,
        TrayMenuEntry,
        TrayPort,
        WindowPort;
export 'desktop_shell.dart' show DesktopShell;
export 'device_store.dart' show deviceNotifyStore;
export 'launch_args.dart' show LaunchArgs;
export 'notification_action.dart' show NotificationAction, NotificationActionKind;
export 'notification_platform.dart'
    show FlutterNotificationPlatform, NotificationPermissions, NotificationPlatform;
export 'notification_service.dart'
    show NotificationService, RescheduleResult, remiNotificationBackgroundHandler;
export 'notification_texts.dart' show NotificationTexts;
export 'ports.dart' show KeyValueStore, MemoryKeyValueStore, NowFn;
export 'protected_file_store.dart'
    show DataProtector, DpapiDataProtector, ProtectedFileStore;
export 'secure_key_value_store.dart' show SecureKeyValueStore;
export 'summary_cache.dart' show SummaryCache;
export 'widget_port.dart' show HomeWidgetPort, WidgetPort, deviceWidgetPort;
export 'win32_native.dart' show HiddenProcessCommandRunner;
