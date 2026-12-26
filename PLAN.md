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

## Cómo trabajan los agentes (desde el 14 dic 2026)

- **Un solo agente a la vez.** El líder lanza uno, espera su informe, lo revisa y recién entonces lanza el siguiente. Nunca dos en paralelo: así no se pisan las pruebas (`sqlite3mc.dll`) y se gasta menos del límite de uso.
- Orden típico de una fase: data-engineer → notifications-engineer y security-sync-engineer (si hay tareas) → ui-builder → qa-tester → reviewer → correcciones, también de a uno.
- Los agentes usan **Sonnet** (`model: sonnet`), salvo **reviewer, que usa Opus** (`model: opus`) porque es la última red para los errores de seguridad. Cada uno tiene solo las herramientas de su archivo en `.claude/agents/` (`tools:`): leer, buscar, editar, escribir y PowerShell; reviewer no edita. El líder es la sesión principal.

## Contratos compartidos (firmas fijas)

Escritos por el líder para que cada agente trabaje sobre firmas fijas, sin esperar el código de otro. Se pueden **agregar** cosas; **renombrar o borrar** solo con el líder.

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

## Fase 1 · Base segura (terminada)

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

## Fase 2 · Dinero (terminada)

Termina cuando, en la PC y en el S25:
- se anotan deudas en los dos sentidos ("Me deben" y "Debo"), en **pesos o dólares**, con una persona de la lista propia de Remi;
- se registran pagos parciales y se ve el saldo, el porcentaje pagado y el historial;
- la deuda se completa sola cuando el saldo llega a cero;
- los totales van **por moneda** (nunca se suman pesos con dólares) y por persona;
- se ven las facturas del mes (pendientes y pagadas);
- el **ojito** muestra u oculta todos los montos y recuerda la elección en cada dispositivo;
- el mensaje para cobrar sale en tres tonos y se manda por WhatsApp o SMS o se copia.

### Decisiones de la persona (14 dic 2026)
- **Monedas:** ARS y USD. Cada deuda o factura elige la suya y los totales van separados.
- **Mensaje para cobrar** ("Me deben"), en tres tonos:
  - **amable**;
  - **furioso**: de juego, para gente de confianza; exagerado y con humor, **nunca insultos ni amenazas**;
  - **aristocrático**: habla elegante y antigua, con ironía fina.

  Botones: **WhatsApp** (abre el chat de esa persona con el texto escrito; la persona lo envía), **SMS** (solo en el celular) y **Copiar**. Remi no se conecta a internet: solo abre la otra app con `url_launcher`.
  Los mensajes van en español rioplatense ("avisame"), porque son palabras de la persona a sus conocidos. La interfaz sigue tratando de "tú".
- **Montos ocultos:** un **ojito** como el de Mercado Pago. Tocarlo oculta o muestra todos los montos ("••••") en toda la app. Empieza a la vista y recuerda la elección por dispositivo (`SettingsStore`, clave `kSettingHideAmounts`). En Ajustes hay un interruptor equivalente.
- **Personas:** lista propia de Remi, con nombre obligatorio y teléfono y notas opcionales. Remi **no** pide permiso para leer los contactos.

### Contrato nuevo: `lib/domain/money.dart` (escrito por el líder; dueño data-engineer)
- `kCurrencies`, `isDebt`, `balanceCents`, `paidFraction`.
- `summarizeMoney(all, payments, now)` → `MoneySummary`, que tiene:
  - `totals`: un `CurrencyTotals` por moneda;
  - `people`: un `PersonBalance` por persona y moneda;
  - `billsThisMonth`.
- `moneyText(cents, currency)` → "$ 150.000", "$ 1.234,50", "US$ 200".
- `MoneyRepository`: `watchPeople`, `personById`, `savePerson`, `deletePerson`, `watchPayments({reminderId})`, `addPayment` (→ `PaymentResult`) y `deletePayment`.
- `SettingsStore` (`readSetting` y `writeSetting`) y `kSettingHideAmounts`.
- `MessageTone` (`amable`, `furioso`, `aristocratico`) y `debtMessage(...)`.

### data-engineer
1. Completar y probar `money.dart` sin cambiar las firmas:
   - saldos con pagos borrados y con pagos de más;
   - totales por moneda y por persona;
   - facturas del mes;
   - `moneyText` con negativos, centavos y miles.
2. **Plantillas de `debtMessage`:** varias variantes por tono, elegidas de forma estable según la deuda y el día, para que no salga siempre la misma.
   - Que usen el nombre, el saldo con su moneda y cuánto hace que venció ("hace 3 días", "desde el 10 de diciembre").
   - Furioso: humor, nunca insultos ni amenazas.
   - Pruebas de que ninguna plantilla deja `{…}` sin reemplazar.
3. **`DriftReminderRepository` e `InMemoryReminderRepository`** implementan además `MoneyRepository` y `SettingsStore`.
   - Las personas y los pagos llevan sellos de cambio y borrado lógico.
   - `SettingsStore` va en una tabla local que nunca se sincroniza.
   - Interfaz común sugerida: `RemiStore implements ReminderStore, MoneyRepository, SettingsStore`.
   - Si hace falta, migración al esquema 3, con prueba de 2 a 3.
4. **Reglas:**
   - Un pago que deja el saldo en cero completa la deuda (`PaymentResult.completed`); borrar ese pago la vuelve a activa.
   - **"Hecho" en una deuda con saldo** registra un pago por el saldo restante (nota "Pagado") y `undoComplete` lo quita.
   - "Pagado" en una factura funciona como hoy y crea la del mes siguiente.
5. **`timeZone` vacío en los recordatorios nuevos:** el repositorio recibe `String Function()? localTimeZone` y lo completa al guardar.
6. **Datos de ejemplo:** `samplePeople` y `samplePayments` coherentes con los ids de `sampleReminders` (hoy el pago apunta a `ejemplo-carla`; revisar). Agregar una deuda en USD.

