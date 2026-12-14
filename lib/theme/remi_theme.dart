// Tema oscuro de Remi (estilo Punisher): negro mate, gris metal, blanco hueso
// y rojo sangre solo para lo urgente, lo vencido y el botón principal.
// Dueño: ui-builder. Colores y fuentes salen solo de tokens.dart.
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

/// Tema de toda la app. El líder lo pone en `MaterialApp(theme: remiTheme())`.
ThemeData remiTheme() {
  const scheme = ColorScheme(
    brightness: Brightness.dark,
    primary: RemiColors.red,
    onPrimary: RemiColors.onRed,
    primaryContainer: RemiColors.redDark,
    onPrimaryContainer: RemiColors.redText,
    secondary: RemiColors.bone,
    onSecondary: RemiColors.bg,
    secondaryContainer: RemiColors.panel2,
    onSecondaryContainer: RemiColors.bone,
    tertiary: RemiColors.muted,
    onTertiary: RemiColors.bg,
    error: RemiColors.redText,
    onError: RemiColors.bg,
    errorContainer: RemiColors.redDark,
    onErrorContainer: RemiColors.redText,
    surface: RemiColors.panel,
    onSurface: RemiColors.bone,
    onSurfaceVariant: RemiColors.muted,
    surfaceDim: RemiColors.bg,
    surfaceBright: RemiColors.panel2,
    surfaceContainerLowest: RemiColors.bg,
    surfaceContainerLow: RemiColors.panelLow,
    surfaceContainer: RemiColors.panel,
    surfaceContainerHigh: RemiColors.panelHigh,
    surfaceContainerHighest: RemiColors.panel2,
    outline: RemiColors.muted,
    outlineVariant: RemiColors.line,
    shadow: RemiColors.shadow,
    scrim: RemiColors.shadow,
    inverseSurface: RemiColors.bone,
    onInverseSurface: RemiColors.ink,
    inversePrimary: RemiColors.red,
    surfaceTint: RemiColors.panel,
  );

  final text = remiTextTheme();
  final roundedSmall = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
  const buttonMin = Size(48, 48);

  return ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    colorScheme: scheme,
    fontFamily: RemiFonts.body,
    textTheme: text,
    primaryTextTheme: text,
    scaffoldBackgroundColor: RemiColors.bg,
    canvasColor: RemiColors.panel,
    cardColor: RemiColors.panel2,
    dividerColor: RemiColors.line,
    hintColor: RemiColors.hint,
    focusColor: RemiColors.redText.withValues(alpha: 0.18),
    hoverColor: RemiColors.bone.withValues(alpha: 0.05),
    splashColor: RemiColors.red.withValues(alpha: 0.16),
    highlightColor: RemiColors.red.withValues(alpha: 0.08),
    // Objetivos táctiles de 48 dp como mínimo, también en la PC.
    materialTapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    iconTheme: const IconThemeData(color: RemiColors.bone, size: 20),
    appBarTheme: AppBarThemeData(
      backgroundColor: RemiColors.panelLow,
      foregroundColor: RemiColors.bone,
      elevation: 0,
      scrolledUnderElevation: 0,
      surfaceTintColor: RemiColors.panelLow,
      centerTitle: false,
      titleTextStyle: text.titleLarge,
    ),
    cardTheme: CardThemeData(
      color: RemiColors.panel2,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    dividerTheme: const DividerThemeData(color: RemiColors.line, thickness: 1, space: 1),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: RemiColors.red,
        foregroundColor: RemiColors.onRed,
        minimumSize: buttonMin,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        shape: roundedSmall,
        textStyle: text.labelLarge,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        backgroundColor: RemiColors.panelHigh,
        foregroundColor: RemiColors.bone,
        minimumSize: buttonMin,
        padding: const EdgeInsets.symmetric(horizontal: 18),
        side: const BorderSide(color: RemiColors.line),
        shape: roundedSmall,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: RemiColors.redText,
        minimumSize: buttonMin,
        shape: roundedSmall,
        textStyle: text.labelLarge,
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(
        foregroundColor: RemiColors.bone,
        minimumSize: buttonMin,
      ),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: RemiColors.red,
      foregroundColor: RemiColors.onRed,
      shape: CircleBorder(),
      elevation: 6,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: RemiColors.panel,
      selectedColor: RemiColors.red,
      disabledColor: RemiColors.panel,
      side: const BorderSide(color: RemiColors.line),
      shape: const StadiumBorder(),
      labelStyle: text.labelLarge?.copyWith(color: RemiColors.bone),
      secondaryLabelStyle: text.labelLarge?.copyWith(color: RemiColors.onRed),
      checkmarkColor: RemiColors.onRed,
      showCheckmark: false,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: RemiColors.bg,
      hintStyle: text.bodyLarge?.copyWith(color: RemiColors.hint),
      labelStyle: text.bodyLarge?.copyWith(color: RemiColors.muted),
      floatingLabelStyle: text.bodyLarge?.copyWith(color: RemiColors.bone),
      errorStyle: text.bodySmall?.copyWith(color: RemiColors.redText),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: RemiColors.line),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: RemiColors.line),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: RemiColors.red, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: RemiColors.redText),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: RemiColors.redText, width: 1.5),
      ),
    ),
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: RemiColors.redText,
      selectionColor: RemiColors.red.withValues(alpha: 0.35),
      selectionHandleColor: RemiColors.red,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? RemiColors.onRed : RemiColors.muted,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? RemiColors.red : RemiColors.panelHigh,
      ),
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected) ? RemiColors.red : RemiColors.line,
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: RemiColors.bone,
      contentTextStyle: text.labelLarge?.copyWith(color: RemiColors.ink),
      actionTextColor: RemiColors.onRed,
      actionBackgroundColor: RemiColors.ink,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      elevation: 8,
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: RemiColors.panel,
      surfaceTintColor: RemiColors.panel,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: RemiColors.line),
      ),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyLarge,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: RemiColors.panel,
      surfaceTintColor: RemiColors.panel,
      modalBackgroundColor: RemiColors.panel,
      showDragHandle: true,
      dragHandleColor: RemiColors.muted,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: RemiColors.panel,
      surfaceTintColor: RemiColors.panel,
      headerBackgroundColor: RemiColors.panelLow,
      headerForegroundColor: RemiColors.bone,
      headerHeadlineStyle: text.headlineMedium,
      todayBorder: const BorderSide(color: RemiColors.redText),
    ),
    timePickerTheme: TimePickerThemeData(
      backgroundColor: RemiColors.panel,
      dialBackgroundColor: RemiColors.panelHigh,
      hourMinuteColor: RemiColors.panelHigh,
      hourMinuteTextColor: RemiColors.bone,
      dialHandColor: RemiColors.red,
      helpTextStyle: text.labelLarge,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: RemiColors.panel2,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: RemiColors.line),
      ),
      textStyle: text.labelMedium,
      waitDuration: const Duration(milliseconds: 400),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: RemiColors.red),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.all(RemiColors.panel2),
    ),
  );
}

