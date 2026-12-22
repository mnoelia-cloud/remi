// El widget de Android (home_widget 0.11) detrás de una interfaz pequeña, para
// probar el servicio de avisos sin plugins.
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:home_widget/home_widget.dart';

import 'widget_counts.dart';

abstract interface class WidgetPort {
  /// Guarda [data] (ver `encodeWidgetCounts`) y redibuja el widget. No hace
  /// nada si ya tenía lo mismo.
  Future<void> publish(String data);

  /// Uri del toque en el widget que abrió la app, o null.
  Future<Uri?> launchUri();

  /// Toques en el widget con la app abierta.
  Stream<Uri?> get clicks;
}

/// Uri del botón (+). La arma `RemiWidgetProvider.kt`.
const String kWidgetNewUri = 'remi://widget/nuevo';

/// Implementación real. Sirve también en el isolate de fondo de Android: su
/// motor registra los plugins nativos.
class HomeWidgetPort implements WidgetPort {
  const HomeWidgetPort();

  static const String androidProvider = 'com.remiapp.remi.RemiWidgetProvider';

  @override
  Future<void> publish(String data) async {
    if (await HomeWidget.getWidgetData<String>(kWidgetDataKey) == data) return;
    await HomeWidget.saveWidgetData<String>(kWidgetDataKey, data);
    await HomeWidget.updateWidget(qualifiedAndroidName: androidProvider);
  }

  @override
  Future<Uri?> launchUri() => HomeWidget.initiallyLaunchedFromHomeWidget();

  @override
  Stream<Uri?> get clicks => HomeWidget.widgetClicked;
}

/// El widget de este dispositivo: solo hay en Android.
WidgetPort? deviceWidgetPort() =>
    !kIsWeb && Platform.isAndroid ? const HomeWidgetPort() : null;