### ui-builder
1. **Celular, pestaña Dinero:**
   - arriba, los totales por moneda ("Te deben", "Debes", "Facturas del mes") con el **ojito**;
   - pestañas "Me deben", "Debo" y "Facturas del mes";
   - lista por persona con su saldo; al tocar una persona se ven sus deudas.
2. **PC:**
   - la tarjeta **Deudas** muestra la vista de deudas por persona, con totales por moneda;
   - la tarjeta **Pagos** muestra las facturas del mes;
   - las tarjetas muestran el total en pesos, y "+ US$" si hay dólares;
   - el ojito va en la barra superior, junto al candado.
3. **Detalle de una deuda, como en la maqueta:**
   - "Te debe, de $ 300 · 33 % pagado", con barra roja de progreso e historial de pagos;
   - botones **Registrar pago** (monto con el saldo como sugerencia, fecha de hoy, nota opcional; con Deshacer) y **Mensaje**;
   - se puede borrar un pago desde el historial, con Deshacer.
4. **Mensaje:**
   - una hoja con tres tonos (Amable, Furioso "de juego", Aristocrático), vista previa editable y botones WhatsApp, SMS y Copiar;
   - WhatsApp: `whatsapp://send?phone=<dígitos>&text=…`. Si no hay teléfono o no se puede abrir, avisar y ofrecer Copiar. SMS: `sms:<tel>?body=…`, solo en Android;
   - el teléfono se normaliza a dígitos; un número argentino de 10 dígitos sin código lleva `549` adelante.
5. **Editor:**
   - moneda ARS o USD en los tipos con monto;
   - para "Me deben" y "Debo", un selector de persona: lista propia, más "Nueva persona" con nombre y teléfono opcional;
   - quitar el texto "llega en la fase 2".
6. **Personas:** una pantalla en Ajustes (celular) y en la barra lateral o el menú (PC) para editar nombre, teléfono y notas, y para borrar.
7. **Ojito:**
   - con los montos ocultos, **todo** monto se ve "••••": filas, tarjetas, detalle, Dinero y editor (salvo el campo que se está escribiendo);
   - el estado se lee y se guarda con `SettingsStore`;
   - en Ajustes, el interruptor "Ocultar montos".
8. **Formato:** `formatMoney` de `lib/ui/format.dart` pasa a usar `moneyText`, para que la UI, los avisos y los mensajes coincidan.
9. **Persona en el detalle:** con `MoneyRepository`, la fila "Persona" se resuelve sola.
10. **`RemiHome`** recibe `MoneyRepository?` y `SettingsStore?` (opcionales; sin ellos, Dinero muestra un aviso) y `Stream<String>? openReminder`: ids de recordatorios que hay que abrir porque se tocó su notificación. En la PC lo selecciona; en el celular abre su detalle.
11. **Pruebas** en `test/ui`, con el repositorio falso propio, que también implementa lo nuevo.

### notifications-engineer
1. **Botones por tipo.** La acción "hecho" lleva el nombre de cada tipo:
   - "Hecho": tarea, fecha y documento;
   - "Tomada": medicina;
   - "Pagado": factura y debo;
   - "Me pagó": me deben;
   - "Me lo devolvieron": prestado.

   "Posponer 1 h" no cambia. Los ids de las acciones no cambian.
2. **"Abrir" con recordatorio:** al tocar el cuerpo de una notificación, después de desbloquear, se abre ese recordatorio. `NotificationAction(abrir, reminderId: …)`; el líder lo pasa a `RemiHome.openReminder`.
3. **Modo detallado:** los montos de los avisos usan `moneyText` con su moneda. El modo discreto por defecto sigue sin montos.
4. **Manifiesto de Android:** `<queries>` para `whatsapp` y `sms` (`url_launcher` en Android 11+).
5. Pruebas en `test/notify`.

### Líder
- Agregar `url_launcher`.
- `RemiApp`:
  - `openDeviceRepository` devuelve el repositorio que también es `MoneyRepository` y `SettingsStore`;
  - pasar `openReminder` y `localTimeZone`;
  - botón "Reintentar" en la pantalla de error de la base;
  - `clock` en `RemiApp` y `path` en `openDeviceRepository` para las pruebas.
- Unir todo, compilar, instalar en la PC y subir.

### Después de los constructores
- **qa-tester**, flujos de dinero:
  - deuda en USD con persona nueva, pago parcial, saldo y porcentaje;
  - pago que completa la deuda, y Deshacer;
  - totales separados por moneda;
  - el ojito oculta los montos en todas las pantallas y lo recuerda;
  - mensaje en tres tonos, con WhatsApp y SMS falsos;
  - "Me pagó" desde la notificación;
  - abrir un recordatorio desde su notificación.
- **reviewer:** montos en registros y notificaciones, datos de personas, `url_launcher` (que no abra nada en la web) y el ojito.

### Estado (14 dic 2026)
- Constructores, qa-tester (38 flujos nuevos de dinero) y reviewer terminados. Ronda de correcciones hecha: **805 pruebas pasan** y `flutter analyze` sin problemas.
- Base en el **esquema 3** (`payments.from_complete` y `local_settings`, que es local y no se sincroniza). La migración es idempotente: si se corta a mitad, se repite sin fallar.
- **Reglas que quedaron fijas:**
  - un pago que salda la deuda la completa;
  - bajar el monto hasta lo pagado también la completa, y el editor no deja ponerlo por debajo de lo pagado;
  - con pagos registrados no se puede cambiar la moneda;
  - "Hecho" en una deuda con saldo registra un pago "Pagado";
  - al reabrir una deuda que se repite, la siguiente solo se borra si nadie la tocó;
  - una deuda hecha muestra su monto original.
- **El ojito:** mientras no se sabe la preferencia, los montos se tratan como ocultos. Con el ojito cerrado, el mensaje para cobrar queda tapado hasta tocar "Mostrar mensaje", y el aviso de un pago cambia a "••••".
- **Decisiones del líder:**
  - el campo Monto del editor se ve con el ojito cerrado, porque es el campo que se está escribiendo;
  - "33 % pagado" y la barra quedan a la vista.
