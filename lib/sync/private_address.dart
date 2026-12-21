// Solo redes privadas: la sincronización nunca sale a internet. Se reexporta
// desde network.dart.
library;

import 'dart:io';

/// `true` si [address] es de una red local: 10/8, 172.16/12, 192.168/16,
/// 169.254/16, `fc00::/7` y `fe80::/10` (y las IPv4 escritas como `::ffff:a.b.c.d`).
///
/// No cuenta como privada: `0.0.0.0`, 100.64/10 (CGNAT), multidifusión ni
/// ninguna dirección pública. El bucle local (127/8, `::1`) solo se acepta con
/// [allowLoopback], que usan las pruebas.
bool isPrivateAddress(InternetAddress address, {bool allowLoopback = false}) {
  final raw = address.rawAddress;
  if (raw.length == 4) return _privateV4(raw, allowLoopback);
  if (raw.length != 16) return false;
  var mappedPrefixZero = true;
  for (var i = 0; i < 10; i++) {
    if (raw[i] != 0) mappedPrefixZero = false;
  }
  if (mappedPrefixZero && raw[10] == 0xff && raw[11] == 0xff) {
    return _privateV4(raw.sublist(12), allowLoopback);
  }
  var isLoopback = raw[15] == 1;
  for (var i = 0; i < 15; i++) {
    if (raw[i] != 0) isLoopback = false;
  }
  if (isLoopback) return allowLoopback;
  if ((raw[0] & 0xfe) == 0xfc) return true; // fc00::/7
  if (raw[0] == 0xfe && (raw[1] & 0xc0) == 0x80) return true; // fe80::/10
  return false;
}

bool _privateV4(List<int> b, bool allowLoopback) {
  if (b[0] == 10) return true;
  if (b[0] == 172 && b[1] >= 16 && b[1] <= 31) return true;
  if (b[0] == 192 && b[1] == 168) return true;
  if (b[0] == 169 && b[1] == 254) return true;
  if (b[0] == 127) return allowLoopback;
  return false;
}
