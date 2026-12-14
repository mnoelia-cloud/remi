// Llamadas directas a Windows con dart:ffi (sin paquetes extra):
// - DPAPI (CryptProtectData / CryptUnprotectData) para cifrar el archivo de
//   los avisos con la cuenta de Windows de la persona;
// - MoveFileExW para reemplazar ese archivo de una sola vez;
// - CreateProcessW con CREATE_NO_WINDOW para correr schtasks.exe sin que
//   aparezca una consola, ni por un instante.
// Las bibliotecas se cargan recién al usarlas: importar este archivo en otra
// plataforma (o en las pruebas) no hace nada.
import 'dart:ffi';
import 'dart:typed_data';

import 'ports.dart';

/// Arma una línea de comandos de Windows con las reglas de
/// `CommandLineToArgvW` (las que usan schtasks.exe y casi todos los programas).
String windowsCommandLine(List<String> args) => args.map(quoteWindowsArg).join(' ');

/// Pone comillas a [arg] solo si hace falta, escapando comillas y barras
/// invertidas finales.
String quoteWindowsArg(String arg) {
  if (arg.isNotEmpty && !arg.contains(RegExp(r'[ \t\n\v"]'))) return arg;
  final out = StringBuffer('"');
  var backslashes = 0;
  for (final unit in arg.codeUnits) {
    if (unit == 0x5C) {
      backslashes++;
      continue;
    }
    if (unit == 0x22) {
      out.write(r'\' * (backslashes * 2 + 1));
      out.writeCharCode(unit);
    } else {
      out.write(r'\' * backslashes);
      out.writeCharCode(unit);
    }
    backslashes = 0;
  }
  out
    ..write(r'\' * (backslashes * 2))
    ..write('"');
  return out.toString();
}

/// Error de DPAPI (sin detalles: no hay nada útil que registrar).
class DpapiException implements Exception {
  const DpapiException(this.operation);
  final String operation;
  @override
  String toString() => 'DpapiException($operation)';
}

/// Cifra [data] con DPAPI para la cuenta actual de Windows. [entropy] es un
/// secreto extra de la app (otra app de la misma cuenta no lo descifra sin él).
Uint8List dpapiProtect(Uint8List data, {Uint8List? entropy}) {
  final input = _blobOf(data);
  final Pointer<_DataBlob> extra = entropy == null ? nullptr : _blobOf(entropy);
  final output = _alloc<_DataBlob>(sizeOf<_DataBlob>());
  try {
    final ok = _cryptProtectData(
        input, nullptr, extra, nullptr, nullptr, _cryptProtectUiForbidden, output);
    if (ok == 0) throw const DpapiException('protect');
    return Uint8List.fromList(output.ref.pbData.asTypedList(output.ref.cbData));
  } finally {
    _freeLocal(output.ref.pbData);
    _freeBlob(input, wipe: true);
    if (extra.address != 0) _freeBlob(extra);
    _free(output);
  }
}

/// Descifra lo que cifró [dpapiProtect] (con la misma [entropy]). Devuelve
/// null si no se puede: archivo dañado, de otra cuenta o de otra PC.
Uint8List? dpapiUnprotect(Uint8List data, {Uint8List? entropy}) {
  if (data.isEmpty) return null;
  final input = _blobOf(data);
  final Pointer<_DataBlob> extra = entropy == null ? nullptr : _blobOf(entropy);
  final output = _alloc<_DataBlob>(sizeOf<_DataBlob>());
  try {
    final ok = _cryptUnprotectData(
        input, nullptr, extra, nullptr, nullptr, _cryptProtectUiForbidden, output);
    if (ok == 0) return null;
    final plain = output.ref.pbData.asTypedList(output.ref.cbData);
    final copy = Uint8List.fromList(plain);
    plain.fillRange(0, plain.length, 0);
    return copy;
  } finally {
    _freeLocal(output.ref.pbData);
    _freeBlob(input);
    if (extra.address != 0) _freeBlob(extra);
    _free(output);
  }
}

/// Reemplaza [to] con [from] en una sola operación (MoveFileExW con
/// MOVEFILE_REPLACE_EXISTING y MOVEFILE_WRITE_THROUGH). Devuelve false si
/// Windows no pudo.
bool replaceFileAtomically(String from, String to) {
  final a = _wide(from);
  final b = _wide(to);
  try {
    return _moveFileEx(a, b, _movefileReplaceExisting | _movefileWriteThrough) != 0;
  } finally {
    _free(a);
    _free(b);
  }
}

/// [CommandRunner] de Windows que crea el proceso con CREATE_NO_WINDOW: un
/// programa de consola (schtasks.exe) corre sin mostrar ninguna ventana.
/// Espera sin bloquear la interfaz (revisa cada [pollEvery]). No captura la
/// salida: Remi solo mira el código de salida.
class HiddenProcessCommandRunner implements CommandRunner {
  const HiddenProcessCommandRunner({
    this.timeout = const Duration(seconds: 30),
    this.pollEvery = const Duration(milliseconds: 25),
  });

  final Duration timeout;
  final Duration pollEvery;

  @override
  Future<CommandResult> run(String executable, List<String> arguments) async {
    final application = _wide(executable);
    final commandLine = _wide(windowsCommandLine([executable, ...arguments]));
    final startup = _alloc<_StartupInfo>(sizeOf<_StartupInfo>());
    final info = _alloc<_ProcessInformation>(sizeOf<_ProcessInformation>());
    final exitCode = _alloc<Uint32>(sizeOf<Uint32>());
    try {
      startup.ref
        ..cb = sizeOf<_StartupInfo>()
        ..dwFlags = _startfUseShowWindow
        ..wShowWindow = _swHide;
      final created = _createProcess(application, commandLine, nullptr, nullptr, 0,
          _createNoWindow, nullptr, nullptr, startup, info);
      if (created == 0) return const CommandResult(-1);
      final process = info.ref.hProcess;
      _closeHandle(info.ref.hThread);
      try {
        final deadline = DateTime.now().add(timeout);
        while (true) {
          final wait = _waitForSingleObject(process, 0);
          if (wait == _waitObject0) break;
          if (wait != _waitTimeout || DateTime.now().isAfter(deadline)) {
            _terminateProcess(process, 1);
            return const CommandResult(-1);
          }
          await Future<void>.delayed(pollEvery);
        }
        if (_getExitCodeProcess(process, exitCode) == 0) return const CommandResult(-1);
        return CommandResult(exitCode.value);
      } finally {
        _closeHandle(process);
      }
    } finally {
      _free(application);
      _free(commandLine);
      _free(startup);
      _free(info);
      _free(exitCode);
    }
  }
}

// --- Estructuras de Windows ---------------------------------------------------

final class _DataBlob extends Struct {
  @Uint32()
  external int cbData;
  external Pointer<Uint8> pbData;
}

final class _StartupInfo extends Struct {
  @Uint32()
  external int cb;
  external Pointer<Uint16> lpReserved;
  external Pointer<Uint16> lpDesktop;
  external Pointer<Uint16> lpTitle;
  @Uint32()
  external int dwX;
  @Uint32()
  external int dwY;
  @Uint32()
  external int dwXSize;
  @Uint32()
  external int dwYSize;
  @Uint32()
  external int dwXCountChars;
  @Uint32()
  external int dwYCountChars;
  @Uint32()
  external int dwFillAttribute;
  @Uint32()
  external int dwFlags;
  @Uint16()
  external int wShowWindow;
  @Uint16()
  external int cbReserved2;
  external Pointer<Uint8> lpReserved2;
  @IntPtr()
  external int hStdInput;
  @IntPtr()
  external int hStdOutput;
  @IntPtr()
  external int hStdError;
}

final class _ProcessInformation extends Struct {
  @IntPtr()
  external int hProcess;
  @IntPtr()
  external int hThread;
  @Uint32()
  external int dwProcessId;
  @Uint32()
  external int dwThreadId;
}

const int _lptr = 0x0040; // LMEM_FIXED | LMEM_ZEROINIT
const int _cryptProtectUiForbidden = 0x1;
const int _movefileReplaceExisting = 0x1;
const int _movefileWriteThrough = 0x8;
const int _createNoWindow = 0x08000000;
const int _startfUseShowWindow = 0x1;
const int _swHide = 0;
const int _waitObject0 = 0;
const int _waitTimeout = 0x102;

// --- Funciones (se cargan al primer uso) -------------------------------------

final DynamicLibrary _kernel32 = DynamicLibrary.open('kernel32.dll');
final DynamicLibrary _crypt32 = DynamicLibrary.open('crypt32.dll');

final _localAlloc = _kernel32.lookupFunction<Pointer<Void> Function(Uint32, IntPtr),
    Pointer<Void> Function(int, int)>('LocalAlloc');

final _localFree = _kernel32.lookupFunction<Pointer<Void> Function(Pointer<Void>),
    Pointer<Void> Function(Pointer<Void>)>('LocalFree');

final _cryptProtectData = _crypt32.lookupFunction<
    Int32 Function(Pointer<_DataBlob>, Pointer<Uint16>, Pointer<_DataBlob>, Pointer<Void>,
        Pointer<Void>, Uint32, Pointer<_DataBlob>),
    int Function(Pointer<_DataBlob>, Pointer<Uint16>, Pointer<_DataBlob>, Pointer<Void>,
        Pointer<Void>, int, Pointer<_DataBlob>)>('CryptProtectData');

final _cryptUnprotectData = _crypt32.lookupFunction<
    Int32 Function(Pointer<_DataBlob>, Pointer<Pointer<Uint16>>, Pointer<_DataBlob>,
        Pointer<Void>, Pointer<Void>, Uint32, Pointer<_DataBlob>),
    int Function(Pointer<_DataBlob>, Pointer<Pointer<Uint16>>, Pointer<_DataBlob>,
        Pointer<Void>, Pointer<Void>, int, Pointer<_DataBlob>)>('CryptUnprotectData');

final _moveFileEx = _kernel32.lookupFunction<
    Int32 Function(Pointer<Uint16>, Pointer<Uint16>, Uint32),
    int Function(Pointer<Uint16>, Pointer<Uint16>, int)>('MoveFileExW');

final _createProcess = _kernel32.lookupFunction<
    Int32 Function(Pointer<Uint16>, Pointer<Uint16>, Pointer<Void>, Pointer<Void>, Int32,
        Uint32, Pointer<Void>, Pointer<Uint16>, Pointer<_StartupInfo>,
        Pointer<_ProcessInformation>),
    int Function(Pointer<Uint16>, Pointer<Uint16>, Pointer<Void>, Pointer<Void>, int, int,
        Pointer<Void>, Pointer<Uint16>, Pointer<_StartupInfo>,
        Pointer<_ProcessInformation>)>('CreateProcessW');

final _waitForSingleObject = _kernel32.lookupFunction<Uint32 Function(IntPtr, Uint32),
    int Function(int, int)>('WaitForSingleObject');

final _getExitCodeProcess = _kernel32.lookupFunction<
    Int32 Function(IntPtr, Pointer<Uint32>),
    int Function(int, Pointer<Uint32>)>('GetExitCodeProcess');

final _terminateProcess = _kernel32.lookupFunction<Int32 Function(IntPtr, Uint32),
    int Function(int, int)>('TerminateProcess');

final _closeHandle =
    _kernel32.lookupFunction<Int32 Function(IntPtr), int Function(int)>('CloseHandle');

// --- Memoria -------------------------------------------------------------------

Pointer<T> _alloc<T extends NativeType>(int bytes) {
  final p = _localAlloc(_lptr, bytes < 1 ? 1 : bytes);
  if (p.address == 0) throw StateError('Sin memoria');
  return p.cast<T>();
}

void _free(Pointer<NativeType> p) {
  if (p.address != 0) _localFree(p.cast<Void>());
}

/// Libera memoria que reservó Windows (la salida de DPAPI).
void _freeLocal(Pointer<NativeType> p) => _free(p);

Pointer<_DataBlob> _blobOf(Uint8List bytes) {
  final blob = _alloc<_DataBlob>(sizeOf<_DataBlob>());
  final data = _alloc<Uint8>(bytes.length);
  data.asTypedList(bytes.length).setAll(0, bytes);
  blob.ref
    ..cbData = bytes.length
    ..pbData = data;
  return blob;
}

void _freeBlob(Pointer<_DataBlob> blob, {bool wipe = false}) {
  final data = blob.ref.pbData;
  if (wipe && data.address != 0) {
    data.asTypedList(blob.ref.cbData).fillRange(0, blob.ref.cbData, 0);
  }
  _free(data);
  _free(blob);
}

/// Texto UTF-16 terminado en cero, como piden las funciones "W".
Pointer<Uint16> _wide(String text) {
  final units = text.codeUnits;
  final p = _alloc<Uint16>((units.length + 1) * 2);
  p.asTypedList(units.length + 1)
    ..setAll(0, units)
    ..[units.length] = 0;
  return p;
}
