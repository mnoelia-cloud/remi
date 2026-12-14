// Qué muestra cada vista (Hoy, Programados, Deudas…, y cada lista): grupos,
// título, cita y portada. Funciones puras, probadas en test/ui/views_test.dart.
import 'dart:ui' show Color;

import '../domain/models.dart';
import '../domain/money.dart';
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
  const ReminderGroup(this.title, this.items, {this.late = false, this.trailing});

  final String title;
  final List<Reminder> items;

  /// Grupo de vencidos: se pinta en rojo.
  final bool late;

  /// Texto a la derecha del encabezado en lugar de la cantidad (por ejemplo,
  /// el saldo con una persona: "te debe $ 200").
  final String? trailing;
}

/// Texto de un monto; la UI pasa uno que respeta el ojito.
typedef MoneyFormatter = String Function(int cents, String currency);

String _plainMoney(int cents, String currency) => formatMoney(cents, currency: currency);

/// "$ 350 + US$ 200": montos de varias monedas, sin sumarlas nunca.
String joinCurrencies(Iterable<(int, String)> amounts, MoneyFormatter fmt) =>
    [for (final (cents, cur) in amounts) fmt(cents, cur)].join(' + ');

class ViewContent {
  const ViewContent({
    required this.title,
    required this.subtitle,
    required this.quote,
    required this.scene,
    required this.groups,
    this.totals = const [],
  });

  final String title;
  final String subtitle;
  final Quote quote;
  final RemiScene scene;

