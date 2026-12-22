// Celular, pestaña Dinero: totales por moneda con el ojito, y las pestañas
// "Me deben", "Debo" y "Facturas del mes". Las deudas van por persona; al tocar
// una persona se ven sus deudas.
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../domain/money.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/chains.dart';
import '../art/glyphs.dart';
import '../art/scenes.dart';
import '../mobile/mobile_home.dart' show openReminderPage;
import '../plan/plan_flow.dart';
import '../remi_controller.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/reminder_row.dart';
import 'money_widgets.dart';
import 'people_screen.dart';

const Quote _moneyQuote = Quote('Las cuentas claras conservan la amistad.', 'refrán');

/// Qué se ve debajo de los totales.
enum MoneySection {
  meDeben('Me deben'),
  debo('Debo'),
  facturas('Facturas del mes');

  const MoneySection(this.label);

  final String label;
}

/// Botón del ojito: muestra u oculta todos los montos.
class HideAmountsButton extends StatelessWidget {
  const HideAmountsButton({super.key, this.overlay = false});

  /// Sobre una portada (fondo oscuro redondo).
  final bool overlay;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final hidden = c.hideAmounts;
    final tooltip = hidden ? 'Mostrar montos' : 'Ocultar montos';
    final icon = RemiIcon(hidden ? RemiGlyph.eyeOff : RemiGlyph.eye);
    void toggle() => c.setHideAmounts(!hidden);
    if (overlay) return OverlayIconButton(tooltip: tooltip, onPressed: toggle, icon: icon);
    return IconButton(tooltip: tooltip, onPressed: toggle, icon: icon, style: IconButton.styleFrom(minimumSize: const Size(48, 48)));
  }
}

void _toggleDone(BuildContext context, Reminder r) {
  final c = RemiScope.read(context);
  final m = ScaffoldMessenger.of(context);
  if (r.status == ReminderStatus.hecho) {
    reopenReminder(c, m, r);
  } else {
    completeReminder(c, m, r);
  }
}

class MoneyTab extends StatefulWidget {
  const MoneyTab({super.key});

  @override
  State<MoneyTab> createState() => _MoneyTabState();
}

class _MoneyTabState extends State<MoneyTab> {
  MoneySection _section = MoneySection.meDeben;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();

    final children = <Widget>[
      SectionTitle('Dinero', style: t.headlineLarge!.copyWith(fontSize: 34)),
      const SizedBox(height: 4),
      const QuoteText(_moneyQuote),
      const SizedBox(height: 14),
    ];

    if (!c.hasMoney) {
      children.add(
        InfoCard(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.only(top: 2),
                child: RemiIcon(RemiGlyph.money, size: 18, color: RemiColors.muted),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Dinero no está disponible en esta versión de Remi: faltan las personas y los pagos.',
                  style: t.bodyLarge,
                ),
              ),
            ],
          ),
        ),
      );
    } else if (!c.loaded) {
      children.add(const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())));
    } else {
      final summary = c.moneySummary();
      children
        ..add(_TotalsCard(summary: summary))
        ..addAll([
          if (planAvailable(c)) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => startPaymentPlan(context),
              icon: const RemiIcon(RemiGlyph.doc, size: 18),
              label: const Text('Plan de pagos desde una foto'),
            ),
          ],
        ])
        ..add(const SizedBox(height: 14))
        ..add(
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in MoneySection.values)
                ChoiceChip(
                  label: Text(s.label),
                  selected: s == _section,
                  labelStyle: t.labelLarge!.copyWith(color: s == _section ? RemiColors.onRed : RemiColors.bone),
                  onSelected: (_) => setState(() => _section = s),
                ),
            ],
          ),
        );
      switch (_section) {
        case MoneySection.meDeben || MoneySection.debo:
          final type = _section == MoneySection.meDeben ? ReminderType.meDeben : ReminderType.debo;
          children.add(_PeopleList(type: type));
        case MoneySection.facturas:
          final content = buildView(
            const HomeView.smart(SmartView.pagos),
            c.all,
            now,
            payments: c.payments,
            fmt: c.moneyLabel,
          );
          if (content.isEmpty) {
            children.add(const EmptyNote('No hay facturas este mes.'));
          } else {
            children.add(
              ReminderGroups(
                groups: content.groups,
                now: now,
                onToggleDone: (r) => _toggleDone(context, r),
                onOpen: (r) => openReminderPage(context, r),
              ),
            );
          }
      }
    }

    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        CoverHeader(
          scene: RemiScene.chains,
          height: 150,
          badgeLeft: 16,
          trailing: c.hasMoney ? const HideAmountsButton(overlay: true) : null,
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [...children, const SizedBox(height: 26), const ChainOrnament()],
          ),
        ),
      ],
    );
  }
}