- **Pendiente:**
  - **Pruebas a mano:**
    - WhatsApp y SMS reales en el S25 (que `<queries>` funcione en Android 11+) y WhatsApp Desktop en la PC;
    - botones "Me pagó" y "Pagado" en los avisos reales;
    - tocar un aviso con Remi bloqueado.
  - **Fecha del pago:** "Me pagó" desde un aviso usa la fecha del desbloqueo y no la del toque. Para usar la del toque hay que agregar `at` a `complete`.
  - **Modo detallado de los avisos:** no recibe los saldos (`reschedule(balances:)`); sin efecto mientras no haya un ajuste para activarlo.
  - **Para la fase 3:**
    - `Payment.fromComplete` ya se sella para sincronizar;
    - Personas y Pagos tienen sellos y borrado lógico.
  - **Prueba inestable:** `money_encrypted_db_flow_test.dart` falló una vez con la PC muy cargada; sola y en la corrida siguiente pasó.

## Fase 3 · Sincronización y respaldo (terminada)

Termina cuando la PC y el S25 se emparejan por QR, se sincronizan por el Wi-Fi de casa con cambios cifrados de punta a punta y el respaldo cifrado se puede crear y restaurar. Todo con pruebas que pasen y la revisión de reviewer sin hallazgos graves.

### Decisiones de la persona (21 dic 2026)
- **Emparejar:** la PC muestra un **QR** y el S25 lo escanea con la cámara. Los dos muestran un código corto de 4 dígitos para confirmar que coinciden.
- **Cuándo sincroniza:** **solo a mano**, con el botón "Sincronizar ahora" (en Ajustes, en cualquiera de los dos). Nada de segundo plano ni temporizadores. Para que la PC reciba, debe tener Remi abierto y desbloqueado.
- **Fuera de casa:** nada. Cada dispositivo trabaja solo y guarda sus cambios; se unen la próxima vez que se sincronicen. Sin internet, sin servidores, sin redes de confianza extra.
- **Respaldo:** archivo **`.remibak`** que la persona guarda donde quiera (carpeta, pendrive, lo que sea), con una **contraseña propia**, distinta del PIN, que escribe al crear y al restaurar. Si la pierde, no hay forma de recuperarlo, y la app lo dice antes de crear el respaldo.
- Ya fijado en el plan: solo red local, X25519, mDNS, gana el cambio más reciente campo por campo, solo redes privadas, Argon2id + AES-256-GCM.

### Diseño

**Qué se sincroniza:** recordatorios, personas y pagos (con borrado lógico: un borrado es un cambio más). **No** se sincronizan `local_settings` (el ojito, etc.) ni los dispositivos propios. `Payment.fromComplete` viaja junto con el pago.

**Fusión campo por campo.** Hoy cada fila tiene un solo `updatedAt`. Para que gane el cambio más reciente *por campo*, cada fila guarda `field_stamps`: un JSON `{campo: milisegundos}` con el sello de la última vez que se cambió ese campo (más `originDevice`). Al guardar, el repositorio sella solo los campos que cambiaron. Al fusionar, para cada campo gana el sello mayor; en empate gana el `originDevice` con id mayor (determinista en ambos lados). `deleted` es un campo más: borrar y editar se resuelven por sello, y un borrado más nuevo gana. La fusión es una función pura, commutativa e idempotente (`mergeRows`).
- Cuidado con el reloj: se acepta un sello como máximo 5 minutos en el futuro respecto del reloj local; más allá se recorta (un reloj mal puesto no debe ganar para siempre).
- Un pago o recordatorio que llega para una deuda inexistente se guarda igual (se completa cuando llegue el otro lado); la UI ignora huérfanos.
- Tras fusionar, hay que reprogramar avisos y recalcular saldos (el estado de una deuda se deriva de sus pagos; no se sincroniza como verdad aparte salvo que el campo haya cambiado: si el estado fusionado contradice el saldo, manda el saldo).

**Emparejamiento (QR).**
1. Cada dispositivo tiene un par X25519 estático (clave privada guardada con `SecureStore`, nunca sale; pública en `devices.publicKey`).
2. En la PC (desbloqueada), Ajustes → "Emparejar celular": abre el servidor de emparejamiento y muestra un QR con `{v:1, id, nombre, pub, secreto (16 bytes aleatorios, de un solo uso, vence en 2 min), direcciones privadas, puerto}`.
3. El S25 escanea, se conecta por TCP a esa dirección y hace el apretón de manos con el secreto mezclado en la derivación (HKDF-SHA256 sobre X25519 efímero-estático). Un tercero en la red que no vio el QR no puede completarlo.
4. Los dos muestran el mismo código de 4 dígitos derivado de la sesión; la persona confirma en ambos. Recién entonces cada uno guarda la clave pública del otro en `devices`.
5. Desemparejar: borra el dispositivo del otro lado; ya no se acepta su clave.

**Sincronizar.**
1. La PC, mientras Remi esté abierto y desbloqueado y la persona haya activado "Aceptar sincronización", escucha en un puerto y anuncia por **mDNS** (`_remi-sync._tcp`, sin datos personales: solo un identificador aleatorio que rota). El S25 busca por mDNS; si no aparece, prueba la última dirección guardada.
2. Apretón de manos con claves estáticas de los dos (X25519 + efímeras, HKDF), canal de mensajes con **AES-256-GCM** (nonce por contador, dirección separada) y verificación de que la clave del otro es la emparejada. Todo se descarta y se corta ante cualquier fallo: sin reintentos infinitos.
3. Intercambio: cada lado manda su "vector" (último sello visto por dispositivo) y luego solo las filas más nuevas; se fusiona con `mergeRows`; ambos terminan iguales. Tamaño máximo por mensaje y por sesión, tiempo de espera, y todo en transacción: si algo falla a mitad, no se guarda nada.
4. **Solo redes privadas:** se rechaza conectar o aceptar fuera de 10/8, 172.16/12, 192.168/16, 169.254/16 (y `fc00::/7`, `fe80::/10`). Nada de internet.
5. Resultado en la UI: "Sincronizado: 3 cambios enviados, 5 recibidos", o un error en español sin datos sensibles. Nunca se escriben títulos, montos ni claves en los registros.