  /// Totales para mostrar arriba de los grupos (Deudas y Pagos), como
  /// ("Te deben", "$ 350 + US$ 200"). Cada moneda por separado.
  final List<(String, String)> totals;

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

/// Qué muestra [view]. Con [personName] (hay personas), Deudas se agrupa por
/// persona; [payments] da los saldos y [fmt] escribe los montos.
ViewContent buildView(
  HomeView view,
  List<Reminder> all,
  DateTime now, {
  Iterable<Payment> payments = const [],
  String? Function(String personId)? personName,
  MoneyFormatter fmt = _plainMoney,
}) {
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
      final summary = summarizeMoney(all, payments, now);
      List<(int, String)> owed(bool mine) => [
        for (final t in summary.totals)
          if ((mine ? t.owedToMeCents : t.iOweCents) > 0) (mine ? t.owedToMeCents : t.iOweCents, t.currency),
      ];
      final debts = [for (final r in active) if (r.type.isDebt) r];
      return ViewContent(
        title: 'Deudas',
        subtitle: personName == null ? 'me deben y debo' : 'por persona',
        quote: quote,
        scene: smart.scene,
        totals: [
          if (owed(true).isNotEmpty) ('Te deben', joinCurrencies(owed(true), fmt)),
          if (owed(false).isNotEmpty) ('Debes', joinCurrencies(owed(false), fmt)),
        ],
        groups: keep(
          personName == null
              ? [
                  ReminderGroup('Me deben', [for (final r in debts) if (r.type == ReminderType.meDeben) r]),
                  ReminderGroup('Debo', [for (final r in debts) if (r.type == ReminderType.debo) r]),
                ]
              : _debtsByPerson(debts, summary, personName, fmt),
        ),
      );
    case SmartView.pagos:
      final monthStart = DateTime(now.year, now.month);
      final month = summarizeMoney(all, payments, now);
      List<(int, String)> bills(bool paid) => [
        for (final t in month.totals)
          if ((paid ? t.billsPaidCents : t.billsDueCents) > 0) (paid ? t.billsPaidCents : t.billsDueCents, t.currency),
      ];
      return ViewContent(
        title: 'Pagos',
        subtitle: 'facturas de ${monthName(now.month)}',
        quote: quote,
        scene: smart.scene,
        totals: [
          if (bills(false).isNotEmpty) ('Faltan', joinCurrencies(bills(false), fmt)),
          if (bills(true).isNotEmpty) ('Pagadas', joinCurrencies(bills(true), fmt)),
        ],
        groups: keep([
          ReminderGroup(
            'De meses anteriores',
            [for (final r in active) if (r.type == ReminderType.factura && r.due.isBefore(monthStart)) r],
            late: true,
          ),
          ReminderGroup('Pendientes', [
            for (final r in month.billsThisMonth)
              if (r.isActive && !r.due.isBefore(monthStart)) r,
          ]),
          ReminderGroup('Pagadas', [
            for (final r in month.billsThisMonth.reversed)
              if (r.status == ReminderStatus.hecho && !r.due.isBefore(monthStart)) r,
          ]),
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

/// Deudas agrupadas por persona (de mayor a menor saldo); al final, las que no
/// tienen persona.
List<ReminderGroup> _debtsByPerson(
  List<Reminder> debts,
  MoneySummary summary,
  String? Function(String personId) personName,
  MoneyFormatter fmt,
) {
  final order = <String>[
    for (final p in summary.people) p.personId,
    for (final r in debts) ?r.personId,
  ];
  final seen = <String>{};
  final groups = <ReminderGroup>[];
  // Sin persona, o con una que ya no está (se borró).
  final orphans = <Reminder>[for (final r in debts) if (r.personId == null || r.personId == kNoPersonId) r];
  for (final id in order) {
    if (id == kNoPersonId || !seen.add(id)) continue;
    final items = [for (final r in debts) if (r.personId == id) r];
    if (items.isEmpty) continue;
    final name = personName(id)?.trim();
    if (name == null || name.isEmpty) {
      orphans.addAll(items);
      continue;
    }
    final balances = [for (final p in summary.people) if (p.personId == id) p];
    List<(int, String)> part(bool mine) => [
      for (final b in balances)
        if ((mine ? b.owedToMeCents : b.iOweCents) > 0) (mine ? b.owedToMeCents : b.iOweCents, b.currency),
    ];
    final line = [
      if (part(true).isNotEmpty) 'te debe ${joinCurrencies(part(true), fmt)}',
      if (part(false).isNotEmpty) 'le debes ${joinCurrencies(part(false), fmt)}',
    ].join(' · ');
    groups.add(ReminderGroup(
      name,
      items,
      trailing: line.isEmpty ? null : line,
    ));
  }
  groups.add(ReminderGroup('Sin persona', orphans..sort(_byDue)));
  return groups;
}

/// Facturas pendientes: las de este mes y las que quedaron de antes.
int _pendingBills(List<Reminder> all, DateTime now) {
  final nextMonth = DateTime(now.year, now.month + 1);
  return all.where((r) => r.isActive && r.type == ReminderType.factura && r.due.isBefore(nextMonth)).length;
}

/// Lo que te deben en pesos y en dólares (saldos).
(int, int) _owedArsUsd(List<Reminder> all, Iterable<Payment> payments, DateTime now) {
  var ars = 0, usd = 0;
  for (final t in summarizeMoney(all, payments, now).totals) {
    if (t.currency == 'ARS') ars = t.owedToMeCents;
    if (t.currency == 'USD') usd = t.owedToMeCents;
  }
  return (ars, usd);
}

/// Número grande de cada tarjeta. Deudas: lo que te deben en pesos (o en
/// dólares si solo hay dólares); ver [tileExtra].
String tileCount(
  SmartView v,
  List<Reminder> all,
  DateTime now, {
  Iterable<Payment> payments = const [],
  MoneyFormatter fmt = _plainMoney,
}) => switch (v) {
  SmartView.hoy => '${summarize(all, now).hoy.length}',
  SmartView.programados => '${all.where((r) => r.isActive).length}',
  SmartView.deudas => switch (_owedArsUsd(all, payments, now)) {
    (final ars, final usd) when ars == 0 && usd > 0 => fmt(usd, 'USD'),
    (final ars, _) => fmt(ars, 'ARS'),
  },
  SmartView.pagos => '${_pendingBills(all, now)}',
  SmartView.urgentes => '${urgentItems(all, now).length}',
  SmartView.hechos => '${all.where(_isDone).length}',
};

/// Marca chica junto al número de la tarjeta: "+ US$" si te deben pesos y
/// también dólares.
String? tileExtra(SmartView v, List<Reminder> all, DateTime now, {Iterable<Payment> payments = const []}) {
  if (v != SmartView.deudas) return null;
  final (ars, usd) = _owedArsUsd(all, payments, now);
  return ars > 0 && usd > 0 ? '+ US\$' : null;
}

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
