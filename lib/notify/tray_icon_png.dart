// Icono propio de Remi para la bandeja y las notificaciones de Windows: una
// calavera genérica en pixel art (dibujo propio, no un logo de terceros),
// generada como PNG en código para no depender de archivos de recursos.
import 'dart:io' show ZLibCodec;
import 'dart:typed_data';

import '../theme/tokens.dart';

/// Dibujo de 16×16. 'x' transparente, '.' fondo, '#' hueso, 'r' rojo.
const List<String> skullPixels = [
  'x..............x',
  '.....######.....',
  '...##########...',
  '..############..',
  '.##############.',
  '.###rr####rr###.',
  '.##rrrr##rrrr##.',
  '.##rrrr##rrrr##.',
  '.###rr####rr###.',
  '.######..######.',
  '..#####..#####..',
  '...##########...',
  '...#.#.##.#.#...',
  '...##########...',
  '................',
  'x..............x',
];

/// Píxeles RGBA del dibujo, agrandado [scale] veces (sin suavizar).
Uint8List skullRgba({int scale = 1}) {
  final size = skullPixels.length * scale;
  final out = Uint8List(size * size * 4);
  final colors = <String, int>{
    'x': 0x00000000,
    '.': RemiColors.bg.toARGB32(),
    '#': RemiColors.bone.toARGB32(),
    'r': RemiColors.red.toARGB32(),
  };
  for (var y = 0; y < size; y++) {
    final row = skullPixels[y ~/ scale];
    for (var x = 0; x < size; x++) {
      final argb = colors[row[x ~/ scale]] ?? 0;
      final i = (y * size + x) * 4;
      out[i] = (argb >> 16) & 0xFF;
      out[i + 1] = (argb >> 8) & 0xFF;
      out[i + 2] = argb & 0xFF;
      out[i + 3] = (argb >> 24) & 0xFF;
    }
  }
  return out;
}

/// PNG del icono: 32×32 con [scale] 2 (bandeja) o 64×64 con 4 (notificaciones).
Uint8List remiSkullPng({int scale = 2}) {
  final size = skullPixels.length * scale;
  return encodePng(size, size, skullRgba(scale: scale));
}

/// Codifica RGBA de 8 bits como PNG (sin filtro, compresión zlib).
Uint8List encodePng(int width, int height, Uint8List rgba) {
  if (rgba.length != width * height * 4) {
    throw ArgumentError.value(rgba.length, 'rgba', 'Tamaño incorrecto');
  }
  final raw = BytesBuilder(copy: false);
  for (var y = 0; y < height; y++) {
    raw.addByte(0); // filtro "ninguno" en cada fila
    raw.add(Uint8List.sublistView(rgba, y * width * 4, (y + 1) * width * 4));
  }
  final header = ByteData(13)
    ..setUint32(0, width)
    ..setUint32(4, height)
    ..setUint8(8, 8) // bits por canal
    ..setUint8(9, 6) // RGBA
    ..setUint8(10, 0)
    ..setUint8(11, 0)
    ..setUint8(12, 0);
  final png = BytesBuilder(copy: false)
    ..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  _chunk(png, 'IHDR', header.buffer.asUint8List());
  _chunk(png, 'IDAT', ZLibCodec(level: 9).encode(raw.takeBytes()));
  _chunk(png, 'IEND', const []);
  return png.takeBytes();
}

void _chunk(BytesBuilder out, String type, List<int> data) {
  final typeBytes = type.codeUnits;
  final length = ByteData(4)..setUint32(0, data.length);
  out
    ..add(length.buffer.asUint8List())
    ..add(typeBytes)
    ..add(data);
  final crc = ByteData(4)..setUint32(0, crc32([...typeBytes, ...data]));
  out.add(crc.buffer.asUint8List());
}

final List<int> _crcTable = List<int>.generate(256, (n) {
  var c = n;
  for (var k = 0; k < 8; k++) {
    c = (c & 1) != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
  }
  return c;
});

/// CRC-32 (el de PNG y zlib).
int crc32(List<int> bytes) {
  var c = 0xFFFFFFFF;
  for (final b in bytes) {
    c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
  }
  return c ^ 0xFFFFFFFF;
}