**Respaldo (`.remibak`).** Formato: cabecera con magia `REMIBAK1`, versión, parámetros de Argon2id (64 MiB, t=3, p=4, sal de 16 bytes), nonce y luego AES-256-GCM sobre el contenido (JSON comprimido con `dart:io` gzip de recordatorios, personas, pagos y sus sellos; sin `local_settings` ni claves). La cabecera va como dato autenticado (AAD). Restaurar siempre **fusiona** con `mergeRows` (no pisa lo más nuevo); no hay modo "reemplazar todo". Contraseña mínima de 10 caracteres. Contraseña equivocada o archivo alterado: error claro y no se toca nada.

### Contrato nuevo (escrito por el líder, dueño security-sync-engineer salvo lo indicado)
- `lib/sync/merge.dart` (**data-engineer**, porque toca los modelos): `const kSyncFields`, `SyncRow` (id, tipo de fila, `Map<String,Object?> fields`, `Map<String,int> stamps`, `originDevice`), `SyncRow mergeRows(SyncRow a, SyncRow b, {DateTime now})`.
- `lib/data/sync_store.dart` (**data-engineer**): `abstract interface class SyncStore { Future<Map<String,int>> versionVector(); Future<List<SyncRow>> rowsNewerThan(Map<String,int> vector); Future<SyncApplyResult> applyRows(List<SyncRow> rows); Future<List<SyncRow>> exportAll(); }`. `RemiStore` lo implementa en `DriftReminderRepository` e `InMemoryReminderRepository`. `applyRows` fusiona y guarda en una sola transacción y notifica los `watch`.
- Esquema 4: columna `field_stamps` (texto JSON, `'{}'` por defecto) en `reminders`, `people` y `payments`; migración 3→4 que rellena todos los campos con el `updated_at` actual de la fila; prueba de 3 a 4.
- `lib/sync/pairing.dart`: `PairingOffer` (el contenido del QR, con `toQrString`/`fromQrString` y vencimiento), `PairingSession`, `PairedDevice`, `DeviceKeys` (par X25519 propio).
- `lib/sync/protocol.dart`: apretón de manos, canal cifrado y mensajes (`SyncMessage`).
- `lib/sync/network.dart`: `isPrivateAddress(InternetAddress)`, descubrimiento mDNS (`SyncDiscovery`), servidor (`SyncServer`) y cliente (`SyncClient`) sobre `dart:io`.
- `lib/sync/sync_service.dart`: `SyncService({required SyncStore store, required DeviceKeys keys, required DevicesStore devices})` con `Future<SyncReport> syncNow()`, `startListening()`, `stopListening()`, `Future<PairingOffer> startPairing()`, `Future<PairedDevice> pairWith(PairingOffer, {required Future<bool> Function(String code) confirm})`, `unpair(id)`.
- `lib/sync/backup.dart`: `Future<List<int>> createBackup(SyncStore store, String password)` y `Future<RestoreReport> restoreBackup(SyncStore store, List<int> bytes, String password)`.
- UI (**ui-builder**): en Ajustes, sección "Sincronización" (estado, "Emparejar", "Sincronizar ahora", "Aceptar sincronización", lista de dispositivos con "Desemparejar") y sección "Respaldo" (Crear respaldo, Restaurar). Se usan interfaces `SyncController` y `BackupController` definidas en `lib/ui/` y que el líder conecta con `SyncService`/`backup.dart`.

### Paquetes (todos gratuitos, sin internet; los agrega el líder antes de empezar)
`qr_flutter` (dibujar el QR), `mobile_scanner` (cámara; en Android con el modelo incluido, sin descargas), `multicast_dns` (mDNS en Dart puro), `file_picker` (elegir dónde guardar y abrir el `.remibak`). Permiso `CAMERA` y `CHANGE_WIFI_MULTICAST_STATE`/`INTERNET` (necesario para sockets locales) en el manifiesto de Android: **notifications-engineer**.

### Tareas por agente (de a uno, en este orden)
1. **data-engineer**
   - Esquema 4 con `field_stamps`, sellado por campo al guardar y migración.
   - `lib/sync/merge.dart` y `SyncStore` en los dos repositorios, con las reglas de arriba (sello futuro recortado, borrado, huérfanos, saldo manda).
   - Pruebas: commutatividad, idempotencia, conflictos campo por campo, borrado vs edición, dos repositorios en memoria que convergen, migración 3→4, base cifrada.
2. **security-sync-engineer**
   - `DeviceKeys` y su almacenamiento, `pairing.dart`, `protocol.dart` (con vectores de prueba propios), `network.dart`, `sync_service.dart`, `backup.dart`.
   - Pruebas en `test/sync/`: apretón de manos correcto, secreto equivocado, QR vencido, clave de dispositivo no emparejado, mensaje alterado o repetido, límite de tamaño, `isPrivateAddress`, sincronizar dos repositorios por sockets en `127.0.0.1` (la prueba de dirección pública se hace con la función pura), respaldo ida y vuelta, contraseña mala, archivo alterado, restaurar por fusión y por reemplazo.
3. **notifications-engineer**
   - Manifiesto de Android: `CAMERA`, `INTERNET`, `CHANGE_WIFI_MULTICAST_STATE`, y que la cámara sea opcional (`uses-feature required=false`). En Windows, comprobar que el cortafuegos pregunta una sola vez y qué puerto usa (informar; no cambiar reglas de Windows).
   - Que `reschedule` se vuelva a llamar tras sincronizar (el líder lo une).
4. **ui-builder**: pantallas de Sincronización y Respaldo (QR, escáner, confirmar código, estados y errores en español), con `SyncController`/`BackupController` falsos. Pruebas de widgets.
5. **líder**: agrega paquetes, une todo en `lib/app/` y `main.dart` (tras sincronizar, reprograma avisos), compila, instala.
6. **qa-tester**: flujos en `test/flows/` con dos `RemiApp` y dobles de red: emparejar, sincronizar edición en cada lado, borrar en uno y editar en otro, deudas con pagos en los dos, restaurar un respaldo, contraseña mala.
7. **reviewer** (Opus): criptografía del protocolo y del respaldo, que nada salga de la red privada, datos sensibles en registros, qué pasa con un dispositivo robado (desemparejar), reloj adelantado, y el costo $0.
8. Correcciones, de a uno.


