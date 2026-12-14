# Plan de Remi

Remi es una app de recordatorios (fechas, deudas, pagos y más) para **una sola persona**, en un **Samsung S25 Ultra (Android)** y una **PC con Windows**. Este archivo es la guía de trabajo del equipo de agentes. El plan completo, con los diseños, está en [docs/plan-remi.html](docs/plan-remi.html) (es la misma página publicada).

## Reglas que no se negocian

- **Costo $0.** Sin APIs de pago, sin nube, sin servidores, sin tiendas de pago, sin anuncios ni analíticas. La app **no usa internet**: solo la red local para sincronizar (fase 3).
- **Seguridad fuerte en los dos dispositivos.** Base de datos cifrada (AES-256), clave en el Android Keystore o protegida por Windows (DPAPI), nunca en texto plano.
- **PC: desbloqueo solo con PIN** (no Windows Hello). Celular: huella/rostro o PIN.
- **Resumen diario a las 00:00 en la PC.**
- **Notificaciones discretas** por defecto: solo cantidades ("3 para hoy · 2 vencidos"), sin nombres ni montos.
- Interfaz en **español**. Tema estilo Punisher con **dibujos propios**: nunca el logo de Marvel ni imágenes de terceros.

## Decisiones técnicas (verificadas por el líder)

| Tema | Decisión |
|---|---|
| Framework | Flutter 3.50 (Dart 3.14), un solo código para Android y Windows |
| Material | Importar `package:material_ui/material_ui.dart` (`package:flutter/material.dart` está obsoleto en esta versión) |
| Base de datos | drift 2.36 + `package:sqlite3` 3.9 con **SQLite3 Multiple Ciphers** (`hooks: user_defines: sqlite3: source: sqlite3mc` en pubspec). Abrir con `PRAGMA cipher = 'sqlcipher'`, `PRAGMA legacy = 4`, `PRAGMA key = "x'<hex>'"` (AES-256, compatible con SQLCipher 4). Probado en `test/smoke/cipher_smoke_test.dart`. Los paquetes `sqlcipher_flutter_libs` y `sqlite3_flutter_libs` están en fin de vida: no usarlos. |
| Claves | `flutter_secure_storage` + `cryptography` (Argon2id 64 MiB t=3 p=4, AES-256-GCM). En Windows, el plugin guarda todo en un solo `flutter_secure_storage.dat` cifrado con DPAPI que reescribe entero y **borra si no puede descifrarlo**: ahí va solo lo de seguridad; los datos de avisos van en un archivo propio escrito en temporal + renombrado. En Android: Keystore |
| Huella | `local_auth_android` (solo Android, textos del diálogo en español). `MainActivity` es `FlutterFragmentActivity` con `FLAG_SECURE`; el manifiesto tiene `USE_BIOMETRIC`. Sin `local_auth`, para que Windows Hello no entre en la PC |
| Avisos | `flutter_local_notifications` 23 (Android y Windows; exige `compileSdk` 37 y el componente ATL de Visual Studio en Windows) + `timezone` + `flutter_timezone` |
| PC | `tray_manager`, `launch_at_startup`; la ventana la maneja el runner en C++ (una sola instancia, cerrar a la bandeja); Programador de tareas con `schtasks` |
| Iconos | Calavera propia (`SkullPainter.skullPath`), generados con `tool/icons/make_icons_test.dart` para Android (`mipmap-*`) y Windows (`app_icon.ico`) |
| Entorno | Llamar a Flutter siempre con `tool/flutter.ps1` (entorno fijo: si cambia, se recompilan los hooks nativos). Android SDK con plataformas 36 y 37.0, build-tools 36 y 37, NDK 28.2.13676358 y CMake 3.22.1 |
| Smart App Control | El usuario lo desactivó (13 dic 2026) y se instaló el componente ATL: Windows compila. Remi para la PC corre desde una copia en `%USERPROFILE%\Remi`, no desde `build/` (registra el inicio con Windows y la tarea de las 00:00 con la ruta de su .exe). Nunca cambiar Smart App Control por el usuario |
| Capturas | `tool/screens/render_screens_test.dart` dibuja la PC con los datos de ejemplo en 9 tamaños de pantalla y deja los PNG en `build/screens/`, para comparar con la maqueta del plan sin abrir la app |
| Fechas | `intl` con `es`, `flutter_localizations` |
| Fuentes | Incluidas en `assets/fonts` (OFL): `BebasNeue`, `Barlow` (400/500/600/700), `IMFellEnglish` (normal y cursiva) |

## Estructura y dueños (nadie edita carpetas ajenas)

