// PC, como la maqueta `#win` del plan. Se adapta al tamaño de la ventana
// (en píxeles lógicos, ya con la escala de Windows):
// - 1000 o más: tres paneles (barra lateral, lista y detalle), con columnas
//   proporcionales. Desde 1536 de ancho todo crece en proporción (letras,
//   iconos, filas y columnas), hasta 1,35 veces.
// - 700 a 999: barra lateral compacta y lista; el detalle se desliza desde la
//   derecha y se cierra con Esc o con la X.
// - Menos de 700: una columna; la barra lateral sale del botón de menú y el
//   detalle ocupa toda la ventana.
import 'dart:math' as math;

import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';

import '../../domain/models.dart';
import '../../theme/tokens.dart';
import '../actions.dart';
import '../art/glyphs.dart';
import '../calendar/calendar_view.dart';
import '../extras/today_extras.dart';
import '../money/people_screen.dart';
import '../quick/quick_actions.dart';
import '../remi_controller.dart';
import '../requests.dart';
import '../review/review_screen.dart';
import '../sync/sync_screen.dart';
import '../views.dart';
import '../widgets/common.dart';
import '../widgets/reminder_detail.dart';
import 'desktop_list_panel.dart';
import 'desktop_sidebar.dart';
import 'desktop_tone.dart';
import 'desktop_top_bar.dart';

/// Cómo se reparte la ventana de la PC.
enum DesktopMode {
  /// Barra lateral, lista y detalle.
  threePanes,

  /// Barra lateral compacta y lista; el detalle se desliza encima.
  twoPanes,

  /// Solo la lista; menú y detalle encima.
  onePane,
}

/// Medidas de la PC para una ventana de [size] (ya dividida por [desktopScale]).
class DesktopMetrics {
  DesktopMetrics(Size size)
    : mode = size.width >= kWideLayoutMinWidth
          ? DesktopMode.threePanes
          : (size.width >= 700 ? DesktopMode.twoPanes : DesktopMode.onePane),
      // Como `.cols` de la maqueta (250 / 1fr / 310), con un poco de margen
      // para crecer en pantallas muy anchas.
      sidebarWidth = size.width >= kWideLayoutMinWidth
          ? (size.width * 0.165).clamp(250.0, 280.0)
          : (size.width * 0.25).clamp(210.0, 250.0),
      detailWidth = size.width >= kWideLayoutMinWidth
          ? (size.width * 0.205).clamp(310.0, 400.0)
          : (size.width >= 700 ? math.min(400.0, size.width * 0.55) : size.width),
      // Con poca altura la portada es más baja, para que se vean más filas.
      coverHeight = (size.height * 0.155).clamp(100.0, 170.0),
      detailCoverHeight = (size.height * 0.135).clamp(90.0, 130.0),
      // Las dos imágenes de la barra lateral: más bajas, o ninguna, con poca altura.
      sidePictureHeight = size.height >= 860 ? 88 : (size.height >= 760 ? 50 : 0);

  final DesktopMode mode;
  final double sidebarWidth;
  final double detailWidth;
  final double coverHeight;
  final double detailCoverHeight;
  final double sidePictureHeight;
}

/// Ancho con el que la PC se ve a tamaño 1 (la maqueta).
const double kDesktopBaseWidth = 1536;

/// Altura mínima que debe quedar después de agrandar (como 1366x768).
const double kDesktopMinHeight = 768;

/// Escala de todo el diseño de la PC, continua según la ventana: 1 hasta 1536
/// de ancho y luego en proporción (1920 → 1,25), hasta 1,35. La altura también
/// cuenta: nunca se agranda tanto que queden menos de 768 de alto, así una
/// ventana baja no se desborda.
double desktopScale(Size size) =>
    math.min(size.width / kDesktopBaseWidth, size.height / kDesktopMinHeight).clamp(1.0, 1.35);

class DesktopHome extends StatefulWidget {
  const DesktopHome({super.key});

  @override
  State<DesktopHome> createState() => _DesktopHomeState();
}

