#ifndef RUNNER_SINGLE_INSTANCE_H_
#define RUNNER_SINGLE_INSTANCE_H_

#include <windows.h>

#include <string>
#include <vector>

// Clase de la ventana principal de Remi. La segunda instancia la busca con
// FindWindow para pasarle sus argumentos.
inline constexpr wchar_t kRemiWindowClassName[] = L"REMI_MAIN_WINDOW";

// Marca de los mensajes WM_COPYDATA de Remi ("REMI").
inline constexpr ULONG_PTR kRemiCopyDataId = 0x52454D49;

// Una sola instancia de Remi por sesion de Windows (mutex con nombre).
class SingleInstance {
 public:
  SingleInstance();
  ~SingleInstance();

  SingleInstance(const SingleInstance&) = delete;
  SingleInstance& operator=(const SingleInstance&) = delete;

  // True si esta es la primera instancia.
  bool IsFirst() const { return first_; }

 private:
  HANDLE mutex_ = nullptr;
  bool first_ = true;
};

// Le pasa |args| a la ventana de la primera instancia (espera hasta 5 s a que
// exista). Devuelve true si se entrego.
bool ForwardToFirstInstance(const std::vector<std::string>& args);

// Lee los argumentos de un WM_COPYDATA de Remi. Devuelve false si el mensaje
// no es de Remi.
bool DecodeForwardedArgs(const COPYDATASTRUCT* data,
                         std::vector<std::string>* args);

// Registra en HKCU el servidor COM que Windows usa al tocar una notificacion
// con Remi cerrado: "<remi.exe>" -ToastActivated. El CLSID es el GUID de
// FlutterNotificationPlatform.windowsGuid (lib/notify/notification_platform.dart).
void RegisterToastActivator();

// True si Remi debe arrancar escondido en la bandeja: inicio con Windows
// (--oculto), tarea programada (--resumen) o toque en una notificacion.
bool ShouldStartHidden(const std::vector<std::string>& args);

#endif  // RUNNER_SINGLE_INSTANCE_H_