### Estado (21 dic 2026)
- Todos los agentes y una ronda de correcciones de reviewer terminados: **1055 pruebas pasan** y `flutter analyze` sin problemas. Base en el **esquema 4** (`field_stamps` por fila, migración 3→4 idempotente).
- **Qué quedó:**
  - Fusión campo por campo (`mergeRows`: pura, commutativa e idempotente; sellos más de 5 min en el futuro se recortan al recibir y al enviar). `SyncStore` en los dos repositorios.
  - **`rowsNewerThan` devuelve siempre todo** (el vector de versiones mezclaba relojes y perdía cambios): para los datos de una persona es suficiente y aplicar es idempotente. `versionVector()` es solo informativo.
  - Las lápidas vacían el contenido (título, notas, montos, nombres) y no viajan ni quedan en los respaldos.
  - Emparejamiento por QR (X25519, secreto de un solo uso mezclado en HKDF, código de 4 dígitos), canal AES-256-GCM con contador, solo redes privadas, mDNS con etiqueta aleatoria (respondedor propio: `multicast_dns` solo consulta). Puerto TCP 47821 (o uno libre).
  - La semilla X25519 se guarda cifrada con una clave derivada de la clave de la base (la PC ya no depende solo de DPAPI). Las últimas direcciones van en un archivo propio (`remi_sync_addresses.json`), no en el archivo DPAPI de seguridad.
  - Respaldo `.remibak` (Argon2id estándar obligatorio al restaurar, AAD en toda la cabecera, topes de 64 MiB de archivo y 32 MiB descomprimido). Restaurar solo fusiona.
  - Pantallas: sección Sincronización y Respaldo en Ajustes (celular) y cuadro en la barra lateral (PC).
  - **ML Kit (escáner):** se quitaron del manifiesto los componentes de telemetría de `datatransport` y de Firebase, y `ACCESS_NETWORK_STATE`; `INTERNET` queda solo para sockets locales.
- **Pendiente:**
  - APK compilado y manifiesto fusionado revisado: sin componentes de `datatransport` ni de Firebase y sin `ACCESS_NETWORK_STATE`; quedan los registradores de ML Kit. La versión de Windows está instalada en `%USERPROFILE%\Remi`. Falta instalar el APK en el S25.
  - **Pruebas a mano:** cámara real del S25 (permiso, QR de la PC), mDNS real entre PC y S25, aviso del cortafuegos de Windows (contestar solo "Redes privadas"), selector de archivos para el `.remibak` en la PC y el S25, avisos reprogramados tras sincronizar, PC bloqueada no sincroniza, desemparejar en los dos lados.
  - Aviso en la interfaz: ante un robo hay que desemparejar en el otro equipo; "Aceptar sincronización" es solo para el Wi-Fi de casa.
  - Un emparejamiento cortado entre los dos `confirm` puede dejar a un lado emparejado y al otro no: se arregla emparejando de nuevo.
  - Reloj del dispositivo con más de 5 min de desfase: los valores convergen, pero los sellos quedan distintos hasta que se acerquen.
  - Fase 4: plan de pagos desde una foto (ver notas del ejemplo real).

## Fase 4 · Comodidad (terminada, falta probar a mano)

Termina cuando: en la PC y el S25 se anota escribiendo una frase; en el S25 una foto de la tabla de cuotas crea las deudas tras revisarlas; el widget del S25 muestra las cantidades; y Remi ofrece sugerencias, cuenta la racha y avisa la revisión del domingo. Con pruebas que pasen y reviewer sin hallazgos graves.

### Decisiones de la persona (22 dic 2026)
- **Entran:** plan de pagos desde una foto, escritura rápida, widget del S25, sugerencias y racha.
- **Quedan para una fase 5:** atajos de PC, calendario, y medicinas, documentos y prestados con detalles propios.
- **Widget:** **solo cantidades** ("3 para hoy · 2 vencidos") y un botón (+). Sin títulos, nombres ni montos.
- **Sugerencias:** "hacerlo mensual", "vencidos viejos" y "revisión del domingo".
- **Racha:** días seguidos sin nada vencido.
- **"Bloquear ahora"** en Android **no** pide la huella al instante: queda la pantalla de bloqueo y se toca el botón.
- **Fotos:** el mismo formato de tabla que el ejemplo, con distinta cantidad de cuotas.
- La fase 3 se probó a mano y funciona.

### Decisiones del líder
- **Foto y bloqueo:** abrir la cámara o la galería manda Remi a segundo plano y eso bloquea. Se agrega una **pausa acotada** del bloqueo al minimizar, solo mientras está abierto ese selector (máximo 2 minutos; vencido el plazo, al volver se bloquea). El bloqueo por inactividad no cambia.
- La foto de la cámara es un temporal que se **borra** tras leerla, también si falla o se cancela. Una foto de la galería no se toca (la copia temporal sí se borra).
- **Racha y sugerencias descartadas** son de cada dispositivo (`SettingsStore`, no se sincronizan). Sin cambio de esquema.
- **Escritura rápida** nunca guarda sola: llena el editor para revisar.
- **"Vencidos viejos"** (más de 14 días): en deudas y facturas ofrece posponer o ver, nunca borrar.
- Todo corre en el equipo: ML Kit con el modelo incluido, sin descargas ni telemetría.

### Paquetes (gratuitos, sin internet; los agrega el líder antes de empezar)
`google_mlkit_text_recognition` (OCR local, alfabeto latino), `image_picker` (cámara o galería), `home_widget` (datos y refresco del widget, también desde el isolate de fondo).

### Contrato nuevo

