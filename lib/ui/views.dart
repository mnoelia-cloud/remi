// Qué muestra cada vista (Hoy, Programados, Deudas…, y cada lista): grupos,
// título, cita y portada. Funciones puras, probadas en test/ui/views_test.dart.
import 'dart:ui' show Color;

import '../domain/models.dart';
import '../domain/today.dart';
import '../theme/tokens.dart';
import 'art/glyphs.dart';
import 'art/scenes.dart';
import 'format.dart';

/// Las tarjetas de la barra lateral de la PC.
enum SmartView {
  hoy('Hoy', RemiGlyph.today, RemiScene.city),
  programados('Programados', RemiGlyph.calendar, RemiScene.roof),
  deudas('Deudas', RemiGlyph.inbox, RemiScene.chains),
  pagos('Pagos', RemiGlyph.bill, RemiScene.blinds),
  urgentes('Urgentes', RemiGlyph.urgent, RemiScene.wall),
  hechos('Hechos', RemiGlyph.done, RemiScene.lamp);

  const SmartView(this.label, this.glyph, this.scene);

  final String label;
  final RemiGlyph glyph;
  final RemiScene scene;
}

/// Cita en cursiva debajo del título de cada vista.
class Quote {
  const Quote(this.text, this.author);

  final String text;
  final String author;

  @override
  String toString() => '«$text» — $author';
}

const Map<SmartView, Quote> viewQuotes = {
  SmartView.hoy: Quote('No es que tengamos poco tiempo, sino que perdemos mucho.', 'Séneca'),
  SmartView.programados: Quote('Ninguna gran cosa se hace de repente.', 'Epicteto'),
  SmartView.deudas: Quote('Las cuentas claras conservan la amistad.', 'refrán'),
  SmartView.pagos: Quote('El que paga lo que debe, sabe lo que tiene.', 'refrán'),
  SmartView.urgentes: Quote('Lo que se interpone en el camino se convierte en el camino.', 'Marco Aurelio'),
  SmartView.hechos: Quote('Bien hecho es mejor que bien dicho.', 'Benjamin Franklin'),
};

const Quote listQuote = Quote('Un lugar para cada cosa, y cada cosa en su lugar.', 'refrán');

/// Listas que siempre aparecen en "Mis listas", con su color y portada.
const List<String> defaultLists = ['Personal', 'Dinero', 'Casa', 'Salud', 'Documentos'];

RemiScene sceneForList(String name) => switch (name) {
  'Personal' => RemiScene.lamp,
  'Dinero' => RemiScene.chains,
  'Casa' => RemiScene.alley,
  'Salud' => RemiScene.blinds,
  'Documentos' => RemiScene.roof,
  _ => RemiScene.city,
};

/// Portada del detalle según el tipo.
RemiScene sceneForType(ReminderType t) => switch (t) {
  ReminderType.fecha => RemiScene.lamp,
  ReminderType.meDeben || ReminderType.debo => RemiScene.chains,
  ReminderType.factura => RemiScene.city,
  ReminderType.tarea || ReminderType.medicina => RemiScene.blinds,
  ReminderType.documento => RemiScene.roof,
  ReminderType.prestado => RemiScene.alley,
};

RemiGlyph glyphForType(ReminderType t) => switch (t) {
  ReminderType.fecha => RemiGlyph.gift,
  ReminderType.meDeben => RemiGlyph.inbox,
  ReminderType.debo => RemiGlyph.outbox,
  ReminderType.factura => RemiGlyph.bill,
  ReminderType.tarea => RemiGlyph.task,
  ReminderType.medicina => RemiGlyph.med,
  ReminderType.documento => RemiGlyph.doc,
  ReminderType.prestado => RemiGlyph.lent,
};

/// Lista sugerida para un recordatorio nuevo de cada tipo.
String defaultListForType(ReminderType t) => switch (t) {
  ReminderType.meDeben || ReminderType.debo => 'Dinero',
  ReminderType.factura => 'Casa',
  ReminderType.medicina => 'Salud',
  ReminderType.documento => 'Documentos',
  _ => 'Personal',
};

