import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/launch_args.dart';

void main() {
  test('sin argumentos: ventana visible', () {
    final a = LaunchArgs.parse(const []);
    expect([a.summary, a.hidden, a.fromNotification, a.startHidden], [false, false, false, false]);
  });

  test('--resumen (tarea de las 00:00)', () {
    final a = LaunchArgs.parse(const ['--resumen']);
    expect(a.summary, isTrue);
    expect(a.startHidden, isTrue);
  });

  test('--oculto (inicio con Windows)', () {
    final a = LaunchArgs.parse(const ['--oculto']);
    expect(a.hidden, isTrue);
    expect(a.summary, isFalse);
    expect(a.startHidden, isTrue);
  });

  test('notificación con Remi cerrado, sin importar mayúsculas', () {
    expect(LaunchArgs.parse(const ['-ToastActivated']).fromNotification, isTrue);
    expect(LaunchArgs.parse(const ['-toastactivated']).fromNotification, isTrue);
    expect(LaunchArgs.parse(const ['-Embedding']).startHidden, isTrue);
  });

  test('argumentos desconocidos no esconden la ventana', () {
    expect(LaunchArgs.parse(const ['--otra', 'cosa']).startHidden, isFalse);
  });
}
