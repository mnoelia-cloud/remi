// Piezas del estilo visual del plan: títulos con serifa y "† |", citas en
// cursiva, encabezados de grupo con cadena, portadas con la calavera y etiquetas.
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';
import '../art/chains.dart';
import '../art/scenes.dart';
import '../art/skull.dart';
import '../views.dart';

/// Ancho desde el que se usa la PC de tres paneles.
const double kWideLayoutMinWidth = 1000;

/// Windows, Linux o macOS: siempre el diseño de PC, aunque la ventana sea angosta.
bool isDesktopPlatform() => switch (defaultTargetPlatform) {
  TargetPlatform.windows || TargetPlatform.linux || TargetPlatform.macOS => true,
  _ => false,
};

/// Diseño de PC: en una computadora siempre; en el celular o la tableta, desde
/// [kWideLayoutMinWidth] de ancho.
bool isWideLayout(BuildContext context) =>
    isDesktopPlatform() || MediaQuery.sizeOf(context).width >= kWideLayoutMinWidth;

/// Título de sección con serifa: "† | Hoy" (la cruz y la barra en rojo).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.style});

  final String text;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) {
    final st = style ?? Theme.of(context).textTheme.headlineLarge;
    return Semantics(
      header: true,
      child: Text.rich(
        TextSpan(
          children: [
            const TextSpan(text: '† | ', style: TextStyle(color: RemiColors.redText)),
            TextSpan(text: text),
          ],
        ),
        style: st,
        semanticsLabel: text,
      ),
    );
  }
}

/// Cita en cursiva debajo del título: «…» — autor.
class QuoteText extends StatelessWidget {
  const QuoteText(this.quote, {super.key});

  final Quote quote;

  @override
  Widget build(BuildContext context) {
    return Text(
      quote.toString(),
      style: const TextStyle(
        fontFamily: RemiFonts.serif,
        fontStyle: FontStyle.italic,
        fontSize: 17,
        height: 1.35,
        color: RemiColors.muted,
      ),
    );
  }
}

/// Encabezado de grupo: etiqueta "† Vencidos", cantidad a la derecha y una
/// cadena debajo (`.grp` en la maqueta). Los vencidos van en rojo.
class GroupHeader extends StatelessWidget {
  const GroupHeader(this.title, {super.key, this.count, this.late = false, this.countAtEnd = false, this.trailing});

  final String title;
  final int? count;
  final bool late;

  /// Texto a la derecha en lugar de la cantidad (el saldo con una persona).
  final String? trailing;

  /// Cantidad pegada al borde derecho, como en la maqueta (PC). El celular
  /// conserva por ahora su aspecto de la fase 1.
  final bool countAtEnd;

  @override
  Widget build(BuildContext context) {
    final labelStyle = Theme.of(context).textTheme.labelMedium!.copyWith(
      fontWeight: FontWeight.w700,
      color: late ? RemiColors.redText : RemiColors.bone,
    );
    return Semantics(
      header: true,
      label: trailing != null ? '$title, $trailing' : (count == null ? title : '$title, $count'),
      excludeSemantics: true,
      child: Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              // Con countAtEnd la etiqueta ocupa lo que necesita y la cantidad
              // queda al final; si no, el Spacer reparte el espacio con la etiqueta.
              mainAxisAlignment: countAtEnd ? MainAxisAlignment.spaceBetween : MainAxisAlignment.start,
              children: [
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
                    decoration: BoxDecoration(
                      color: late ? RemiColors.redDark : RemiColors.panel2,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text.rich(
                      TextSpan(
                        children: [
                          const TextSpan(text: '† ', style: TextStyle(color: RemiColors.redText)),
                          TextSpan(text: title),
                        ],
                      ),
                      style: labelStyle,
                    ),
                  ),
                ),
                if (countAtEnd) const SizedBox(width: 12) else const Spacer(),
                if (trailing != null)
                  Flexible(
                    child: Text(
                      trailing!,
                      textAlign: TextAlign.end,
                      style: labelStyle.copyWith(color: RemiColors.muted),
                    ),
                  )
                else if (count != null)
                  Text(
                    '$count',
                    style: labelStyle.copyWith(color: late ? RemiColors.redText : RemiColors.muted),
                  ),
              ],
            ),
            const SizedBox(height: 5),
            const ChainLine(height: 10),
          ],
        ),
      ),
    );
  }
}

/// Etiqueta de monto junto al título (`.ti em` en la maqueta).
class AmountTag extends StatelessWidget {
  const AmountTag(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: RemiColors.panel2, borderRadius: BorderRadius.circular(5)),
      child: Text(text, style: Theme.of(context).textTheme.labelMedium!.copyWith(fontWeight: FontWeight.w700)),
    );
  }
}

/// Portada con una escena nocturna y el icono cuadrado de la calavera que
/// sobresale abajo a la izquierda, como una página de Notion.
/// Deja 40 px libres debajo para el icono: el contenido siguiente debe empezar con ese margen.
class CoverHeader extends StatelessWidget {
  const CoverHeader({
    super.key,
    required this.scene,
    this.height = 132,
    this.badge = true,
    this.badgeLeft = 20,
    this.trailing,
    this.fadeTo,
  });

  final RemiScene scene;
  final double height;
  final bool badge;
  final double badgeLeft;

  /// Si se da, la imagen se funde hacia abajo con este color (como
  /// `.hero::before` del plan, algo más suave porque la portada es baja) en
  /// vez de terminar con una línea.
  final Color? fadeTo;

  /// Botón arriba a la derecha (por ejemplo, el candado en el celular).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return SizedBox(
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        fit: StackFit.expand,
        children: [
          Container(
            foregroundDecoration: fadeTo == null
                ? const BoxDecoration(border: Border(bottom: BorderSide(color: RemiColors.line)))
                : BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0, 0.55, 1],
                      colors: [
                        RemiColors.bg.withValues(alpha: 0.08),
                        RemiColors.bg.withValues(alpha: 0.40),
                        fadeTo!,
                      ],
                    ),
                  ),
            child: SceneArt(scene),
          ),
          if (badge) Positioned(left: badgeLeft, bottom: -29, child: const SkullBadge()),
          if (trailing != null) Positioned(top: top + 6, right: 8, child: trailing!),
        ],
      ),
    );
  }
}

/// Botón redondo con fondo oscuro, para ponerlo sobre una portada.
class OverlayIconButton extends StatelessWidget {
  const OverlayIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed});

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      icon: icon,
      style: IconButton.styleFrom(
        backgroundColor: RemiColors.bg.withValues(alpha: 0.72),
        foregroundColor: RemiColors.bone,
        minimumSize: const Size(48, 48),
        side: const BorderSide(color: RemiColors.line),
      ),
    );
  }
}

/// Texto apagado para cuando no hay nada que mostrar.
class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 4),
      child: Text(text, style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: RemiColors.muted)),
    );
  }
}

/// Tarjeta gris con texto, para avisos y resúmenes.
class InfoCard extends StatelessWidget {
  const InfoCard({super.key, required this.child, this.color = RemiColors.panel2});

  final Widget child;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(12)),
      child: child,
    );
  }
}
