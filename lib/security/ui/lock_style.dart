// Estilos de las pantallas de seguridad, solo con colores y fuentes de
// lib/theme/tokens.dart (no dependen del tema de la app).
import 'package:material_ui/material_ui.dart';

import '../../theme/tokens.dart';

abstract final class LockStyle {
  static const title = TextStyle(
    fontFamily: RemiFonts.display,
    fontSize: 34,
    height: 1.1,
    letterSpacing: 0.5,
    color: RemiColors.bone,
  );

  static const body = TextStyle(
    fontFamily: RemiFonts.body,
    fontSize: 17,
    height: 1.35,
    color: RemiColors.muted,
  );

  static const strong = TextStyle(
    fontFamily: RemiFonts.body,
    fontSize: 17,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: RemiColors.bone,
  );

  static const error = TextStyle(
    fontFamily: RemiFonts.body,
    fontSize: 16,
    height: 1.35,
    fontWeight: FontWeight.w600,
    color: RemiColors.redText,
  );

  static const quote = TextStyle(
    fontFamily: RemiFonts.serif,
    fontStyle: FontStyle.italic,
    fontSize: 18,
    height: 1.3,
    color: RemiColors.muted,
  );

  static const code = TextStyle(
    fontFamily: RemiFonts.body,
    fontSize: 26,
    fontWeight: FontWeight.w700,
    letterSpacing: 2,
    color: RemiColors.bone,
  );

  static final primaryButton = FilledButton.styleFrom(
    backgroundColor: RemiColors.red,
    foregroundColor: RemiColors.bone,
    disabledBackgroundColor: RemiColors.panel2,
    disabledForegroundColor: RemiColors.muted,
    minimumSize: const Size(220, 52),
    textStyle: const TextStyle(
      fontFamily: RemiFonts.body,
      fontSize: 18,
      fontWeight: FontWeight.w700,
    ),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
  );

  static final secondaryButton = TextButton.styleFrom(
    foregroundColor: RemiColors.bone,
    minimumSize: const Size(48, 48),
    textStyle: const TextStyle(
      fontFamily: RemiFonts.body,
      fontSize: 16,
      fontWeight: FontWeight.w600,
      decoration: TextDecoration.underline,
      decorationColor: RemiColors.muted,
    ),
  );

  static InputDecoration field(String label, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        labelStyle: body,
        hintStyle: body.copyWith(color: RemiColors.line),
        filled: true,
        fillColor: RemiColors.bg,
        counterText: '',
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: RemiColors.line),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(8),
          borderSide: const BorderSide(color: RemiColors.red, width: 2),
        ),
      );

  static const fieldText = TextStyle(
    fontFamily: RemiFonts.body,
    fontSize: 18,
    color: RemiColors.bone,
  );
}

/// Fondo negro, centrado y con desplazamiento si la pantalla es baja.
class LockScaffold extends StatelessWidget {
  const LockScaffold({super.key, required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: RemiColors.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: children,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
