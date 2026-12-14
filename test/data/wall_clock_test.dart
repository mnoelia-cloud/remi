import 'package:flutter_test/flutter_test.dart';
import 'package:remi/data/ids.dart';
import 'package:remi/data/wall_clock.dart';

void main() {
  test('formato de ancho fijo con milisegundos', () {
    expect(formatWallClock(DateTime(2026, 1, 2, 3, 4, 5, 6, 7)), '2026-01-02T03:04:05.006');
    expect(formatWallClock(DateTime(2026, 12, 31, 23, 59, 59, 999)), '2026-12-31T23:59:59.999');
  });

  test('ida y vuelta conserva la hora local de pared', () {
    final t = DateTime(2027, 2, 28, 18, 45, 10, 250);
    final back = parseWallClock(formatWallClock(t));
    expect(back, t);
    expect(back.isUtc, isFalse);
  });

  test('el texto ordena igual que las fechas', () {
    final dates = [
      DateTime(2027, 1, 1),
      DateTime(2026, 12, 31, 23, 59),
      DateTime(2026, 2, 1, 9),
      DateTime(2026, 12, 31, 8),
    ];
    final byText = [...dates]..sort((a, b) => formatWallClock(a).compareTo(formatWallClock(b)));
    final byDate = [...dates]..sort();
    expect(byText, byDate);
  });

  test('una hora UTC se pasa a local antes de guardar', () {
    final utc = DateTime.utc(2026, 12, 12, 15);
    expect(parseWallClock(formatWallClock(utc)), utc.toLocal());
  });

  test('newId: formato UUID v4 y sin repetidos', () {
    final ids = {for (var i = 0; i < 1000; i++) newId()};
    expect(ids, hasLength(1000));
    final re = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    expect(ids.every(re.hasMatch), isTrue);
  });
}