/// Si un recordatorio nuevo de este tipo suele ser "todo el día".
bool defaultAllDayForType(ReminderType t) => switch (t) {
  ReminderType.fecha || ReminderType.documento || ReminderType.prestado || ReminderType.factura => true,
  _ => false,
};

/// Lo que se elige en la barra lateral: una tarjeta o una lista.
class HomeView {
  const HomeView.smart(SmartView this.smart) : list = null;
  const HomeView.list(String this.list) : smart = null;

  final SmartView? smart;
  final String? list;

  static const hoy = HomeView.smart(SmartView.hoy);

  @override
  bool operator ==(Object other) => other is HomeView && other.smart == smart && other.list == list;

  @override
  int get hashCode => Object.hash(smart, list);
}

class ReminderGroup {
  const ReminderGroup(this.title, this.items, {this.late = false});

  final String title;
  final List<Reminder> items;

  /// Grupo de vencidos: se pinta en rojo.
  final bool late;
}

class ViewContent {
  const ViewContent({
    required this.title,
    required this.subtitle,
    required this.quote,
    required this.scene,
    required this.groups,
  });

  final String title;
  final String subtitle;
  final Quote quote;
  final RemiScene scene;

  /// Solo grupos con algo adentro.
  final List<ReminderGroup> groups;

  bool get isEmpty => groups.isEmpty;

  List<Reminder> get items => [for (final g in groups) ...g.items];
}

int _byDue(Reminder a, Reminder b) => a.due.compareTo(b.due);
int _byDueDesc(Reminder a, Reminder b) => b.due.compareTo(a.due);

bool _isDone(Reminder r) => r.status == ReminderStatus.hecho && !r.deleted;

List<Reminder> _sorted(Iterable<Reminder> items, [int Function(Reminder, Reminder) cmp = _byDue]) =>
    items.toList()..sort(cmp);

/// Activos cuya hora ya pasó hoy (no "todo el día").
bool _passedToday(Reminder r, DateTime now) =>
    r.isActive && !r.allDay && dayDiff(now, r.due) == 0 && r.due.isBefore(now);

/// Urgentes: vencidos y lo de hoy cuya hora ya pasó.
List<Reminder> urgentItems(List<Reminder> all, DateTime now) =>
    _sorted(all.where((r) => isOverdue(r, now) || _passedToday(r, now)));

int _sumCents(Iterable<Reminder> items) => items.fold(0, (s, r) => s + (r.amountCents ?? 0));

/// Total que te deben (activos).
int owedToYouCents(List<Reminder> all) =>
    _sumCents(all.where((r) => r.isActive && r.type == ReminderType.meDeben));

/// Total que debes (activos).
int youOweCents(List<Reminder> all) => _sumCents(all.where((r) => r.isActive && r.type == ReminderType.debo));

