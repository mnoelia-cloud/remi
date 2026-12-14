# Ejecuta Flutter con un entorno FIJO. Úsalo siempre en lugar de llamar a flutter directo.
#
# Por qué: los hooks nativos (sqlite3 y cnativeapi, que usan tray_manager y
# launch_at_startup) guardan su compilación en caché según PATH, TEMP, TMP y otras
# variables. Si cada agente llama a flutter con un PATH distinto, la caché no sirve
# y cnativeapi se vuelve a compilar con MSVC (unos 4 minutos) en cada prueba.
#
# Uso (PowerShell, desde la carpeta del proyecto):
#   & .\tool\flutter.ps1 test test/ui
#   & .\tool\flutter.ps1 analyze lib/ui test/ui
# Uso (Bash):
#   powershell -NoProfile -ExecutionPolicy Bypass -File tool/flutter.ps1 test test/ui
#
# Rutas: por defecto, Flutter y el Android SDK en %USERPROFILE%\dev. Para otra
# PC, define REMI_FLUTTER_ROOT, REMI_ANDROID_HOME o REMI_JAVA_HOME.

$flutterRoot = if ($env:REMI_FLUTTER_ROOT) { $env:REMI_FLUTTER_ROOT } else { Join-Path $env:USERPROFILE 'dev\flutter' }
$androidHome = if ($env:REMI_ANDROID_HOME) { $env:REMI_ANDROID_HOME } else { Join-Path $env:USERPROFILE 'dev\android-sdk' }
$javaHome = if ($env:REMI_JAVA_HOME) { $env:REMI_JAVA_HOME } else { 'C:\Program Files\Microsoft\jdk-17.0.21.103-hotspot' }
$projectRoot = Split-Path $PSScriptRoot -Parent

$env:Path = @(
  (Join-Path $flutterRoot 'bin'),
  'C:\Program Files\Git\cmd',
  (Join-Path $javaHome 'bin'),
  'C:\WINDOWS\system32',
  'C:\WINDOWS',
  'C:\WINDOWS\System32\Wbem',
  'C:\WINDOWS\System32\WindowsPowerShell\v1.0\'
) -join ';'
$env:PATHEXT = '.COM;.EXE;.BAT;.CMD;.VBS;.VBE;.JS;.JSE;.WSF;.WSH;.MSC;.CPL'
$env:TEMP = Join-Path $env:USERPROFILE 'AppData\Local\Temp'
$env:TMP = $env:TEMP
$env:JAVA_HOME = $javaHome
$env:ANDROID_HOME = $androidHome

Set-Location $projectRoot
# "tool/flutter.ps1 dart run build_runner ..." llama a dart con el mismo entorno.
if ($args.Count -gt 0 -and $args[0] -eq 'dart') {
  $rest = @($args | Select-Object -Skip 1)
  & (Join-Path $flutterRoot 'bin\dart.bat') @rest
} else {
  & (Join-Path $flutterRoot 'bin\flutter.bat') @args
}
exit $LASTEXITCODE
