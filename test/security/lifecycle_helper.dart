// En las pruebas, el ciclo de vida hay que recorrerlo paso a paso (la app real
// lo hace sola): resumed ↔ inactive ↔ hidden ↔ paused.
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const _order = [
  AppLifecycleState.resumed,
  AppLifecycleState.inactive,
  AppLifecycleState.hidden,
  AppLifecycleState.paused,
];

void moveLifecycle(WidgetTester tester, AppLifecycleState target) {
  var i = _order.indexOf(tester.binding.lifecycleState ?? AppLifecycleState.resumed);
  if (i < 0) {
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    i = 0;
  }
  final j = _order.indexOf(target);
  while (i != j) {
    i += i < j ? 1 : -1;
    tester.binding.handleAppLifecycleStateChanged(_order[i]);
  }
}

/// Deja la app en `resumed` al terminar la prueba.
void resetLifecycleAfter(WidgetTester tester) =>
    addTearDown(() => moveLifecycle(tester, AppLifecycleState.resumed));
