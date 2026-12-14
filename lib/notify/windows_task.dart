// Tarea programada de respaldo (Windows): todos los días a las 00:00 abre
// Remi con `--resumen`. Con "ejecutar en cuanto sea posible"
// (StartWhenAvailable), si la PC estaba apagada a las 00:00 el resumen sale
// al encenderla. Si Remi ya está abierto, la segunda instancia le pasa el
// `--resumen` a la primera y se cierra.
import 'dart:io';

import 'notification_ids.dart';
import 'ports.dart';
import 'time_math.dart';

/// Nombre de la tarea en la raíz del Programador de tareas (crear carpetas
/// propias puede pedir permisos de administrador).
const String summaryTaskName = 'Remi - resumen diario';

/// Argumento con el que la tarea abre Remi.
const String summaryTaskArguments = '--resumen';

/// Escapa texto para XML.
String xmlEscape(String text) => text
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&apos;');

/// "AAAA-MM-DDTHH:MM:SS" sin zona: el Programador lo toma como hora local.
String taskDateTime(DateTime t) => wallKey(t);

/// XML (esquema 1.2 del Programador de tareas) de la tarea diaria.
///
/// - Disparador de calendario diario que empieza en la próxima medianoche
///   después de [now].
/// - `StartWhenAvailable`: si no pudo correr a su hora (PC apagada o
///   suspendida), corre en cuanto se pueda.
/// - Solo con la sesión del usuario iniciada (`InteractiveToken`) y sin
///   privilegios elevados (`LeastPrivilege`): Remi muestra una notificación en
///   su escritorio.
/// - Sin límite de tiempo (`PT0S`): si la tarea es la que abrió Remi, Remi se
///   queda en la bandeja.
/// - Funciona con batería y sin red.
String buildSummaryTaskXml({
  required String executablePath,
  required DateTime now,
  String? userId,
  String arguments = summaryTaskArguments,
  String? workingDirectory,
}) {
  final start = taskDateTime(nextMidnight(now));
  final dir = workingDirectory ?? _parentDir(executablePath);
  final principalUser =
      userId == null || userId.isEmpty ? '' : '      <UserId>${xmlEscape(userId)}</UserId>\n';
  return '<?xml version="1.0" encoding="UTF-16"?>\n'
      '<Task version="1.2" xmlns="http://schemas.microsoft.com/windows/2004/02/mit/task">\n'
      '  <RegistrationInfo>\n'
      '    <Author>Remi</Author>\n'
      '    <Description>Muestra el resumen del día de Remi a las 00:00, '
      'o al encender la PC si estaba apagada.</Description>\n'
      '  </RegistrationInfo>\n'
      '  <Triggers>\n'
      '    <CalendarTrigger>\n'
      '      <StartBoundary>$start</StartBoundary>\n'
      '      <Enabled>true</Enabled>\n'
      '      <ScheduleByDay>\n'
      '        <DaysInterval>1</DaysInterval>\n'
      '      </ScheduleByDay>\n'
      '    </CalendarTrigger>\n'
      '  </Triggers>\n'
      '  <Principals>\n'
      '    <Principal id="Author">\n'
      '$principalUser'
      '      <LogonType>InteractiveToken</LogonType>\n'
      '      <RunLevel>LeastPrivilege</RunLevel>\n'
      '    </Principal>\n'
      '  </Principals>\n'
      '  <Settings>\n'
      '    <MultipleInstancesPolicy>Parallel</MultipleInstancesPolicy>\n'
      '    <DisallowStartIfOnBatteries>false</DisallowStartIfOnBatteries>\n'
      '    <StopIfGoingOnBatteries>false</StopIfGoingOnBatteries>\n'
      '    <AllowHardTerminate>true</AllowHardTerminate>\n'
      '    <StartWhenAvailable>true</StartWhenAvailable>\n'
      '    <RunOnlyIfNetworkAvailable>false</RunOnlyIfNetworkAvailable>\n'
      '    <IdleSettings>\n'
      '      <StopOnIdleEnd>false</StopOnIdleEnd>\n'
      '      <RestartOnIdle>false</RestartOnIdle>\n'
      '    </IdleSettings>\n'
      '    <AllowStartOnDemand>true</AllowStartOnDemand>\n'
      '    <Enabled>true</Enabled>\n'
      '    <Hidden>false</Hidden>\n'
      '    <RunOnlyIfIdle>false</RunOnlyIfIdle>\n'
      '    <WakeToRun>false</WakeToRun>\n'
      '    <ExecutionTimeLimit>PT0S</ExecutionTimeLimit>\n'
      '    <Priority>7</Priority>\n'
      '  </Settings>\n'
      '  <Actions Context="Author">\n'
      '    <Exec>\n'
      // Entre comillas: la ruta puede tener espacios ("Program Files").
      '      <Command>${xmlEscape('"$executablePath"')}</Command>\n'
      '      <Arguments>${xmlEscape(arguments)}</Arguments>\n'
      '      <WorkingDirectory>${xmlEscape(dir)}</WorkingDirectory>\n'
      '    </Exec>\n'
      '  </Actions>\n'
      '</Task>\n';
}