| Carpeta o archivo | Dueño |
|---|---|
| `PLAN.md`, `CLAUDE.md`, `pubspec.yaml`, `analysis_options.yaml`, `lib/main.dart`, `lib/app/` (unión de piezas), `test/app/`, `docs/`, `tool/`, iconos de la app (`mipmap-*/ic_launcher.png`, `app_icon.ico`), `MainActivity.kt` | **líder** |
| `lib/domain/`, `lib/data/`, `test/domain/`, `test/data/` | **data-engineer** |
| `lib/ui/`, `lib/theme/`, `test/ui/` | **ui-builder** |
| `lib/notify/`, `windows/`, `android/` (salvo lo que ya dejó el líder), `test/notify/` | **notifications-engineer** |
| `lib/security/`, `lib/sync/`, `test/security/`, `test/sync/` | **security-sync-engineer** |
| `test/` (todo lo demás), `integration_test/` | **qa-tester** |
| (solo lectura) | **reviewer** |

Si necesitas un paquete nuevo o cambiar un archivo de otro, **no lo hagas**: anótalo en tu informe final y el líder lo decide.

## Contratos compartidos (firmas fijas)

Escritos por el líder para que todos trabajen en paralelo. Se pueden **agregar** cosas; **renombrar o borrar** solo con el líder.

- `lib/domain/models.dart`: `Reminder`, `ReminderType` (8 tipos), `RepeatRule`, `Person`, `Payment`, `PlannedAlert`, `AlertKind`.
- `lib/domain/repository.dart`: `ReminderRepository` (`watchAll`, `watchActive`, `byId`, `save`, `delete`, `complete`, `undoComplete`, `close`).
- `lib/domain/recurrence.dart`: `DateTime? nextOccurrence(RepeatRule rule, DateTime from)`.
- `lib/domain/today.dart`: `DaySummary summarize(List<Reminder> items, DateTime now, {int proximosDias})` y `DaySummary.discreetLine`.
- `lib/domain/alerts.dart`: `List<PlannedAlert> plannedAlertsFor(Reminder r, DateTime now, {int maxCount})`.
- `lib/theme/tokens.dart`: `RemiColors`, `RemiFonts`.

Las versiones iniciales de `recurrence`, `today` y `alerts` funcionan pero son básicas; data-engineer las completa y las prueba sin cambiar las firmas.

### Puntos de unión que entrega cada agente (el líder los conecta en `lib/main.dart`)

- **data-engineer**: `Future<RemiDatabase> openRemiDatabase({required List<int> key, String? path})`, `DriftReminderRepository(RemiDatabase db, {required String deviceId})`, `InMemoryReminderRepository` y `List<Reminder> sampleReminders(DateTime now)`.
- **security-sync-engineer**: `LockGate({required Widget Function(BuildContext context, List<int> dbKey, VoidCallback lockNow) builder})`, que muestra la configuración inicial o el bloqueo y, al desbloquear, entrega la clave de la base. También `AutoLock` (bloqueo por inactividad y al minimizar).
- **notifications-engineer**: `NotificationService` (`init`, `reschedule(List<Reminder> active)`, `onAction` para "Hecho" y "Posponer"), `SummaryCache` (cantidades para el resumen sin abrir la base) y `DesktopShell` (bandeja, cerrar a la bandeja, inicio con Windows, aviso de las 00:00 y tarea programada de respaldo).
- **ui-builder**: `ThemeData remiTheme()` y `RemiHome({required ReminderRepository repository, VoidCallback? onLock, DateTime Function()? clock})`.

## Fase 1 · Base segura (en curso)

Termina cuando en la PC y en el S25: se crea el PIN, se desbloquea, la base está cifrada, la pantalla Hoy muestra lo vencido, lo de hoy y lo próximo, se crean, editan, posponen y borran fechas, tareas y facturas con repeticiones, "Hecho" en algo que se repite crea el siguiente, llegan los avisos con la app cerrada y en la PC aparece el resumen de las 00:00.

### data-engineer
1. Esquema drift en `lib/data/db/` (recordatorios, personas, pagos, dispositivos) con todos los campos de `models.dart`, incluidos los de sincronización.
2. `openRemiDatabase`: clave de 32 bytes como `x'hex'`, modo SQLCipher 4, archivo en la carpeta de soporte de la app; comprobar con `SELECT sqlite3mc_version()` que no se cargó un SQLite sin cifrado y fallar si es así. Constructor para pruebas en memoria.
3. `DriftReminderRepository` e `InMemoryReminderRepository` con la misma conducta: borrado lógico, `updatedAt` y `originDevice`, `complete` crea el siguiente si se repite, `undoComplete` lo revierte.
4. Completar `nextOccurrence` (intervalos, días de la semana, `until`, 29/30/31, años bisiestos), `summarize` y `plannedAlertsFor` con las reglas del plan: fecha 3 días antes a las 9:00 y el mismo día a las 8:00; me deben el día del vencimiento a las 9:00 y luego cada 3 días; debo 2 días antes y el día; factura 3 días antes y el día; tarea y medicina a la hora; documento 30 y 7 días antes; prestado a las 2 semanas y luego cada semana; los de "todo el día" usan las 9:00.
5. `sampleReminders(now)` con los datos de ejemplo de la maqueta.
6. Pruebas en `test/domain/` y `test/data/` (incluida una que abre la base con otra clave y falla).