ViewContent buildView(HomeView view, List<Reminder> all, DateTime now) {
  final active = _sorted(all.where((r) => r.isActive));
  final done = _sorted(all.where(_isDone), _byDueDesc);
  List<ReminderGroup> keep(List<ReminderGroup> gs) => [for (final g in gs) if (g.items.isNotEmpty) g];

  final list = view.list;
  if (list != null) {
    return ViewContent(
      title: list,
      subtitle: 'lista',
      quote: listQuote,
      scene: sceneForList(list),
      groups: keep([
        ReminderGroup('Pendientes', [for (final r in active) if (r.listName == list) r]),
        ReminderGroup('Hechos', [for (final r in done) if (r.listName == list) r]),
      ]),
    );
  }

  final smart = view.smart!;
  final quote = viewQuotes[smart]!;
  switch (smart) {
    case SmartView.hoy:
      final s = summarize(all, now);
      return ViewContent(
        title: 'Hoy',
        subtitle: longDate(now),
        quote: quote,
        scene: smart.scene,
        groups: keep([
          ReminderGroup('Vencidos', s.vencidos, late: true),
          ReminderGroup('Hoy', s.hoy),
          ReminderGroup('Próximos 30 días', s.proximos),
        ]),
      );
    case SmartView.programados:
      final groups = <String, List<Reminder>>{
        'Vencidos': [],
        'Hoy': [],
        'Mañana': [],
        'Esta semana': [],
        'Más adelante': [],
      };
      for (final r in active) {
        final d = dayDiff(now, r.due);
        final key = d < 0
            ? 'Vencidos'
            : d == 0
            ? 'Hoy'
            : d == 1
            ? 'Mañana'
            : d <= 7
            ? 'Esta semana'
            : 'Más adelante';
        groups[key]!.add(r);
      }
      return ViewContent(
        title: 'Programados',
        subtitle: 'todo lo que tiene fecha',
        quote: quote,
        scene: smart.scene,
        groups: keep([
          for (final e in groups.entries) ReminderGroup(e.key, e.value, late: e.key == 'Vencidos'),
        ]),
      );
    case SmartView.deudas:
      return ViewContent(
        title: 'Deudas',
        subtitle: 'a tu favor ${formatMoney(owedToYouCents(all))} · debes ${formatMoney(youOweCents(all))}',
        quote: quote,
        scene: smart.scene,
        groups: keep([
          ReminderGroup('Me deben', [for (final r in active) if (r.type == ReminderType.meDeben) r]),
          ReminderGroup('Debo', [for (final r in active) if (r.type == ReminderType.debo) r]),
        ]),
      );
    case SmartView.pagos:
      return ViewContent(
        title: 'Pagos',
        subtitle: 'facturas y suscripciones',
        quote: quote,
        scene: smart.scene,
        groups: keep([
          ReminderGroup('Pendientes', [for (final r in active) if (r.type == ReminderType.factura) r]),
          ReminderGroup('Pagadas', [for (final r in done) if (r.type == ReminderType.factura) r]),
        ]),
      );
    case SmartView.urgentes:
      final urgent = urgentItems(all, now);
      return ViewContent(
        title: 'Urgentes',
        subtitle: 'vencidos y lo que ya pasó su hora',
        quote: quote,
        scene: smart.scene,
        groups: keep([
          ReminderGroup('Vencidos', [for (final r in urgent) if (isOverdue(r, now)) r], late: true),
          ReminderGroup('Pasó la hora', [for (final r in urgent) if (!isOverdue(r, now)) r], late: true),
        ]),
      );
    case SmartView.hechos:
      return ViewContent(
        title: 'Hechos',
        subtitle: 'completados',
        quote: quote,
        scene: smart.scene,
        groups: keep([ReminderGroup('Hechos', done)]),
      );
  }
}

/// Número grande de cada tarjeta.
String tileCount(SmartView v, List<Reminder> all, DateTime now) => switch (v) {
  SmartView.hoy => '${summarize(all, now).hoy.length}',
  SmartView.programados => '${all.where((r) => r.isActive).length}',
  SmartView.deudas => formatMoney(owedToYouCents(all)),
  SmartView.pagos => '${all.where((r) => r.isActive && r.type == ReminderType.factura).length}',
  SmartView.urgentes => '${urgentItems(all, now).length}',
  SmartView.hechos => '${all.where(_isDone).length}',
};

/// Una lista de "Mis listas".
class ListInfo {
  const ListInfo(this.name, this.color, this.pending);

  final String name;
  final Color color;
  final int pending;
}

/// Las listas por defecto y las que aparezcan en los datos, con sus pendientes.
List<ListInfo> listsFor(List<Reminder> all) {
  final names = <String>[...defaultLists];
  final extra = <String>{
    for (final r in all)
      if (!r.deleted && r.listName.trim().isNotEmpty && !defaultLists.contains(r.listName)) r.listName,
  }.toList()..sort();
  names.addAll(extra);
  return [
    for (final n in names)
      ListInfo(n, listColor(n), all.where((r) => r.isActive && r.listName == n).length),
  ];
}

/// Color del cuadradito de cada lista.
Color listColor(String name) => switch (name) {
  'Personal' => RemiColors.listPersonal,
  'Dinero' => RemiColors.listDinero,
  'Casa' => RemiColors.listCasa,
  'Salud' => RemiColors.listSalud,
  'Documentos' => RemiColors.listDocumentos,
  _ => RemiColors.muted,
};
