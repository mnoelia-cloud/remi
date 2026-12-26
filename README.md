# Remi · recordatorios de fechas, deudas y pagos

Remi es una app personal para **Android y Windows** que ayuda a recordar cada día lo importante: cumpleaños, deudas (quién te debe y a quién le debes), facturas, tareas, medicinas, documentos que vencen y cosas prestadas.

Todo queda **cifrado en tus propios dispositivos**. No hay nube, ni cuentas, ni publicidad, ni analíticas. Remi no se conecta a internet (solo habla con tu otro dispositivo por el Wi-Fi de casa, para sincronizar) y usarla cuesta **$0**.

> **Estado:** en desarrollo. Fases 1 («Base segura»), 2 («Dinero»), 3 («Sincronización y respaldo»), 4 («Comodidad») y 5 («Calendario, medicinas y documentos») terminadas.
> - Funciona en Android y en Windows.

---

## Qué hace (fase 1)

- **8 tipos de recordatorio**: fechas y cumpleaños, me deben, debo, facturas y suscripciones, tareas, medicinas, documentos y cosas prestadas. Cada tipo trae sus avisos por defecto. Por ejemplo, un cumpleaños avisa 3 días antes a las 9:00 y el mismo día a las 8:00. Lo que te deben avisa el día del vencimiento y luego cada 3 días.
- **Pantalla Hoy** agrupada en vencidos, hoy y próximos 30 días, con fechas relativas en español («hace 2 días», «ayer», «mar 15 dic»).
- **Repeticiones**: diaria, semanal, mensual y anual, con intervalos, días de la semana y fecha de fin. Resuelve los días 29, 30 y 31 y los años bisiestos. Al marcar **«Hecho»** en algo que se repite, se crea el siguiente.
- **Crear, editar, posponer y borrar**, con «Deshacer».
- **Notificaciones discretas**, con botones «Hecho» y «Posponer 1 h» que funcionan aunque la app esté cerrada o bloqueada. En la pantalla de bloqueo dicen «Tienes un recordatorio», nunca títulos, personas ni montos.
- **En la PC**:
  - icono en la bandeja del sistema, con Abrir, Bloquear y Salir;
  - al cerrar la ventana, Remi sigue en la bandeja;
  - arranca con Windows y no abre dos copias;
  - **resumen diario a las 00:00**, con una tarea programada de respaldo por si la PC estaba apagada.

## Dinero (fase 2)

- **Deudas en los dos sentidos** («Me deben» y «Debo»), en **pesos o dólares**, con una persona de la lista propia de Remi (no lee los contactos del teléfono).
- **Pagos parciales**: saldo, porcentaje pagado, barra de progreso e historial. La deuda se completa sola cuando el saldo llega a cero, y todo tiene «Deshacer».
- **Totales por moneda** (nunca se suman pesos con dólares) y **saldo por persona**.
- **Facturas del mes**: pendientes, pagadas y las impagas de meses anteriores.
- **El ojito**: oculta o muestra todos los montos («••••») en toda la app, y cada dispositivo recuerda la elección.
- **Mensaje para cobrar** en tres tonos: amable, furioso (de juego, sin insultos ni amenazas) y aristocrático. Se edita antes de mandarlo. **WhatsApp** y **SMS** solo abren la otra app con el texto escrito; también se puede copiar. Remi no se conecta a internet.
- Los botones de los avisos llevan el nombre del tipo («Me pagó», «Pagado», «Tomada») y al tocar un aviso se abre ese recordatorio.

## Sincronización y respaldo (fase 3)

