# Remi: instrucciones para Claude y los agentes

Lee primero [PLAN.md](PLAN.md): reglas, dueños de cada carpeta, contratos y tareas de la fase en curso. Los roles de los agentes están en `.claude/agents/`.

**Un solo agente a la vez:** el líder lanza un agente, espera su informe y recién entonces lanza el siguiente. Nunca varios en paralelo.

## Sesión nueva: una por fase (para el líder)

Cada fase se trabaja en una sesión nueva de Claude. Todo lo que hace falta para seguir está en el repositorio, no en la conversación anterior.

**Al empezar:**
1. Lee `PLAN.md`: las reglas, "Cómo trabajan los agentes" y el **"Estado"** de la última fase terminada, sobre todo su **"Pendiente"**.
2. Mira `git log --oneline -10` y `git status`. El árbol debería estar limpio; si no lo está, pregúntale a la persona antes de tocar nada.
3. Si la fase nueva todavía no tiene su sección detallada en `PLAN.md` (como "Fase 2 · Dinero"), primero pregúntale a la persona las decisiones abiertas. Después escribe en el plan sus decisiones, el contrato nuevo, las tareas de cada agente y el orden. Recién entonces lanza el primer agente.

**Al cerrar la fase:**
1. Corre `& .\tool\flutter.ps1 analyze` y `& .\tool\flutter.ps1 test` completos.
2. Actualiza el "Estado" de la fase en `PLAN.md` (qué quedó, decisiones y pendiente) y el README (qué hace y cuántas pruebas hay).
3. Haz el commit y súbelo a GitHub. Antes, revisa que no haya datos personales.
4. **Compila e instala:**
   - **PC:** `build windows --release`. La persona cierra Remi desde la bandeja (clic derecho en la calavera → Salir). Después copia `build\windows\x64\runner\Release` a `%USERPROFILE%\Remi` con `robocopy /MIR` y compara el hash de `data\app.so`. No abras `remi.exe` para usarlo de verdad: lo abre la persona.
   - **Celular:** `build apk --release`. La persona instala `build\app\outputs\flutter-apk\app-release.apk` encima del anterior.

## Entorno (Windows, PowerShell)

**Llama a Flutter siempre a través de `tool/flutter.ps1`**, nunca directo:

```powershell
& .\tool\flutter.ps1 test test/ui
```

(Desde la carpeta del proyecto. Desde Bash: `powershell -NoProfile -ExecutionPolicy Bypass -File tool/flutter.ps1 test test/ui`.) El script fija PATH, TEMP, TMP, `JAVA_HOME` y `ANDROID_HOME`. Si llamas a flutter con otro entorno, la caché de los hooks nativos no sirve y cada `flutter test` vuelve a compilar cnativeapi con MSVC (unos 4 minutos en vez de segundos). Para dart, antepón `dart`: `tool/flutter.ps1 dart run build_runner build --delete-conflicting-outputs`.

- Analiza solo tus carpetas mientras otros trabajan: `tool/flutter.ps1 analyze lib/ui test/ui` (los errores de carpetas ajenas no son tuyos).
- Prueba tus carpetas: `tool/flutter.ps1 test test/ui`.
- **No** ejecutes `flutter pub add`/`upgrade`, ni `flutter build`, ni `flutter run`: los hace el líder. (Compilar para Windows requiere el Modo de desarrollador de Windows.)
- Solo data-engineer ejecuta build_runner.

## Convenciones

- Material: `import 'package:material_ui/material_ui.dart';` (no `package:flutter/material.dart`, que está obsoleto).
- Textos de la interfaz en español, tratando de "tú" como en el plan ("Escribe tu PIN").
- Sin llamadas a internet, sin analíticas, sin servicios de pago. Ningún dato sensible en registros (`print`/`debugPrint`): ni títulos, ni montos, ni claves.
- Colores y fuentes solo desde `lib/theme/tokens.dart`. Nada de logos o imágenes de terceros.
- Código y comentarios claros; nombres de API en inglés o español según el contrato existente.
- Al terminar, informa: qué hiciste, archivos, cómo lo probaste (salida real), qué quedó pendiente y qué necesitas del líder (paquetes, cambios de contrato, archivos ajenos).
