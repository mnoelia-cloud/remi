// Pedidos que llegan de afuera a RemiHome (fase 4) y la pausa del bloqueo.

/// Lo que hay que abrir: [nuevo] (botón (+) del widget) abre la escritura
/// rápida; [revision] (aviso del domingo) abre la pantalla de Revisión.
enum HomeRequest { nuevo, revision }

/// Envuelve lo que abre otra app (cámara, galería, selector de archivos) para
/// que Remi no se bloquee mientras tanto. Sin esto, se llama directo.
typedef KeepUnlocked = Future<T> Function<T>(Future<T> Function() action);
