import '../sync/merge.dart';

export '../sync/merge.dart'
    show SyncRow, SyncKind, kSyncFields, mergeRows, kMaxPhotoBase64Length, kMaxSyncTextLength;

/// Resultado de [SyncStore.applyRows].
class SyncApplyResult {
  const SyncApplyResult({required this.sent, required this.applied});

  /// Filas que llegaron para aplicar.
  final int sent;

  /// Filas que cambiaron algo aquí (nuevas o con algún campo más reciente).
  /// Aplicar dos veces lo mismo da 0 la segunda vez.
  final int applied;

  @override
  String toString() => 'SyncApplyResult(sent: $sent, applied: $applied)';
}

/// Lo que la sincronización y el respaldo necesitan de un dispositivo: leer y
/// aplicar filas de recordatorios, personas, pagos, tomas y fotos (con sus
/// lápidas). No incluye las preferencias locales ni los dispositivos. Lo implementan
/// `DriftReminderRepository` e `InMemoryReminderRepository` (como parte de
/// `RemiStore`).
abstract interface class SyncStore {
  /// Último sello visto por dispositivo: `originDevice` → sello más alto de las
  /// filas cuyo último cambio hizo ese dispositivo (borradas incluidas).
  Future<Map<String, int>> versionVector();

  /// Filas que hay que mandar al otro lado. **Siempre devuelve todas** (como
  /// [exportAll]) y [vector] no filtra: un vector hecho con sellos de reloj mezcla
  /// los relojes de los dos equipos y puede dejar cambios sin mandar para siempre
  /// (reloj adelantado, restaurar un respaldo con ediciones pendientes). A la
  /// escala de Remi (una persona, cientos de filas) mandar todo es barato y
  /// aplicar es idempotente: el otro lado solo cambia lo que de verdad es más
  /// nuevo ([SyncApplyResult.applied]). El parámetro se conserva por el contrato.
  Future<List<SyncRow>> rowsNewerThan(Map<String, int> vector);

  /// Fusiona [rows] con lo guardado (campo por campo, ver `mergeRows`) en **una
  /// sola transacción** y avisa a los `watch`. Si una fila no es válida lanza
  /// [FormatException] y no se guarda nada. Después recalcula el estado de las
  /// deudas tocadas: si contradice su saldo, manda el saldo.
  Future<SyncApplyResult> applyRows(List<SyncRow> rows);

  /// Todas las filas, **con las fotos** (para el respaldo).
  Future<List<SyncRow>> exportAll();

  // ---- Fotos aparte (fase 5, protocolo 2) ----
  //
  // Las fotos son inmutables y pesadas: se mandan solo las que al otro le faltan.
  // Una foto viva = una fila `SyncKind.attachment` con `deleted == false`. Las
  // lápidas de fotos no llevan contenido y viajan con las demás filas.

  /// Como [exportAll], pero sin las fotos vivas (sí con las lápidas de fotos).
  Future<List<SyncRow>> rowsWithoutPhotos();

  /// Ids de las fotos vivas que hay aquí, ordenados.
  Future<List<String>> photoIds();

  /// Filas completas de las fotos vivas pedidas, en el orden de [ids]; los ids
  /// desconocidos o borrados se omiten. Se pueden pedir de a una para no tener
  /// todas en memoria. Se aplican con [applyRows] como cualquier fila.
  Future<List<SyncRow>> photoRows(Iterable<String> ids);
}

/// Una fila de foto con contenido.
bool isLivePhotoRow(SyncRow row) =>
    row.kind == SyncKind.attachment && row.fields['deleted'] != true;

/// Lo común de los dos repositorios para armar la respuesta de [SyncStore].
Map<String, int> versionVectorOf(Iterable<SyncRow> rows) {
  final v = <String, int>{};
  for (final r in rows) {
    final s = r.updatedAt;
    if (s > (v[r.originDevice] ?? -1)) v[r.originDevice] = s;
  }
  return v;
}

/// Ver [SyncStore.rowsNewerThan]: se manda todo; [vector] no filtra.
List<SyncRow> rowsNewerThanOf(Iterable<SyncRow> rows, Map<String, int> vector) => List.of(rows);

/// Recorta los sellos más de 5 minutos en el futuro de [now] (también los
/// propios): un reloj mal puesto no debe viajar ni ganar para siempre.
List<SyncRow> clampRows(Iterable<SyncRow> rows, DateTime now) =>
    [for (final r in rows) mergeRows(r, r, now: now)];

/// Une las filas de [rows] que son la misma (mismo tipo e id), ya en forma
/// canónica; así cada una se aplica una sola vez. Orden estable.
List<SyncRow> foldIncoming(Iterable<SyncRow> rows, SyncRow Function(SyncRow) canonical, DateTime now) {
  final byKey = <String, SyncRow>{};
  for (final raw in rows) {
    final row = canonical(raw);
    final key = '${row.kind.name}:${row.id}';
    final prev = byKey[key];
    byKey[key] = prev == null ? row : mergeRows(prev, row, now: now);
  }
  return byKey.values.toList();
}