- **Emparejar con un QR:** la PC muestra un QR y el celular lo escanea con la cámara; los dos muestran un código de 4 dígitos que tú confirmas. El QR vale un solo uso y vence a los 2 minutos.
- **Sincronizar a mano**, con «Sincronizar ahora», por el **Wi-Fi de casa** (red privada). No hay servidor, ni nube, ni segundo plano. Cada dispositivo trabaja solo cuando está fuera de casa y se ponen al día al verse.
- **Cifrado de punta a punta:** claves X25519 de cada dispositivo, canal AES-256-GCM y rechazo de cualquier conexión fuera de redes privadas. La PC solo acepta mientras Remi esté desbloqueado y «Aceptar sincronización» esté activo.
- **Gana el cambio más reciente, campo por campo.** Borrar y editar a la vez se resuelve por fecha. Las preferencias de cada dispositivo (como el ojito) no se sincronizan.
- **Respaldo cifrado `.remibak`:** lo guardas donde quieras, con una contraseña propia (mínimo 10 caracteres; Argon2id + AES-256-GCM). Si la pierdes, no hay forma de recuperarlo. Restaurar **fusiona** con lo que ya tienes y nunca pisa lo más nuevo.

## Comodidad (fase 4)

- **Escritura rápida:** escribes «Juan me debe 150 el viernes» y se llena el formulario para revisarlo. Son reglas dentro de la app, sin IA de pago.
- **Plan de pagos desde una foto** (celular): lee la tabla de cuotas en el propio equipo, la revisas y corriges, y crea una deuda por cuota. La foto no se guarda.
- **Widget de Android** con solo cantidades («3 para hoy · 2 vencidos») y un botón (+).
- **Sugerencias** («¿la hago mensual?», vencidos viejos), **racha** de días sin vencidos y **revisión del domingo**.

## Calendario, medicinas y documentos (fase 5)

- **Calendario** del mes, con una marca por tipo; tocas un día para ver lo que tiene y anotar con esa fecha.
- **Medicinas** con varias tomas al día, historial de tomadas y salteadas, y cuántas quedan, con un aviso discreto para comprar.
- **Documentos** con avisos a medida y hasta 3 fotos, guardadas dentro de la base cifrada y sin datos de ubicación.
- **Cosas prestadas** con persona y fecha del préstamo.

## Seguridad