**data-engineer** (Dart puro, sin paquetes nuevos):
- `lib/domain/quick_parse.dart`: `QuickEntry parseQuick(String text, DateTime now, {List<Person> people = const []})`. `QuickEntry`: `type`, `title`, `due`, `allDay`, `repeat`, `amountCents?`, `currency`, `personId?`, `personName?` (persona escrita que todavía no existe), `listName`. Sin fecha en la frase: hoy, todo el día.
- `lib/domain/payment_plan.dart`: `OcrWord(text, left, top, right, bottom)`; `PaymentPlan parsePaymentPlan(List<OcrWord> words, {required DateTime now})`; `PaymentPlan` (`rows`, `loanCents?`, `loanDate?`, `totalCents?`, `proposedDay`, `problems`); `PlanRow` (`number`, `capitalCents?`, `interestCents?`, `installmentCents?`, `month?`, `year?`, `problems`); `PaymentPlan validatePlan(PaymentPlan)` para volver a comprobar tras corregir; `List<Reminder> planReminders(PaymentPlan plan, {required ReminderType type, required String currency, String? personId, required String title, required int day, required String Function() newId, required DateTime now})`: una deuda (o factura sin repetición) por cuota.
- `lib/domain/suggestions.dart`: `Suggestion` (`key` estable, `kind`: `mensual` | `vencidoViejo`, `reminderIds`), `List<Suggestion> suggestionsFor(List<Reminder> all, DateTime now, {Set<String> dismissed})`.
- `lib/domain/streak.dart`: `StreakState` (`since?`, `best`), `StreakState updateStreak(StreakState previous, {required bool hasOverdue, required DateTime now})`, `int streakDays(StreakState s, DateTime now)`, ida y vuelta a texto para `SettingsStore`.

**security-sync-engineer:**
- `LockController.pauseBackgroundLock<T>(Future<T> Function() action, {Duration max = const Duration(minutes: 2)})`: la pausa de arriba. Siempre se levanta, también si `action` falla.
- "Bloquear ahora" (bloqueo pedido por la persona) no lanza la huella solo; el bloqueo automático y la apertura de la app siguen como hoy.

**notifications-engineer:**
- Widget de Android (`AppWidgetProvider` en Kotlin + XML) con los colores del tema y la calavera propia. A partir de `reschedule` guarda **solo cantidades por día** para los próximos 30 días (`{fecha: [hoy, vencidos]}`); pasado ese plazo o sin datos, "Abre Remi para ver tu día". También se actualiza con "Hecho" tocado con Remi bloqueado. El botón (+) abre Remi en anotar (`NotificationActionKind.nuevo`, se entrega tras desbloquear); tocar el resto solo abre Remi.
- Revisión del domingo: aviso semanal a las 19:00, texto discreto "Revisión del domingo", en Android y Windows, que se puede apagar (`weeklyReview`); al tocarlo, `NotificationActionKind.revision`.
- Manifiesto: el receptor del widget y lo que pidan los paquetes nuevos, sin telemetría ni permisos de más. Informar lo que agrega cada paquete.

**ui-builder:**
- **Escritura rápida:** campo en Hoy (celular) y arriba de la lista (PC); Enter abre el editor lleno. Persona nueva: se ofrece crearla.
- **Plan de pagos** (solo Android; en la PC no aparece): botón en Dinero → cámara o galería → lectura → **tabla para revisar y corregir** (filas con problemas en rojo), tipo ("Debo" por omisión), moneda (ARS), persona, título y día para todas → crear, con Deshacer. Con filas que no cuadran se guarda solo tras confirmarlo. Interfaz `PhotoReader` (falsa en pruebas) con la real (image_picker + ML Kit) en `lib/ui/plan/`; probar las orientaciones 0°, 90° y 270° y quedarse con la que lea más filas válidas; borrar los temporales. `RemiHome` recibe `Future<T> Function<T>(Future<T> Function())? keepUnlocked` para envolver el selector.
- **Sugerencias y racha:** tarjeta discreta en Hoy (aceptar, o "No, gracias"; lo descartado no vuelve) y la racha a la vista; pantalla de **Revisión** (vencidos y próxima semana), que se abre desde el aviso y desde Ajustes; interruptor "Revisión del domingo" en Ajustes.
- `RemiHome` recibe `Stream<HomeRequest>? requests` (`nuevo`, `revision`).
- Pruebas de widgets en `test/ui/`.

**líder:** paquetes, unión en `lib/app/` (pausa del bloqueo, acciones `nuevo` y `revision`), compilar, revisar el manifiesto fusionado, instalar.

**qa-tester:** flujos en `test/flows/`: anotar por frase, plan de pagos con lector falso (con fila mala), Deshacer, sugerencias, racha, revisión desde el aviso, pausa del bloqueo.

**reviewer:** datos sensibles en el widget, registros y temporales; la pausa del bloqueo; manifiesto de los paquetes nuevos (sin telemetría); costo $0.

### Reglas de la foto
Ver "Plan de pagos desde una foto: notas del ejemplo real" más abajo. Las pruebas usan **tablas inventadas** (palabras con cajas): el repositorio es público y la foto real no se sube.

### Orden
data-engineer → security-sync-engineer → notifications-engineer → ui-builder → líder (unión) → qa-tester → reviewer → correcciones, de a uno.

### Estado (22 dic 2026)
- Constructores, qa-tester, reviewer y una ronda de correcciones terminados: **1324 pruebas pasan** y `flutter analyze` sin problemas. Sin cambio de esquema.
- **Qué quedó:**
  - Escritura rápida (abre el editor lleno, nunca guarda sola), plan de pagos desde una foto, widget de Android con solo cantidades, sugerencias, racha y revisión del domingo.
  - La pausa del bloqueo cubre la cámara, la galería y el selector del respaldo.
  - **El bloqueo es efectivo al instante** (`LockSession`): en segundo plano Flutter no dibuja cuadros, así que la base se cierra al bloquear y la UI comprueba `isLocked` tras cada `await`.
  - La revisión avisa las cuotas ya vencidas (omitirlas o crearlas) y las guarda en una sola transacción.