/// Carpeta de una ruta de Windows ("C:\a\remi.exe" → "C:\a").
String _parentDir(String path) {
  final cut = path.lastIndexOf(RegExp(r'[\\/]'));
  return cut <= 0 ? path : path.substring(0, cut);
}

/// UTF-16 little-endian con BOM, como espera `schtasks /XML`.
List<int> encodeUtf16LeWithBom(String text) {
  final out = <int>[0xFF, 0xFE];
  for (final unit in text.codeUnits) {
    out
      ..add(unit & 0xFF)
      ..add(unit >> 8);
  }
  return out;
}

/// Escribe un archivo temporal y devuelve su ruta.
typedef TempFileWriter = Future<String> Function(List<int> bytes);

/// Borra un archivo temporal (sin fallar si no existe).
typedef TempFileDeleter = Future<void> Function(String path);

/// Registra y quita la tarea con `schtasks.exe` (a través de [CommandRunner],
/// así las pruebas no tocan el Programador de tareas real). En la app se usa
/// `HiddenProcessCommandRunner`, que no muestra una consola.
class SummaryTaskScheduler {
  SummaryTaskScheduler({
    required this._runner,
    required this._store,
    required this.executablePath,
    this.userId,
    this._clock = DateTime.now,
    TempFileWriter? writeTemp,
    TempFileDeleter? deleteTemp,
    String? schtasksPath,
  })  : _writeTemp = writeTemp ?? _writeSystemTemp,
        _deleteTemp = deleteTemp ?? _deleteFile,
        schtasksPath = schtasksPath ?? defaultSchtasksPath();

  /// Huella de la última tarea registrada (ruta, usuario, argumentos).
  static const String registeredKey = 'remi.notify.tarea';

  final CommandRunner _runner;
  final KeyValueStore _store;
  final NowFn _clock;
  final TempFileWriter _writeTemp;
  final TempFileDeleter _deleteTemp;

  final String executablePath;
  final String? userId;
  final String schtasksPath;

  /// `C:\Windows\System32\schtasks.exe` (ruta completa: no depende del PATH).
  static String defaultSchtasksPath() {
    final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
    return '$root\\System32\\schtasks.exe';
  }

  /// Usuario actual como "DOMINIO\usuario" (o null si no se sabe).
  static String? currentUserId() {
    final env = Platform.environment;
    final user = env['USERNAME'];
    if (user == null || user.isEmpty) return null;
    final domain = env['USERDOMAIN'];
    return domain == null || domain.isEmpty ? user : '$domain\\$user';
  }

  List<String> createArgs(String xmlPath) =>
      ['/Create', '/TN', summaryTaskName, '/XML', xmlPath, '/F'];

  List<String> queryArgs() => ['/Query', '/TN', summaryTaskName];

  List<String> deleteArgs() => ['/Delete', '/TN', summaryTaskName, '/F'];

  /// Huella de la tarea sin la fecha de inicio (que cambia cada día).
  String fingerprint() => fnv1a32(buildSummaryTaskXml(
        executablePath: executablePath,
        now: DateTime(2000),
        userId: userId,
      )).toRadixString(16);

  /// Deja la tarea registrada. Si ya existe y es la misma (misma ruta de
  /// Remi), no la toca: reescribirla al abrir Remi podría perder una ejecución
  /// pendiente de "en cuanto sea posible". Devuelve true si quedó registrada.
  Future<bool> ensureRegistered() async {
    final stored = await _store.read(registeredKey);
    if (stored == fingerprint()) {
      final query = await _runner.run(schtasksPath, queryArgs());
      if (query.ok) return true;
    }
    return register();
  }

  /// Registra (o reemplaza) la tarea.
  Future<bool> register() async {
    final xml = buildSummaryTaskXml(
      executablePath: executablePath,
      now: _clock(),
      userId: userId,
    );
    final path = await _writeTemp(encodeUtf16LeWithBom(xml));
    try {
      final result = await _runner.run(schtasksPath, createArgs(path));
      if (!result.ok) return false;
      await _store.write(registeredKey, fingerprint());
      return true;
    } finally {
      await _deleteTemp(path);
    }
  }

  /// Quita la tarea (por ejemplo, si la persona desactiva el resumen).
  Future<bool> unregister() async {
    final result = await _runner.run(schtasksPath, deleteArgs());
    await _store.delete(registeredKey);
    return result.ok;
  }

  static Future<String> _writeSystemTemp(List<int> bytes) async {
    final dir = await Directory.systemTemp.createTemp('remi_tarea_');
    final file = File('${dir.path}${Platform.pathSeparator}tarea.xml');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }

  static Future<void> _deleteFile(String path) async {
    try {
      final file = File(path);
      final dir = file.parent;
      if (await file.exists()) await file.delete();
      if (dir.path.contains('remi_tarea_') && await dir.exists()) {
        await dir.delete();
      }
    } catch (_) {
      // Es un temporal: si no se puede borrar, Windows lo limpia después.
    }
  }
}
