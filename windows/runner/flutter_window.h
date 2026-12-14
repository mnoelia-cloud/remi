#ifndef RUNNER_FLUTTER_WINDOW_H_
#define RUNNER_FLUTTER_WINDOW_H_

#include <flutter/dart_project.h>
#include <flutter/encodable_value.h>
#include <flutter/flutter_view_controller.h>
#include <flutter/method_channel.h>

#include <memory>
#include <string>
#include <vector>

#include "win32_window.h"

// A window that does nothing but host a Flutter view.
//
// Remi: ademas atiende el canal "remi/escritorio" (lib/notify/desktop_ports.dart):
// mostrar y esconder la ventana, cerrar a la bandeja, salir de verdad y
// recibir los argumentos de una segunda instancia.
class FlutterWindow : public Win32Window {
 public:
  // Creates a new FlutterWindow hosting a Flutter view running |project|.
  // Con |start_hidden| la ventana no se muestra al dibujar el primer cuadro.
  FlutterWindow(const flutter::DartProject& project, bool start_hidden);
  virtual ~FlutterWindow();

 protected:
  // Win32Window:
  bool OnCreate() override;
  void OnDestroy() override;
  LRESULT MessageHandler(HWND window, UINT const message, WPARAM const wparam,
                         LPARAM const lparam) noexcept override;

 private:
  void HandleDesktopCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  // Muestra, restaura y trae al frente la ventana.
  void ShowAndFocus();

  // Entrega a Dart los argumentos de una segunda instancia.
  void SendSecondInstance(const std::vector<std::string>& args);

  // The project to run.
  flutter::DartProject project_;

  // The Flutter instance hosted by this window.
  std::unique_ptr<flutter::FlutterViewController> flutter_controller_;

  // Canal "remi/escritorio".
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>>
      desktop_channel_;

  bool start_hidden_ = false;
  // Cerrar la ventana la esconde en la bandeja (lo activa Dart).
  bool close_to_tray_ = false;
  // "Salir" del menu de la bandeja: el proximo WM_CLOSE cierra de verdad.
  bool quitting_ = false;
  // Dart ya escucha el canal ("listo").
  bool dart_ready_ = false;
  // Argumentos de segundas instancias que llegaron antes de "listo".
  std::vector<std::vector<std::string>> pending_instances_;
};

#endif  // RUNNER_FLUTTER_WINDOW_H_
