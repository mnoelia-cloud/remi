// Dueño: líder. Une las piezas de cada agente (ver lib/app/remi_app.dart).
import 'package:flutter/widgets.dart';

import 'app/remi_app.dart';
import 'notify/notify.dart';

Future<void> main(List<String> args) async {
  WidgetsFlutterBinding.ensureInitialized();

  // Avisos: no lanza errores; sin permisos, Remi igual funciona.
  final notifications = NotificationService.forDevice();
  await notifications.init();

  // PC: bandeja, cerrar a la bandeja, inicio con Windows, resumen de las 00:00
  // y tarea programada de respaldo. [args] trae --resumen y --oculto.
  DesktopShell? shell;
  if (DesktopShell.isSupported) {
    shell = DesktopShell.forWindows(notifications: notifications);
    await shell.init(args);
  }

  runApp(RemiApp(notifications: notifications, shell: shell));
}