/// "Te deben", "Debes" y "Facturas del mes", cada moneda por separado.
class _TotalsCard extends StatelessWidget {
  const _TotalsCard({required this.summary});

  final MoneySummary summary;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    List<(int, String)> pick(int Function(CurrencyTotals) f) => [
      for (final x in summary.totals)
        if (f(x) > 0) (f(x), x.currency),
    ];
    final owed = pick((x) => x.owedToMeCents);
    final owe = pick((x) => x.iOweCents);
    final due = pick((x) => x.billsDueCents);
    final paid = pick((x) => x.billsPaidCents);
    String join(List<(int, String)> v) => v.isEmpty ? c.moneyLabel(0, 'ARS') : joinCurrencies(v, c.moneyLabel);
    Widget line(String label, String value, {bool red = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: Text(label, style: t.bodyLarge!.copyWith(color: RemiColors.muted))),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: t.titleMedium!.copyWith(color: red ? RemiColors.redText : RemiColors.bone),
            ),
          ),
        ],
      ),
    );
    return InfoCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          line('Te deben', join(owed)),
          line('Debes', join(owe)),
          line('Facturas por pagar', join(due)),
          line('Facturas pagadas', join(paid)),
          if (c.hideAmounts)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Toca el ojo para ver los montos.', style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
            ),
        ],
      ),
    );
  }
}

/// Personas con deudas de [type], con su saldo; al final, las deudas sin persona.
class _PeopleList extends StatelessWidget {
  const _PeopleList({required this.type});

  final ReminderType type;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final now = c.clock();
    final debts = [for (final r in c.all) if (r.isActive && r.type == type) r];
    if (debts.isEmpty) {
      return EmptyNote(type == ReminderType.meDeben ? 'Nadie te debe nada.' : 'No debes nada.');
    }
    final byPerson = <String, List<Reminder>>{};
    final noPerson = <Reminder>[];
    for (final r in debts) {
      final id = r.personId;
      if (id == null || c.personById(id) == null) {
        noPerson.add(r);
      } else {
        byPerson.putIfAbsent(id, () => []).add(r);
      }
    }
    // Como en el resumen: por moneda (pesos primero) y, dentro de cada una,
    // de mayor a menor saldo. Nunca se suman monedas distintas.
    final mine = type == ReminderType.meDeben;
    final balances = [
      for (final b in c.moneySummary().people)
        if (byPerson.containsKey(b.personId) && (mine ? b.owedToMeCents : b.iOweCents) > 0) b,
    ];
    int rank(String cur) {
      final i = kCurrencies.indexOf(cur);
      return i < 0 ? kCurrencies.length : i;
    }

    balances.sort((a, b) {
      final byCur = rank(a.currency).compareTo(rank(b.currency));
      if (byCur != 0) return byCur;
      return (mine ? b.owedToMeCents : b.iOweCents).compareTo(mine ? a.owedToMeCents : a.iOweCents);
    });
    final ids = <String>{for (final b in balances) b.personId, ...byPerson.keys}.toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 8),
        for (final id in ids) _PersonDebtTile(personId: id, debts: byPerson[id]!, type: type),
        if (noPerson.isNotEmpty)
          ReminderGroups(
            groups: [ReminderGroup('Sin persona', noPerson)],
            now: now,
            onToggleDone: (r) => _toggleDone(context, r),
            onOpen: (r) => openReminderPage(context, r),
          ),
      ],
    );
  }
}

