// Colores y fuentes del tema estilo Punisher (plan, sección 4, y docs/plan-remi.html).
// Dueño: ui-builder. Los demás agentes solo leen estas constantes.
import 'package:flutter/widgets.dart';

abstract final class RemiColors {
  /// Negro mate (fondo).
  static const bg = Color(0xFF0A0A0B);

  /// Gris metal (paneles).
  static const panel = Color(0xFF17181B);

  /// Gris metal claro (tarjetas, bordes fuertes).
  static const panel2 = Color(0xFF26282D);

  /// Líneas finas.
  static const line = Color(0xFF2E3036);

  /// Blanco hueso (texto principal).
  static const bone = Color(0xFFECE8DF);

  /// Texto secundario.
  static const muted = Color(0xFFA9A59C);

  /// Rojo sangre: urgente, vencido, botón principal.
  static const red = Color(0xFFD0101E);

  /// Rojo para texto sobre fondo oscuro (contraste suficiente).
  static const redText = Color(0xFFFF5050);

  /// Fondo rojo muy oscuro (etiqueta "vencidos").
  static const redDark = Color(0xFF2A0B0E);

  // ---- Agregados por ui-builder (fase 1). Solo se agregan, no se renombran. ----

  /// Gris metal más oscuro (barra superior, marco de la portada). `--p1` de la maqueta.
  static const panelLow = Color(0xFF101113);

  /// Gris metal medio (botones secundarios, fila elegida). `--p3` de la maqueta.
  static const panelHigh = Color(0xFF1E2024);

  /// Rojo un poco más claro al pasar el puntero por el botón principal.
  static const redHover = Color(0xFFE01424);

  /// Blanco puro: texto e iconos sobre el rojo.
  static const onRed = Color(0xFFFFFFFF);

  /// Casi negro: texto sobre blanco hueso (avisos con "Deshacer", icono de portada).
  static const ink = Color(0xFF111111);

  /// Negro de sombras y velos.
  static const shadow = Color(0xFF000000);

  /// Eslabón de cadena de los separadores.
  static const chain = Color(0xFFA9A59C);

  /// Barra que une los eslabones.
  static const chainBar = Color(0xFF716E68);

  /// Calavera de adorno entre cadenas.
  static const ornament = Color(0xFF5D5F65);

  /// Borde del círculo para marcar como hecho.
  static const checkBorder = Color(0xFF61636A);

  /// Texto de ayuda dentro de los campos.
  static const hint = Color(0xFF7D7B76);

  /// Borde al pasar el puntero.
  static const hoverLine = Color(0xFF4A4C52);

  // ---- Barra superior y filas de la PC (maqueta `#win`). ----

  /// Arriba del degradado de la barra superior de la PC.
  static const barTop = Color(0xFF1B1C1F);

  /// Abajo del degradado de la barra superior de la PC.
  static const barBottom = Color(0xFF141517);

  /// Borde de la fila elegida (`.row.on` en la maqueta).
  static const selectedLine = Color(0xFF3C3E44);

  // ---- Fondos con tono de la PC: degradado vertical suave más el grano. ----

  /// Arriba del degradado de la barra lateral y del detalle.
  static const panelTop = Color(0xFF1A1B1E);

  /// Abajo del degradado de la barra lateral y del detalle.
  static const panelBottom = Color(0xFF141518);

  /// Arriba del degradado de la lista (panel del medio).
  static const listTop = Color(0xFF131416);

  /// Abajo del degradado de la lista (panel del medio).
  static const listBottom = Color(0xFF0E0F11);

  /// Puntos claros del grano (`--grain` del plan; el alfa lo pone el grano).
  static const grainLight = Color(0xFFFFFFFF);

  /// Puntos oscuros del grano.
  static const grainDark = Color(0xFF000000);

  // Color de cada lista por defecto (cuadradito en "Mis listas").
  static const listPersonal = bone;
  static const listDinero = red;
  static const listCasa = Color(0xFF7D8087);
  static const listSalud = Color(0xFFB8B2A6);
  static const listDocumentos = Color(0xFF55585F);

  // ---- Calendario (fase 5): un color por tipo, siempre junto a su forma. ----
  // Ninguno es rojo: el rojo queda para lo urgente y vencido.
  static const typeFecha = Color(0xFFE2B454);
  static const typeMeDeben = Color(0xFF86C07F);
  static const typeDebo = Color(0xFFE08C4C);
  static const typeFactura = Color(0xFF74A3DA);
  static const typeTarea = bone;
  static const typeMedicina = Color(0xFF5FC4B8);
  static const typeDocumento = Color(0xFFB7A1E0);
  static const typePrestado = Color(0xFFD99BC0);
}

abstract final class RemiFonts {
  /// Títulos grandes, números y la marca.
  static const display = 'BebasNeue';

  /// Texto de interfaz.
  static const body = 'Barlow';

  /// Títulos de sección con "† |" y citas en cursiva.
  static const serif = 'IMFellEnglish';
}
