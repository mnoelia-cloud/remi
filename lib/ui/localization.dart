// Idioma de la app: español. El líder los pone en MaterialApp:
//
//   MaterialApp(
//     theme: remiTheme(),
//     locale: remiLocale,
//     supportedLocales: remiSupportedLocales,
//     localizationsDelegates: remiLocalizationsDelegates,
//     ...
//   )
//
// Los delegados de material_ui cubren Material, Cupertino y Widgets y cargan los
// datos de fechas de intl para 'es' (los usan el selector de fecha y de hora).
// Los textos propios de Remi (format.dart) no necesitan inicializar intl.
import 'package:material_ui/material_ui.dart';

const Locale remiLocale = Locale('es');

const List<Locale> remiSupportedLocales = [Locale('es')];

const List<LocalizationsDelegate<dynamic>> remiLocalizationsDelegates = GlobalMaterialLocalizations.delegates;
