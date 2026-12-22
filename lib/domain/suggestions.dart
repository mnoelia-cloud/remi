// Sugerencias (fase 4). Funciones puras. Dueño: data-engineer.
//
// Descartadas ("No, gracias"): se guarda la [Suggestion.key] en `SettingsStore`
// (clave [kSettingDismissedSuggestions], con [encodeDismissed]) y no vuelve:
// - "mensual": la clave sale del tipo y el título, así que no vuelve a
//   sugerirse para ese título y tipo (si cambia el título, es otra).
// - "vencidoViejo": la clave sale del recordatorio y su fecha; si se pospone y
//   vuelve a quedar viejo, se puede sugerir otra vez.
import 'models.dart';
import 'recurrence.dart';

enum SuggestionKind { mensual, vencidoViejo }

class Suggestion {
  const Suggestion({required this.key, required this.kind, required this.reminderIds});

  /// Estable entre ejecuciones; no contiene el título en claro.
  final String key;
  final SuggestionKind kind;

  /// El primero es aquel sobre el que se actúa; en "mensual" siguen los demás
  /// del mismo título, del más nuevo al más viejo.
  final List<String> reminderIds;

  @override
  String toString() => 'Suggestion(${kind.name}, ${reminderIds.length})';
}

const String kSettingDismissedSuggestions = 'sugerencias_descartadas';

/// Días vencido a partir de los cuales (sin contarlos) es un "vencido viejo".
const int kOldOverdueDays = 14;

/// Las claves descartadas, para guardarlas como texto.
String encodeDismissed(Set<String> keys) => (keys.toList()..sort()).join('\n');

Set<String> decodeDismissed(String? text) => {
      for (final line in (text ?? '').split('\n'))
        if (line.trim().isNotEmpty) line.trim(),
    };

/// Sugerencias para [all]: primero los vencidos viejos (del más viejo al más
/// nuevo) y después los "hacerlo mensual".
///
/// - "vencidoViejo": activos vencidos hace más de [kOldOverdueDays] días; una
///   por recordatorio.
/// - "mensual": mismo tipo y título (sin mayúsculas, tildes ni espacios de más),
///   sin repetición, en 3 meses calendario seguidos con el día del mes a ±3 del
///   más nuevo (en un mes corto vale el último día). Cuentan activos y hechos,
///   no borrados ni archivados. No se sugiere si ya hay uno igual que se repite,
///   ni si la racha de meses terminó antes del mes pasado.
List<Suggestion> suggestionsFor(List<Reminder> all, DateTime now, {Set<String> dismissed = const {}}) {
  final out = <Suggestion>[];

  final old = [
    for (final r in all)
      if (r.isActive && _daysBetween(r.due, now) > kOldOverdueDays) r,
  ]..sort((a, b) {
      final c = a.due.compareTo(b.due);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
  for (final r in old) {
    final key = 'vencido:${r.id}:${r.due.year}-${r.due.month}-${r.due.day}';
    if (!dismissed.contains(key)) {
      out.add(Suggestion(key: key, kind: SuggestionKind.vencidoViejo, reminderIds: [r.id]));
    }
  }

  final groups = <String, List<Reminder>>{};
  for (final r in all) {
    if (r.deleted || r.status == ReminderStatus.archivado) continue;
    final title = _normalize(r.title);
    if (title.isEmpty) continue;
    groups.putIfAbsent('${r.type.name}|$title', () => []).add(r);
  }
  final names = groups.keys.toList()..sort();
  for (final name in names) {
    final group = groups[name]!;
    if (group.length < 3 || group.any((r) => r.repeat.repeats)) continue;
    final key = 'mensual:${_hash(name)}';
    if (dismissed.contains(key)) continue;
    group.sort((a, b) {
      final c = b.seriesDue.compareTo(a.seriesDue);
      return c != 0 ? c : a.id.compareTo(b.id);
    });
    if (!_threeMonths(group, now)) continue;
    final target = group.firstWhere((r) => r.isActive, orElse: () => group.first);
    out.add(Suggestion(
      key: key,
      kind: SuggestionKind.mensual,
      reminderIds: List.unmodifiable([
        target.id,
        for (final r in group)
          if (r.id != target.id) r.id,
      ]),
    ));
  }
  return out;
}

/// Lo que hay que guardar (con `ReminderRepository.save`) al aceptar "hacerlo
/// mensual" sobre [r], el primero de la sugerencia.
///
/// Si está activo, el mismo recordatorio repitiéndose cada mes. Si ya está
/// hecho, uno nuevo (con [newId]) en el primer día igual de un mes, de hoy en
/// adelante.
Reminder applyMonthly(Reminder r, DateTime now, {required String Function() newId}) {
  final rule = RepeatRule(freq: RepeatFreq.mensual, dayOfMonth: r.seriesDue.day);
  if (r.isActive) return r.copyWith(repeat: rule);
  final today = DateTime(now.year, now.month, now.day);
  var due = r.seriesDue;
  while (due.isBefore(today)) {
    due = nextOccurrence(rule, due)!;
  }
  return r.copyWith(
    id: newId(),
    status: ReminderStatus.activo,
    due: due,
    allDay: r.seriesAllDay,
    repeat: rule,
    updatedAt: now,
    clearAnchor: true,
  );
}

/// [group] viene del más nuevo al más viejo.
bool _threeMonths(List<Reminder> group, DateTime now) {
  int month(DateTime d) => d.year * 12 + d.month - 1;
  final current = month(now);
  for (final last in group) {
    final end = month(last.seriesDue);
    if (end < current - 1) return false;
    final day = last.seriesDue.day;
    bool near(int m) => group.any((r) {
          final d = r.seriesDue;
          if (month(d) != m) return false;
          final length = DateTime(d.year, d.month + 1, 0).day;
          return (d.day - (day > length ? length : day)).abs() <= 3;
        });
    if (near(end - 1) && near(end - 2)) return true;
  }
  return false;
}

int _daysBetween(DateTime from, DateTime to) => DateTime.utc(to.year, to.month, to.day)
    .difference(DateTime.utc(from.year, from.month, from.day))
    .inDays;

String _normalize(String title) {
  const from = 'áàäâéèëêíìïîóòöôúùüû';
  const to = 'aaaaeeeeiiiioooouuuu';
  var s = title.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
  for (var i = 0; i < from.length; i++) {
    s = s.replaceAll(from[i], to[i]);
  }
  return s;
}

/// FNV-1a de 32 bits dos veces (con distinta semilla): estable entre
/// ejecuciones, a diferencia de `String.hashCode`.
String _hash(String s) {
  String one(int h) {
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x193 + ((h << 24) & 0xffffffff)) & 0xffffffff;
    }
    return h.toRadixString(16).padLeft(8, '0');
  }

  return '${one(0x811c9dc5)}${one(0x1000193)}';
}
