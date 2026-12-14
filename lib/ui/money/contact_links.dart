// Enlaces para mandar el mensaje de cobro: WhatsApp y SMS. Remi no se conecta
// a internet: solo le pide al sistema que abra la otra app con el texto listo,
// y la persona decide si lo envía.
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:url_launcher/url_launcher.dart';

/// Teléfono solo con dígitos y con código de país, como lo pide WhatsApp.
///
/// - Quita espacios, guiones, paréntesis y el "+".
/// - "00" adelante es el prefijo internacional: se quita.
/// - El 0 de larga distancia adelante se quita ("011…" → "11…").
/// - El "15" de los celulares argentinos, justo después del código de área
///   (de 2, 3 o 4 dígitos), se quita: "011 15 2345 6789" → 11 2345 6789.
/// - Un número argentino de 10 dígitos ("11 2345 6789") lleva 549 adelante.
/// - "54" sin el 9 de celular ("54 11 2345 6789") pasa a 549.
/// - Con "+" de otro país, queda como está.
///
/// Devuelve "" si no hay dígitos.
String normalizePhone(String raw) {
  var d = raw.replaceAll(RegExp(r'\D'), '');
  if (d.isEmpty) return '';
  final international = raw.trimLeft().startsWith('+') || d.startsWith('00');
  if (d.startsWith('00')) d = d.substring(2);
  if (international) {
    if (!d.startsWith('54')) return d;
    final national = d.substring(2);
    // Ya está como lo quiere WhatsApp: 54 9 y los 10 dígitos.
    if (national.length == 11 && national.startsWith('9')) return d;
    final ten = _withoutMobile15(national);
    return ten.length == 10 ? '549$ten' : d;
  }
  final ten = _withoutMobile15(d.startsWith('0') ? d.substring(1) : d);
  if (ten.length == 10) return '549$ten';
  if (d.length == 12 && d.startsWith('54') && !d.startsWith('549')) return '549${d.substring(2)}';
  return d;
}

/// Si quedan 12 dígitos con "15" justo después del código de área, lo quita
/// (quedan 10). Buenos Aires (11) tiene código de 2 dígitos; el resto, de 3
/// (Córdoba, 351) o de 4 (Bariloche, 2944).
String _withoutMobile15(String n) {
  if (n.length != 12) return n;
  for (final area in n.startsWith('11') ? const [2, 3, 4] : const [3, 4]) {
    if (n.substring(area, area + 2) == '15') return n.substring(0, area) + n.substring(area + 2);
  }
  return n;
}

/// `whatsapp://send?phone=<dígitos>&text=…` (espacios como %20).
Uri whatsappUri(String phoneDigits, String text) =>
    Uri.parse('whatsapp://send?phone=$phoneDigits&text=${Uri.encodeComponent(text)}');

/// `sms:+<dígitos>?body=…`.
Uri smsUri(String phoneDigits, String text) =>
    Uri.parse('sms:+$phoneDigits?body=${Uri.encodeComponent(text)}');

/// El SMS se ofrece solo en el celular Android.
bool smsAvailable() => defaultTargetPlatform == TargetPlatform.android;

/// Los únicos enlaces que Remi abre: WhatsApp y SMS.
bool isContactLink(Uri uri) => uri.scheme == 'whatsapp' || uri.scheme == 'sms';

/// Abre WhatsApp o SMS con `url_launcher`. Cualquier otro enlace (por ejemplo,
/// una página web) se rechaza: Remi nunca abre internet.
Future<bool> openContactLink(Uri uri) async {
  if (!isContactLink(uri)) return false;
  try {
    return await launchUrl(uri, mode: LaunchMode.externalApplication);
  } catch (_) {
    return false;
  }
}
