import 'dart:io' show zlib;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:remi/notify/tray_icon_png.dart';
import 'package:remi/theme/tokens.dart';

int u32(List<int> b, int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];

void main() {
  test('CRC-32 de referencia', () {
    expect(crc32('123456789'.codeUnits), 0xCBF43926);
  });

  test('el dibujo es de 16×16', () {
    expect(skullPixels, hasLength(16));
    for (final row in skullPixels) {
      expect(row.length, 16);
      expect(row, matches(RegExp(r'^[x.#r]+$')));
    }
  });

  test('PNG válido de 32×32 con chunks y CRC correctos', () {
    final png = remiSkullPng(scale: 2);
    expect(png.sublist(0, 8), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);

    var offset = 8;
    final types = <String>[];
    final idat = BytesBuilder();
    while (offset < png.length) {
      final length = u32(png, offset);
      final type = String.fromCharCodes(png.sublist(offset + 4, offset + 8));
      final data = png.sublist(offset + 8, offset + 8 + length);
      final crc = u32(png, offset + 8 + length);
      expect(crc, crc32([...type.codeUnits, ...data]), reason: type);
      types.add(type);
      if (type == 'IHDR') {
        expect(u32(data, 0), 32);
        expect(u32(data, 4), 32);
        expect(data[8], 8); // bits
        expect(data[9], 6); // RGBA
      }
      if (type == 'IDAT') idat.add(data);
      offset += 12 + length;
    }
    expect(types, ['IHDR', 'IDAT', 'IEND']);

    final raw = zlib.decode(idat.takeBytes());
    expect(raw.length, 32 * (1 + 32 * 4));
  });

  test('colores de tokens.dart: esquina transparente, hueso y ojos rojos', () {
    final rgba = skullRgba();
    List<int> pixel(int x, int y) => rgba.sublist((y * 16 + x) * 4, (y * 16 + x) * 4 + 4);
    int argb(List<int> p) => (p[3] << 24) | (p[0] << 16) | (p[1] << 8) | p[2];
    expect(pixel(0, 0)[3], 0);
    expect(argb(pixel(5, 1)), RemiColors.bone.toARGB32());
    expect(argb(pixel(4, 5)), RemiColors.red.toARGB32());
    expect(argb(pixel(1, 0)), RemiColors.bg.toARGB32());
  });

  test('rechaza tamaños que no coinciden', () {
    expect(() => encodePng(2, 2, Uint8List(3)), throwsArgumentError);
  });
}