/// Saldo de unas deudas, cada moneda por separado: "$ 200 + US$ 50".
String _balanceText(RemiController c, List<Reminder> debts) {
  final byCurrency = <String, int>{};
  for (final r in debts) {
    byCurrency[r.currency] = (byCurrency[r.currency] ?? 0) + (c.amountFor(r) ?? 0);
  }
  final ordered = [
    for (final cur in [...kCurrencies, ...byCurrency.keys.where((k) => !kCurrencies.contains(k))])
      if (byCurrency[cur] case final v? when v > 0) (v, cur),
  ];
  return ordered.isEmpty ? 'sin monto' : joinCurrencies(ordered, c.moneyLabel);
}

class _PersonDebtTile extends StatelessWidget {
  const _PersonDebtTile({required this.personId, required this.debts, required this.type});

  final String personId;
  final List<Reminder> debts;
  final ReminderType type;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final name = c.personNameFor(personId) ?? 'Persona sin nombre';
    final balance = _balanceText(c, debts);
    final count = debts.length == 1 ? '1 deuda' : '${debts.length} deudas';
    void open() => Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RemiScope(controller: c, child: PersonDebtsPage(personId: personId)),
      ),
    );
    return Semantics(
      container: true,
      button: true,
      label: '$name. $count. ${c.hideAmounts ? 'Monto oculto' : balance}',
      excludeSemantics: true,
      onTap: open,
      child: InkWell(
        onTap: open,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 60),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Row(
              children: [
                const RemiIcon(RemiGlyph.person, size: 22, color: RemiColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  flex: 3,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: t.titleMedium),
                      Text(count, style: t.bodyMedium!.copyWith(color: RemiColors.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: Text(
                    balance,
                    textAlign: TextAlign.end,
                    style: t.titleMedium!.copyWith(
                      color: type == ReminderType.meDeben ? RemiColors.bone : RemiColors.redText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Las deudas con una persona (las dos direcciones), con su saldo.
class PersonDebtsPage extends StatelessWidget {
  const PersonDebtsPage({super.key, required this.personId});

  final String personId;

  @override
  Widget build(BuildContext context) {
    final c = RemiScope.of(context);
    final t = Theme.of(context).textTheme;
    final now = c.clock();
    final top = MediaQuery.paddingOf(context).top;
    final person = c.personById(personId);
    final debts = debtsWith(c.all, personId);
    final mine = [for (final r in debts) if (r.type == ReminderType.meDeben) r];
    final theirs = [for (final r in debts) if (r.type == ReminderType.debo) r];
    return Scaffold(
      backgroundColor: RemiColors.panelLow,
      body: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          Stack(
            children: [
              CoverHeader(scene: RemiScene.chains, height: 150 + top, badgeLeft: 16, trailing: const HideAmountsButton(overlay: true)),
              Positioned(
                top: top + 6,
                left: 8,
                child: OverlayIconButton(
                  tooltip: 'Volver',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const RemiIcon(RemiGlyph.back),
                ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 40, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(person?.name ?? 'Persona', style: t.headlineLarge!.copyWith(fontSize: 34)),
                if (person != null && person.phone.trim().isNotEmpty)
                  Text(person.phone.trim(), style: t.bodyLarge!.copyWith(color: RemiColors.muted)),
                const SizedBox(height: 10),
                TotalsStrip([
                  if (mine.isNotEmpty) ('Te debe', _balanceText(c, mine)),
                  if (theirs.isNotEmpty) ('Le debes', _balanceText(c, theirs)),
                ]),
                if (person != null) ...[
                  const SizedBox(height: 10),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () => showPersonEditor(context, c, existing: person),
                      icon: const RemiIcon(RemiGlyph.edit, size: 18),
                      label: const Text('Editar persona'),
                    ),
                  ),
                ],
                if (debts.isEmpty)
                  const EmptyNote('No hay deudas activas con esta persona.')
                else
                  ReminderGroups(
                    groups: [
                      if (mine.isNotEmpty) ReminderGroup('Me debe', mine),
                      if (theirs.isNotEmpty) ReminderGroup('Le debo', theirs),
                    ],
                    now: now,
                    onToggleDone: (r) => _toggleDone(context, r),
                    onOpen: (r) => openReminderPage(context, r),
                  ),
                const SizedBox(height: 26),
                const ChainOrnament(),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