### security-sync-engineer (en la fase 1, solo seguridad)
1. Clave aleatoria de 32 bytes para la base (`Random.secure`).
2. **PC:** la clave de la base se guarda **solo envuelta** (AES-256-GCM) con una clave derivada del PIN (Argon2id con sal propia; parámetros que tarden entre 0,3 y 1 s en la PC, medidos) y otra copia envuelta con el código de recuperación. **Android:** clave en almacenamiento seguro (Keystore) y desbloqueo con huella/rostro (`local_auth`) o PIN.
3. PIN de al menos 6 dígitos; código de recuperación mostrado **una sola vez** que permite poner un PIN nuevo.
4. Espera creciente tras fallos (30 s, 1 min, 5 min, 15 min…), que sobrevive a cerrar la app.
5. `AutoLock`: a los 5 minutos sin uso (configurable) y al minimizar o pasar a segundo plano.
6. Pantallas en `lib/security/ui/` con los colores de `tokens.dart`: configuración inicial (crear PIN, mostrar y confirmar el código) y bloqueo (teclado de PIN, botón de huella en Android, calavera).
7. Pruebas en `test/security/`.

### notifications-engineer
1. `NotificationService` para Android y Windows: zona horaria local, permisos (notificaciones y alarmas exactas), `reschedule` (cancela y vuelve a programar con `plannedAlertsFor`, ids estables, tope razonable), texto discreto por defecto, botones "Hecho" y "Posponer 1 h" que llaman a `onAction`.
2. Android: permisos y receptores del manifiesto según el README del plugin (incluido el reinicio del celular), desugaring en `android/app/build.gradle.kts`. Mantener `USE_BIOMETRIC`, `allowBackup="false"` y `FlutterFragmentActivity`.
3. `SummaryCache`: guarda en almacenamiento seguro solo los vencimientos de los activos (sin títulos ni montos) para que el resumen de las 00:00 funcione aunque Remi esté bloqueado.
4. `DesktopShell` (Windows): icono en la bandeja con menú (Abrir, Bloquear, Salir), cerrar la ventana la esconde en la bandeja, inicio con Windows minimizado, aviso a las 00:00 con "Abrir" y "Recordar a las 8:00", y tarea programada diaria a las 00:00 con "ejecutar en cuanto sea posible" (XML de `schtasks`) que abre Remi con `--resumen`. Una sola instancia.
5. Pruebas en `test/notify/` de la lógica pura (ids, textos, próxima medianoche, XML de la tarea).

### ui-builder
1. `remiTheme()` oscuro con los colores y fuentes de `tokens.dart`, y componentes del estilo visual del plan publicado: portadas con escenas nocturnas dibujadas por código (ciudad con lluvia, cadenas, persianas, farol…; ver el objeto `SC` en el script de `docs/plan-remi.html`), icono cuadrado con la calavera, separadores de cadenas, títulos con serifa "† |", citas en cursiva, tarjetas y etiquetas.
2. PC (ancho ≥ 1000): tres paneles como la maqueta `#win` del plan: tarjetas (Hoy, Programados, Deudas, Pagos, Urgentes, Hechos), "Mis listas", estado de seguridad abajo; lista agrupada (Vencidos, Hoy, Próximos 30 días); panel de detalle.
3. Celular (ancho < 1000): pestañas Hoy · Calendario · (+) · Dinero · Ajustes. Calendario y Dinero muestran solo un aviso de "llega en la fase 2/4".
4. Pantalla Hoy con `summarize`: marcar hecho con "Deshacer", fechas relativas en español ("hace 2 días", "ayer", "08:00", "mar 15 dic"), vencidos en rojo, montos.
5. Crear y editar (tipo, título, fecha, hora o todo el día, repetición, lista, monto en facturas, avisos por defecto del tipo, notas), borrar con "Deshacer" y posponer (1 hora, esta noche 20:00, mañana 9:00, la próxima semana).
6. Accesibilidad: objetivos de al menos 48 dp, etiquetas `Semantics`, texto escalable.
7. Pruebas de widgets en `test/ui/` con un repositorio falso propio.