- **Compilación de Android:** `org.gradle.jvmargs` bajó a 2 GB (la PC tiene 6 GB) y `lintVital` está apagado porque se caía en `image_picker_android` con JDK 17.
- **Pendiente:**
  - **Pruebas a mano en el S25:** foto real (derecha, girada, con sombra) y elegida de la galería; tardar más de 2 minutos en la cámara; restaurar un respaldo; widget y su (+); aviso del domingo; que el OCR y el escáner lean en el APK release.
  - La racha puede cortarse en el celular si algo se marcó hecho en la PC y todavía no se sincronizó.
  - Ya pasaba antes: minimizar mientras se comprueba el PIN puede dejar Remi abierto en segundo plano hasta el bloqueo por inactividad.
  - El 26 dic 2026 se reescribió el historial desde la fase 3 para quitar dos montos de la foto de ejemplo.
  - Escritura rápida: no entiende "cada 8 horas" ni cifras en letras.

## Fase 5 · Calendario, medicinas, documentos y prestados (terminada, falta probar a mano)

Termina cuando, en la PC y en el S25: hay un calendario del mes con un punto por tipo; una medicina admite varias tomas al día, cuenta cuántas quedan y muestra el historial; un documento admite avisos a medida y fotos guardadas cifradas; una cosa prestada tiene persona y fecha del préstamo; y todo eso se sincroniza y entra en el respaldo. Con pruebas que pasen y reviewer sin hallazgos graves.

### Decisiones de la persona (26 dic 2026)
- **Entran:** calendario, medicinas, documentos y prestados. Los **atajos de PC** quedan para la fase 6; cuando entren, Ctrl+Alt+R con Remi bloqueado **pide el PIN** (no se anota sin PIN).
- **Medicinas:** varias tomas al día (horarios fijos o cada N horas), cuántas quedan y aviso para comprar, e historial de tomas.
- **Documentos:** avisos a medida y **foto** del documento. No se pidió guardar el número.
- **Prestados:** con persona de la lista de Remi y fecha del préstamo.

### Decisiones del líder
- **Tomas:** "Tomada" y "Saltear" anotan la toma en el historial y **adelantan `due`** a la siguiente; una medicina ya no crea una fila nueva por cada toma. "Deshacer" borra la anotación y devuelve `due`. Los vencimientos de días anteriores sin anotar no se inventan: el historial los muestra "sin anotar".
- **Sin duplicados al sincronizar:** el id de una toma sale del recordatorio y de la hora programada. Si los dos equipos anotan la misma toma, queda una.
- **Stock calculado, no guardado:** quedan = cargas y ajustes − unidades de las tomas tomadas. Es opcional. Aviso cuando alcanza para 5 días o menos (configurable por medicina).
- **Aviso de medicina:** "Tomada" y "Posponer 10 min" (como en la maqueta). El aviso de compra es discreto ("Revisa tu stock"), sin nombre de la medicina.
- **Fotos:** hasta 3 por documento; se reescalan a 1600 px de lado mayor, JPEG, máximo 700 KB, **sin metadatos EXIF** (ubicación). Van dentro de la base cifrada, nunca como archivos sueltos. En el S25, cámara o galería (con la pausa del bloqueo de la fase 4 y borrando temporales); en la PC, elegir un archivo. En esta fase solo se ven y se borran: no se exportan ni se comparten.
- **Las fotos no viajan enteras cada vez:** son inmutables; al sincronizar cada lado dice qué ids tiene y solo recibe las que le faltan.
- **Protocolo de sincronización versión 2:** hay que actualizar los dos equipos. Contra uno viejo, error claro en español y no se toca nada. Los respaldos anteriores se siguen restaurando.
- **Calendario:** muestra los activos y las repeticiones futuras (solo lectura). Tocar un día muestra su lista y permite anotar con esa fecha. En el S25, la pestaña que ya existe; en la PC, una entrada en la barra lateral.

### Paquete nuevo
`image` (Dart puro, gratuito, sin internet): reescalar, pasar a JPEG y quitar EXIF, también en la PC. Ya agregado.

### Contrato nuevo

**data-engineer**
- Esquema 5 (migración 4→5 idempotente, con prueba):
  - `reminders`: `doseTimes` (minutos desde las 00:00, ordenados; vacío = como hoy), `doseUnits` (por toma, 1), `stockWarnDays` (5) y `lentOn` (fecha, opcional). Se suman a `kSyncFields` y se sellan por campo.
  - `dose_log`: `DoseEntry(id, reminderId, at, kind: tomada|salteada|carga|ajuste, units, …sellos)`.
  - `attachments`: `Attachment(id, reminderId, mime, bytes, createdAt, …sellos)`.
- `SyncKind.dose` y `SyncKind.attachment`. El campo de datos de una foto (base64) tiene su propio tope; los demás textos siguen en 256 KB. Las lápidas vacían el contenido.
- `SyncStore`: se pueden pedir las filas **sin** las fotos, listar los ids de fotos que se tienen y traer fotos por id. `exportAll()` sigue devolviendo todo.
- `lib/domain/doses.dart`: próxima toma, horarios desde "cada N horas", id de toma, `stockRemaining`, `daysOfStockLeft`.
- `lib/domain/calendar.dart`: `Map<DateTime, List<Reminder>> occurrencesInRange(List<Reminder> all, DateTime from, DateTime to)`.
- `MedicineRepository` (`watchDoses`, `takeDose`, `skipDose`, `undoDose`, `addStock`, `setStock`) y `AttachmentRepository` (`watchAttachments`, `addAttachment`, `deleteAttachment`), dentro de `RemiStore`. `complete` de una medicina equivale a `takeDose`.
- `plannedAlertsFor` contempla `doseTimes` sin cambiar la firma. `parseQuick` entiende "cada 8 horas".
- Datos de ejemplo y pruebas.

**security-sync-engineer:** protocolo 2 (intercambio de ids de fotos, mensajes dentro de `kMaxMessageBytes`, filas nuevas), topes del respaldo y de la sesión acordes a las fotos, borrar un documento borra sus fotos también en el otro lado. Pruebas con sockets en `127.0.0.1`, versión vieja y respaldo de la fase 3.