/// Tipografía: Bebas Neue para números y la marca, IM Fell English para
/// títulos de sección y citas, Barlow para todo lo demás.
TextTheme remiTextTheme() {
  TextStyle display(double size) => TextStyle(
    fontFamily: RemiFonts.display,
    fontSize: size,
    height: 1,
    letterSpacing: 0.5,
    color: RemiColors.bone,
  );
  TextStyle serif(double size) => TextStyle(
    fontFamily: RemiFonts.serif,
    fontSize: size,
    height: 1.12,
    fontWeight: FontWeight.w400,
    color: RemiColors.bone,
  );
  TextStyle body(double size, [FontWeight weight = FontWeight.w400, Color color = RemiColors.bone]) =>
      TextStyle(
        fontFamily: RemiFonts.body,
        fontSize: size,
        height: 1.35,
        fontWeight: weight,
        color: color,
      );
  return TextTheme(
    displayLarge: display(57),
    displayMedium: display(48),
    displaySmall: display(36),
    headlineLarge: serif(38),
    headlineMedium: serif(29),
    headlineSmall: serif(25),
    titleLarge: serif(22),
    titleMedium: body(16, FontWeight.w600),
    titleSmall: body(14, FontWeight.w600),
    bodyLarge: body(16),
    bodyMedium: body(15),
    bodySmall: body(13, FontWeight.w400, RemiColors.muted),
    labelLarge: body(15, FontWeight.w600),
    labelMedium: body(13, FontWeight.w600),
    labelSmall: body(12, FontWeight.w600),
  );
}