class _DesktopHomeState extends State<DesktopHome> {
  HomeView _view = HomeView.hoy;
  bool _calendar = false;
  String? _selectedId;
  bool _userChose = false;

  /// El detalle deslizable está abierto (ventanas de menos de 1000).
  bool _sheetOpen = false;

  final _scaffold = GlobalKey<ScaffoldState>();
  final _sheetFocus = FocusNode(debugLabel: 'detalle');

  @override
  void dispose() {
    _sheetFocus.dispose();
    super.dispose();
  }

  void _select(String? id) {
    // Puede llegar después de cerrar el editor: si esta pantalla ya no está
    // (se achicó la ventana o se bloqueó), no hay nada que elegir.
    if (!mounted) return;
    setState(() {
      _selectedId = id;
      _userChose = true;
    });
  }

  /// Tocar una fila: la elige y, si la ventana es angosta, abre el detalle.
  void _open(Reminder r) {
    if (!mounted) return;
    setState(() {
      _selectedId = r.id;
      _userChose = true;
      _sheetOpen = true;
    });
    // El foco va al detalle para que Esc lo cierre.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _sheetOpen && _sheetFocus.context != null) _sheetFocus.requestFocus();
    });
  }

  void _closeSheet() {
    if (!mounted || !_sheetOpen) return;
    setState(() => _sheetOpen = false);
  }

  void _openCalendar() => setState(() {
    _calendar = true;
    _sheetOpen = false;
    _userChose = false;
    _selectedId = null;
  });

  void _setView(HomeView v) => setState(() {
    _view = v;
    _calendar = false;
    _sheetOpen = false;
  });

  void _toggle(Reminder r) {
    final c = RemiScope.read(context);
    final m = ScaffoldMessenger.of(context);
    if (r.status == ReminderStatus.hecho) {
      reopenReminder(c, m, r, wide: true);
    } else {
      completeReminder(c, m, r, wide: true);
    }
  }

  bool _openScheduled = false;

  /// Abrir un recordatorio desde afuera (por ejemplo, al tocar un aviso): se
  /// elige y, si la ventana es angosta, se abre su detalle.
  void _openRequested(RemiController c) {
    if (c.pendingOpen == null || _openScheduled) return;
    _openScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openScheduled = false;
      if (!mounted || c.isDisposed) return;
      final r = c.takeOpenRequest();
      if (r != null) _open(r);
    });
  }

  /// Botón (+) y campo de arriba: la frase se interpreta y se revisa en el editor.
  void _newReminder([String? text]) => openQuickText(context, text ?? '', onSaved: (r) => _select(r.id));

  /// Desde la Revisión: vuelve y muestra el detalle.
  void _openFromReview(BuildContext review, Reminder r) {
    Navigator.of(review).pop();
    _open(r);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final real = Size(box.maxWidth, box.maxHeight);
        final scale = desktopScale(real);
        final Widget page;
        if (scale == 1) {
          page = _page(context, real);
        } else {
          // Pantallas grandes: se dibuja en un tamaño menor y se agranda entero
          // (letras, iconos, filas y columnas), todo en proporción.
          final logical = real / scale;
          page = FittedBox(
            fit: BoxFit.fill,
            alignment: Alignment.topLeft,
            child: SizedBox.fromSize(
              size: logical,
              child: MediaQuery(
                data: MediaQuery.of(context).copyWith(size: logical),
                child: Builder(builder: (context) => _page(context, logical)),
              ),
            ),
          );
        }
        // El grano va fuera de la escala: siempre del tamaño de un píxel.
        return Stack(
          fit: StackFit.expand,
          children: [page, const GrainOverlay()],
        );
      },
    );
  }

  Widget _page(BuildContext context, Size size) {
    final c = RemiScope.of(context);
    final now = c.clock();
    final m = DesktopMetrics(size);
    final content = buildView(
      _view,
      c.all,
      now,
      payments: c.payments,
      personName: c.hasMoney ? c.personNameFor : null,
      fmt: c.moneyLabel,
    );
    _openRequested(c);
    handleHomeRequest(context, c, onOpen: _openFromReview, onSaved: (r) => _select(r.id));
    void review() => openReview(this.context, _openFromReview);
    final threePanes = m.mode == DesktopMode.threePanes;
    final selectedId = _userChose
        ? _selectedId
        : (threePanes && !_calendar && content.items.isNotEmpty ? content.items.first.id : null);
    final selected = c.find(selectedId);
    final sheet = !threePanes && _sheetOpen && selected != null;
    final VoidCallback? people = c.hasMoney ? () => openPeople(context) : null;
    void sync() => openSyncSettings(context);

    Widget body;
    if (!c.loaded) {
      body = const Center(child: CircularProgressIndicator());
    } else if (c.failed) {
      body = const Center(child: EmptyNote('No se pudieron leer los recordatorios.'));
    } else {
      final Widget list = _calendar
          ? DesktopCalendarPanel(
              coverHeight: m.coverHeight,
              child: CalendarMonth(
                selectedId: selectedId,
                onOpen: _open,
                onToggleDone: _toggle,
                onNewOn: (day) => openEditor(this.context, initialDay: day, onSaved: (r) => _select(r.id)),
              ),
            )
          : DesktopListPanel(
        content: content,
        now: now,
        selectedId: selectedId,
        onOpen: _open,
        onToggleDone: _toggle,
        onNew: _newReminder,
        coverHeight: m.coverHeight,
        header: _view != HomeView.hoy
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const StreakLine(),
                    // Con el contexto del panel: avisos y diálogos como el resto.
                    SuggestionCard(onOpen: _open),
                  ],
                ),
              ),
      );
      body = switch (m.mode) {
        DesktopMode.threePanes => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: m.sidebarWidth,
              child: _withBorder(
                DesktopSidebar(
                  view: _view,
                  now: now,
                  onView: _setView,
                  pictureHeight: m.sidePictureHeight,
                  onPeople: people,
                  onSync: sync,
                  onReview: review,
                  onCalendar: _openCalendar,
                  calendarSelected: _calendar,
                ),
              ),
            ),
            Expanded(child: _withBorder(list)),
            SizedBox(
              width: m.detailWidth,
              child: _DetailPanel(reminder: selected, coverHeight: m.detailCoverHeight),
            ),
          ],
        ),
        DesktopMode.twoPanes => Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: m.sidebarWidth,
              child: _withBorder(DesktopSidebar(view: _view, now: now, onView: _setView, compact: true, onPeople: people, onSync: sync, onReview: review, onCalendar: _openCalendar, calendarSelected: _calendar)),
            ),
            Expanded(child: list),
          ],
        ),
        DesktopMode.onePane => list,
      };
      if (sheet) {
        // ClipRect: la sombra del panel no pasa por encima de la barra superior.
        body = ClipRect(
          child: Stack(
            children: [
              body,
              if (m.mode == DesktopMode.twoPanes)
                Positioned.fill(
                  child: Semantics(
                    label: 'Cerrar detalle',
                    button: true,
                    onTap: _closeSheet,
                    child: GestureDetector(
                      onTap: _closeSheet,
                      child: ColoredBox(color: RemiColors.shadow.withValues(alpha: 0.45)),
                    ),
                  ),
                ),
              Positioned(
                top: 0,
                bottom: 0,
                right: 0,
                width: m.detailWidth,
                child: _SlideIn(
                  child: Focus(
                    focusNode: _sheetFocus,
                    child: _DetailSheet(
                      reminder: selected,
                      coverHeight: m.detailCoverHeight,
                      onClose: _closeSheet,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      }
    }

    final drawer = m.mode == DesktopMode.onePane
        ? Drawer(
            width: math.min(300.0, size.width * 0.85),
            backgroundColor: RemiColors.panel,
            shape: const RoundedRectangleBorder(),
            child: DesktopSidebar(
              pictureHeight: m.sidePictureHeight,
              calendarSelected: _calendar,
              onCalendar: () {
                _openCalendar();
                _scaffold.currentState?.closeDrawer();
              },
              onSync: () {
                _scaffold.currentState?.closeDrawer();
                sync();
              },
              onReview: () {
                _scaffold.currentState?.closeDrawer();
                review();
              },
              onPeople: people == null
                  ? null
                  : () {
                      _scaffold.currentState?.closeDrawer();
                      people();
                    },
              view: _view,
              now: now,
              onView: (v) {
                _setView(v);
                _scaffold.currentState?.closeDrawer();
              },
            ),
          )
        : null;

    return CallbackShortcuts(
      bindings: {if (sheet) const SingleActivator(LogicalKeyboardKey.escape): _closeSheet},
      child: Scaffold(
        key: _scaffold,
        backgroundColor: RemiColors.panelLow,
        drawer: drawer,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesktopTopBar(
              onQuickAdd: _newReminder,
              onLock: c.onLock,
              amountsHidden: c.hasMoney ? c.hideAmounts : null,
              onToggleAmounts: c.hasMoney ? () => c.setHideAmounts(!c.hideAmounts) : null,
              onMenu: drawer == null ? null : () => _scaffold.currentState?.openDrawer(),
            ),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }

  /// Línea fina a la derecha de un panel.
  Widget _withBorder(Widget child) => DecoratedBox(
    position: DecorationPosition.foreground,
    decoration: const BoxDecoration(border: Border(right: BorderSide(color: RemiColors.line))),
    child: child,
  );
}

/// Panel derecho fijo (tres paneles).
class _DetailPanel extends StatelessWidget {
  const _DetailPanel({required this.reminder, required this.coverHeight});

  final Reminder? reminder;
  final double coverHeight;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    return DecoratedBox(
      decoration: const BoxDecoration(gradient: kPanelGradient),
      child: r == null
          ? const Padding(
              padding: EdgeInsets.all(18),
              child: EmptyNote('Elige un recordatorio para ver su detalle.'),
            )
          : ListView(
              padding: EdgeInsets.zero,
              children: [
                ReminderDetailView(key: ValueKey('detalle-${r.id}'), reminder: r, coverHeight: coverHeight, panel: true),
              ],
            ),
    );
  }
}

/// Detalle que se desliza encima de la lista (ventanas de menos de 1000).
class _DetailSheet extends StatelessWidget {
  const _DetailSheet({required this.reminder, required this.coverHeight, required this.onClose});

  final Reminder reminder;
  final double coverHeight;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final r = reminder;
    return DecoratedBox(
      // Sombra solo hacia la izquierda, sobre la lista.
      decoration: BoxDecoration(
        gradient: kPanelGradient,
        border: const Border(left: BorderSide(color: RemiColors.line)),
        boxShadow: [
          BoxShadow(color: RemiColors.shadow.withValues(alpha: 0.55), blurRadius: 24, offset: const Offset(-8, 0)),
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Stack(
          children: [
            ListView(
              padding: EdgeInsets.zero,
              children: [
                ReminderDetailView(
                  key: ValueKey('detalle-${r.id}'),
                  reminder: r,
                  coverHeight: coverHeight,
                  panel: true,
                  // "Hecho", "Me pagó", "Borrar"…: el panel se cierra.
                  onLeave: onClose,
                ),
              ],
            ),
            Positioned(
              top: 8,
              right: 8,
              child: OverlayIconButton(
                tooltip: 'Cerrar detalle',
                onPressed: onClose,
                icon: const RemiIcon(RemiGlyph.close),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Entra deslizándose desde la derecha.
class _SlideIn extends StatefulWidget {
  const _SlideIn({required this.child});

  final Widget child;

  @override
  State<_SlideIn> createState() => _SlideInState();
}

class _SlideInState extends State<_SlideIn> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 220),
  )..forward();

  late final Animation<Offset> _offset = Tween(begin: const Offset(1, 0), end: Offset.zero).animate(
    CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SlideTransition(position: _offset, child: widget.child);
}