**notifications-engineer:** "Tomada" y "Posponer 10 min" en medicinas, varias tomas por día dentro del tope de alarmas, acciones con Remi bloqueado sin aplicarse dos veces, y aviso discreto de compra. Widget y resumen siguen mostrando solo cantidades.

**ui-builder:** calendario (S25 y PC); editor de medicina (tomas, unidades, stock), detalle con historial, "Saltear" y "Cargar stock"; avisos a medida en el editor; fotos en documentos con `DocumentPhotoSource` (falsa en pruebas, real con image_picker o file_picker + `image`) y visor; persona y "prestado el" en prestados. Las fotos no se ocultan con el ojito (no son montos).

**líder:** unión en `lib/app/`, compilar, revisar el manifiesto fusionado, instalar.

**qa-tester:** flujos en `test/flows/`: tres tomas en un día con Deshacer, stock y aviso de compra, la misma toma en dos equipos, foto que llega al otro equipo una sola vez, respaldo con fotos, calendario con repeticiones, prestado devuelto.

**reviewer:** fotos (temporales, EXIF, registros, lápidas, topes), protocolo 2, nombres de medicinas en avisos, costo $0.

### Orden
data-engineer → security-sync-engineer → notifications-engineer → ui-builder → líder (unión) → qa-tester → reviewer → correcciones, de a uno.

### Estado (26 dic 2026)
- Constructores, qa-tester (dos pasadas), reviewer (sin hallazgos graves) y correcciones terminados: **1520 pruebas pasan** y `flutter analyze` sin problemas. Base en el **esquema 5** (migración 4→5 idempotente; los campos nuevos de las filas viejas llevan sello 0).
- **Qué quedó:**
  - Calendario (S25 y PC), medicinas con varias tomas, historial y stock, documentos con avisos a medida y fotos, prestados con persona y fecha.
  - Protocolo de sincronización **2** (las fotos viajan una sola vez; hasta 90 por sincronización y avisa las que faltan) y respaldo **versión 2** (hasta 160 MiB; cifra y descifra fuera del hilo principal). Los respaldos anteriores se restauran.
  - `CoincidentDoseAlert`: una toma pospuesta a la hora de otra no le quita el aviso.
- **Antes de instalar:** crear un `.remibak` en los dos equipos, e instalar en los dos antes de volver a sincronizar.
- **Pendiente:**
  - **Pruebas a mano:** avisos de medicina ("Tomada" y "Posponer 10 min", con Remi cerrado y bloqueado), dos tomas a la misma hora, "Revisa tu stock" sin nombre, foto con cámara y galería (también HEIC y girada), foto desde archivo en la PC, sincronizar y respaldar con fotos, calendario legible.
  - Sin medir en el S25: respaldo grande, primera sincronización con muchas fotos y procesar una foto de 12 MP. No se revisó el aspecto con capturas.
  - Cada medicina programa como mucho 45 avisos (con 6 tomas al día, unos 7 días sin abrir Remi).
  - `test/flows/money_encrypted_db_flow_test.dart` es inestable con la PC cargada (espera por tiempo).
  - El APK sigue firmado con la llave de depuración de esta PC (`debug.keystore`): guardarla fuera del equipo.

## Fases siguientes (resumen)
3. **Sincronización y respaldo (hecha):** emparejar por QR (X25519), mDNS, cambios campo por campo (gana el más reciente), solo en redes privadas; respaldo cifrado (Argon2id + AES-256-GCM).
4. **Comodidad (hecha):** plan de pagos desde una foto, escritura rápida, widget del S25, sugerencias y racha.
5. **Hecha (falta probar a mano):** calendario, medicinas, documentos y prestados.
6. **Más adelante:** atajos de PC (Ctrl+N, Ctrl+K, Ctrl+Alt+R).


### Plan de pagos desde una foto: notas del ejemplo real (21 dic 2026)
La foto de ejemplo es una tabla de préstamo de 18 cuotas con cabecera (año, socio, monto del préstamo, fecha del préstamo, tasa) y columnas N.º de cuota, Capital, Interés, Cuota, Fecha y Firma. Lo que hay que resolver:
- **Foto girada 90° y con sombras:** probar la orientación antes de leer y agrupar las palabras en filas por la posición vertical de cada una (cajas del OCR), no por el orden en que el OCR las devuelve.
- **Números en formato argentino** (por ejemplo `1.234.567,00`): miles con punto y decimales con coma.
- **Qué monto se crea:** la columna **Cuota**, no Capital. Las cuotas **bajan** cada mes (capital fijo e interés decreciente), así que son cuotas distintas y no una factura repetida: una "Debo" por cuota. La fila **total** no es una cuota.
- **Fechas solo con el mes** ("DICIEMBRE", "ENERO"): sin día ni año. Se deduce el año contando desde la primera cuota (diciembre de 2026, enero pasa a 2027...) y se propone el día de la fecha del préstamo (aquí el 20), que la persona puede cambiar para todas a la vez.
- **Control contra errores de OCR:** por fila, capital + interés = cuota; la suma de las cuotas = la fila total; la suma del capital = el monto del préstamo. Una fila que no cuadra se marca en rojo para corregirla a mano antes de guardar.
- **Quién debe a quién y la moneda** no vienen en la foto: se preguntan en la pantalla de revisión (por omisión "Debo" y ARS), junto con la persona.
- Se descartan el nombre de la persona y los datos de la cabecera salvo el monto, la fecha y la tasa; la foto no se guarda.

## Riesgos a cuidar desde ya
- Samsung duerme las apps: guía para permitir notificaciones, "Alarmas y recordatorios" y batería "Sin restricciones"; reprogramar al reiniciar.
- PC apagada a las 00:00: la tarea programada muestra el resumen al encender.
- PIN olvidado: solo el código de recuperación abre los datos.
- Cambio de hora o de país: guardar hora local con zona horaria.
- Smart App Control en la PC: sin desactivarlo (decisión del usuario) ni firma de pago, Remi no corre en Windows.
- PIN de 6 dígitos frente a un programa malicioso con tu misma cuenta de Windows: puede descifrar DPAPI y probar PINs fuera de Remi (~6 días a 0,5 s por intento). Recomendar 8 dígitos o más.