### Después de los constructores
- **qa-tester**: pruebas que cruzan piezas en `test/flows/` con `RemiApp` completo y dobles (sin tocar datos reales). `integration_test/` en dispositivo queda para cuando se pueda ejecutar en la PC (Smart App Control) o haya emulador.
- **reviewer**: revisa todo contra este plan, con foco en seguridad.
- **líder**: une todo en `lib/main.dart` y `lib/app/`, compila para Windows y Android y actualiza este archivo.

### Estado (13 dic 2026)
- Constructores, qa-tester y una ronda completa de correcciones del revisor terminadas: **589 pruebas pasan** (ninguna omitida) y `flutter analyze` sin problemas. APK release y Windows release compilados; el usuario confirmó que Remi funciona en el celular y en la PC.
- Rediseño de la PC igual a la maqueta del plan y adaptable:
  - tres paneles desde 1000 px, con columnas proporcionales, la lista pegada a la separación y una escala continua (`clamp(min(ancho/1536, alto/768), 1, 1.35)`): 1,25x a 1920x1080;
  - fondo con el grano y los degradados del plan, y la portada fundida con la lista;
  - dos paneles entre 700 y 999 px, con el detalle deslizante;
  - una columna con menú por debajo de 700 px;
  - en la PC nunca se usa el diseño del celular.
- La prueba de tiempo de Argon2 exige el límite solo con `REMI_TIMING=1`, porque en la suite completa compite por CPU.
- Revisión, todo **arreglado**:
  - rutas visibles sobre el bloqueo (`lib/app` las quita sin animación);
  - AutoLock cuenta la actividad en toda la app;
  - posponer guarda un ancla y no mueve la serie (`postponeOccurrence`, `carryPostponeAnchor`, esquema 2);
  - "Hecho" y "Posponer" de las notificaciones quedan guardados hasta `acknowledge` y no se aplican dos veces (`occurrence`);
  - avisos en un archivo DPAPI propio en Windows;
  - miniaturas de Windows ocultas;
  - la clave se pone en ceros al bloquear;
  - se rechazan los PIN comunes y los que parecen fechas;
  - huella con `local_auth_android`, sin `local_auth`;
  - una base que no abre se puede apartar (renombrar) y empezar de cero.
- **Falta:**
  - pruebas a mano más finas en el S25 y en la PC (lista en el informe de qa-tester);
  - conectar `personName` de `RemiHome` cuando haya datos de personas (fase 2);
  - **decidir:** ¿"Bloquear ahora" en Android debe pedir la huella al instante?
- Pendientes conocidos para la fase 2:
  - `timeZone` vacío en recordatorios nuevos;
  - marca "urgente";
  - "Pedro te debe" sin fecha;
  - sumas de deudas sin mirar la moneda;
  - "Hecho" en el aviso de un vencimiento posterior completa el pendiente más viejo;
  - firma release del APK con clave propia;
  - la pantalla de error de la base sin botón de reintentar (salvo la de llave equivocada);
  - `clock` en `RemiApp` y `path` en `openDeviceRepository` para las pruebas.
- Para los agentes: no corran `flutter test` a la vez. Si uno tiene cargada `sqlite3mc.dll`, el otro falla con "Flutter failed to delete file".

## Fases siguientes (resumen)
2. **Dinero:** deudas en ambos sentidos, pagos parciales, saldos, mensaje amable (WhatsApp/SMS/copiar), facturas del mes, modo discreto, sin capturas en pantallas de dinero.
3. **Sincronización y respaldo:** emparejar por QR (X25519), mDNS, cambios campo por campo (gana el más reciente), solo en redes privadas; respaldo cifrado (Argon2id + AES-256-GCM).
4. **Comodidad:** escritura rápida por reglas (sin IA de pago), atajos de PC (Ctrl+N, Ctrl+K, Ctrl+Alt+R), calendario, medicinas, documentos, prestados, widget del S25, sugerencias.

## Riesgos a cuidar desde ya
- Samsung duerme las apps: guía para permitir notificaciones, "Alarmas y recordatorios" y batería "Sin restricciones"; reprogramar al reiniciar.
- PC apagada a las 00:00: la tarea programada muestra el resumen al encender.
- PIN olvidado: solo el código de recuperación abre los datos.
- Cambio de hora o de país: guardar hora local con zona horaria.
- Smart App Control en la PC: sin desactivarlo (decisión del usuario) ni firma de pago, Remi no corre en Windows.
- PIN de 6 dígitos frente a un programa malicioso con tu misma cuenta de Windows: puede descifrar DPAPI y probar PINs fuera de Remi (~6 días a 0,5 s por intento). Recomendar 8 dígitos o más.