| Qué | Cómo |
|---|---|
| Base de datos | Cifrada con AES-256 ([SQLite3 Multiple Ciphers](https://utelle.github.io/SQLite3MultipleCiphers/), modo SQLCipher 4). Si no se carga la versión con cifrado, la app no abre. |
| Clave de la base | 32 bytes aleatorios. En la PC solo se guarda **envuelta** con AES-256-GCM, con una clave derivada del PIN (Argon2id, 64 MiB). En Android vive en el Keystore. |
| Desbloqueo | En el celular, PIN o huella. En la PC, **solo PIN**, a propósito sin Windows Hello. |
| PIN olvidado | Código de recuperación de 120 bits que se muestra una sola vez al configurar. |
| Intentos fallidos | Espera creciente: 30 s, 1 min, 5 min… El contador no se reinicia al cerrar la app ni al atrasar el reloj. |
| Bloqueo automático | A los 5 minutos sin uso, al minimizar y al pasar a segundo plano (con una pausa de hasta 2 minutos mientras eliges una foto o un archivo). Al bloquear, se cierran también las pantallas que estaban abiertas encima. |
| Android | Sin capturas de pantalla, contenido oculto en «Recientes» y sin copias de seguridad automáticas. |
| Privacidad | Sin internet, sin analíticas y sin datos sensibles en los registros. |

## Diseño

Tema oscuro inspirado en el estilo de *The Punisher*: negro mate, gris metal, blanco hueso y **rojo sangre** solo para lo urgente.

- **Dibujos propios:** la calavera y las escenas nocturnas (ciudad con lluvia, cadenas, persianas, farol) se dibujan por código. No usa logos ni imágenes de terceros.
- **Fuentes:** Bebas Neue, Barlow e IM Fell English, todas con licencia OFL.
- **PC:** tres paneles, inspirados en Recordatorios de Apple y mejorados: tarjetas inteligentes, la lista agrupada y el detalle. Se adapta al tamaño de la pantalla: en una ventana angosta pasa a dos paneles o a una columna, y en pantallas 2K o ultra anchas agranda todo un poco y limita el ancho de la lista.
- **Celular:** pestañas abajo (Hoy · Calendario · + · Dinero · Ajustes).

El plan completo, con maquetas interactivas, está en [`docs/plan-remi.html`](docs/plan-remi.html). Descárgalo y ábrelo en el navegador.

## Cómo está hecho

**Flutter 3.50 (Dart 3.14):** un solo código para Android y Windows.

```mermaid
flowchart LR
  A[LockGate<br/>PIN · huella · recuperación] -->|clave de 32 bytes| B[(Base cifrada<br/>drift + SQLite3MC)]
  B --> C[RemiHome<br/>PC y celular]
  B -->|cambios| D[NotificationService<br/>avisos discretos]
  D -->|Hecho / Posponer| B
  E[DesktopShell<br/>bandeja · 00:00 · inicio con Windows] --> D
```

| Carpeta | Contenido |
|---|---|
| `lib/domain/` | Modelos, repeticiones, avisos por tipo y resumen del día (Dart puro) |
| `lib/data/` | Base cifrada con drift y repositorios |
| `lib/security/` | Llave, PIN, Argon2id, recuperación, bloqueo automático y pantallas de bloqueo |
| `lib/notify/` | Notificaciones de Android y Windows, resumen de las 00:00, bandeja y tarea programada |
| `lib/ui/`, `lib/theme/` | Pantallas, dibujos y tema |
| `lib/app/` | Une todas las piezas |
| `windows/runner/` | Una sola instancia y cerrar a la bandeja (C++) |
| `test/` | 1520 pruebas automáticas, incluidos flujos completos con la app entera |

**Paquetes principales:**
- base de datos: `drift`, `sqlite3`;
- claves y huella: `cryptography`, `flutter_secure_storage`, `local_auth_android`;
- avisos: `flutter_local_notifications`, `timezone`;
- PC: `tray_manager`, `launch_at_startup`;
- comodidad: `google_mlkit_text_recognition` (en el equipo), `image_picker`, `home_widget`.

### Construida por un equipo de agentes de IA

Remi se construye con **7 agentes de [Claude Code](https://claude.com/claude-code)**. Cada uno tiene su rol, sus carpetas y sus reglas, y están definidos en [`.claude/agents/`](.claude/agents/):

| Agente | Se ocupa de |
|---|---|
| líder | Reparte las tareas, une las piezas, compila y mantiene el plan |
| ui-builder | Pantallas, tema y accesibilidad |
| data-engineer | Base cifrada, modelos y repeticiones |
| notifications-engineer | Avisos, bandeja, resumen de las 00:00 y el código nativo de Windows y Android |
| security-sync-engineer | Claves, PIN, bloqueo y, más adelante, sincronización |
| qa-tester | Pruebas de punta a punta |
| reviewer | Revisión de solo lectura, con foco en seguridad |

Así trabajan:
1. Los constructores trabajan **de a uno**, en carpetas separadas, sobre contratos compartidos ([`PLAN.md`](PLAN.md)). Usan Sonnet (el revisor, Opus) y solo las herramientas que necesitan.
2. qa-tester prueba flujos completos.
3. El revisor busca fallas de seguridad antes de cerrar cada fase.

Las reglas comunes están en [`CLAUDE.md`](CLAUDE.md).

## Compilar y probar

Requisitos:
- Flutter 3.50.3 y JDK 17.
- Android SDK con la plataforma 37 y el NDK 28.2.13676358.
- Para Windows:
  - Visual Studio 2022 Build Tools con «Desarrollo de escritorio con C++» y el componente **ATL**;
  - Modo de desarrollador activado.

```powershell
flutter pub get
flutter test                    # todas las pruebas
flutter build apk --release     # Android
flutter build windows --release # Windows
```

En Windows conviene usar [`tool/flutter.ps1`](tool/flutter.ps1), que fija el entorno para que no se recompile el código nativo en cada prueba: `& .\tool\flutter.ps1 test`.

> En una PC con **Smart App Control** activado, Windows bloquea los programas compilados en el propio equipo y sin firma digital.

## Próximas fases

6. **Más adelante:** atajos de teclado en la PC (Ctrl+N, Ctrl+K, Ctrl+Alt+R).

## Licencia

Proyecto personal de portafolio, sin licencia de uso por ahora: puedes ver el código, pero no reutilizarlo sin permiso. Las fuentes de [`assets/fonts/`](assets/fonts/) tienen su propia licencia (SIL Open Font License).
