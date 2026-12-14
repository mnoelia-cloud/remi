#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>
#include <variant>

#include "flutter/generated_plugin_registrant.h"
#include "single_instance.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project,
                             bool start_hidden)
    : project_(project), start_hidden_(start_hidden) {}

FlutterWindow::~FlutterWindow() {}

bool FlutterWindow::OnCreate() {
  if (!Win32Window::OnCreate()) {
    return false;
  }

  RECT frame = GetClientArea();

  // The size here must match the window dimensions to avoid unnecessary surface
  // creation / destruction in the startup path.
  flutter_controller_ = std::make_unique<flutter::FlutterViewController>(
      frame.right - frame.left, frame.bottom - frame.top, project_);
  // Ensure that basic setup of the controller was successful.
  if (!flutter_controller_->engine() || !flutter_controller_->view()) {
    return false;
  }
  RegisterPlugins(flutter_controller_->engine());

  desktop_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "remi/escritorio",
          &flutter::StandardMethodCodec::GetInstance());
  desktop_channel_->SetMethodCallHandler(
      [this](const flutter::MethodCall<flutter::EncodableValue>& call,
             std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>>
                 result) { HandleDesktopCall(call, std::move(result)); });

  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    // Inicio con Windows, tarea de las 00:00 o notificacion: queda en la
    // bandeja hasta que Dart pida "mostrar".
    if (!start_hidden_) {
      this->Show();
    }
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  if (desktop_channel_) {
    desktop_channel_->SetMethodCallHandler(nullptr);
    desktop_channel_ = nullptr;
  }
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::HandleDesktopCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  HWND hwnd = GetHandle();
  if (method == "mostrar") {
    ShowAndFocus();
    result->Success();
  } else if (method == "ocultar") {
    if (hwnd != nullptr) {
      ::ShowWindow(hwnd, SW_HIDE);
    }
    result->Success();
  } else if (method == "cerrarAlTray") {
    const bool* enabled = std::get_if<bool>(call.arguments());
    close_to_tray_ = enabled != nullptr && *enabled;
    result->Success();
  } else if (method == "visible") {
    const bool visible = hwnd != nullptr && ::IsWindowVisible(hwnd) != FALSE;
    result->Success(flutter::EncodableValue(visible));
  } else if (method == "salir") {
    quitting_ = true;
    result->Success();
    // Despues de responder: el WM_CLOSE cierra la ventana y termina Remi.
    if (hwnd != nullptr) {
      ::PostMessage(hwnd, WM_CLOSE, 0, 0);
    }
  } else if (method == "listo") {
    dart_ready_ = true;
    result->Success();
    std::vector<std::vector<std::string>> pending;
    pending.swap(pending_instances_);
    for (const auto& args : pending) {
      SendSecondInstance(args);
    }
  } else {
    result->NotImplemented();
  }
}

void FlutterWindow::ShowAndFocus() {
  HWND hwnd = GetHandle();
  if (hwnd == nullptr) {
    return;
  }
  if (::IsIconic(hwnd)) {
    ::ShowWindow(hwnd, SW_RESTORE);
  } else if (!::IsWindowVisible(hwnd)) {
    ::ShowWindow(hwnd, SW_SHOWNORMAL);
  }
  ::SetForegroundWindow(hwnd);
}

void FlutterWindow::SendSecondInstance(const std::vector<std::string>& args) {
  if (!desktop_channel_) {
    return;
  }
  flutter::EncodableList list;
  for (const std::string& arg : args) {
    list.emplace_back(arg);
  }
  desktop_channel_->InvokeMethod(
      "otraInstancia", std::make_unique<flutter::EncodableValue>(list));
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  // Remi, antes que Flutter: cerrar a la bandeja y segundas instancias.
  switch (message) {
    case WM_CLOSE:
      if (close_to_tray_ && !quitting_) {
        ::ShowWindow(hwnd, SW_HIDE);
        if (desktop_channel_ && dart_ready_) {
          desktop_channel_->InvokeMethod("ocultada", nullptr);
        }
        return 0;
      }
      break;
    case WM_COPYDATA: {
      std::vector<std::string> args;
      if (!DecodeForwardedArgs(reinterpret_cast<const COPYDATASTRUCT*>(lparam),
                               &args)) {
        break;
      }
      // Abrir Remi otra vez (sin argumentos especiales) muestra la ventana.
      if (!ShouldStartHidden(args)) {
        ShowAndFocus();
      }
      if (dart_ready_) {
        SendSecondInstance(args);
      } else {
        pending_instances_.push_back(std::move(args));
      }
      return TRUE;
    }
  }

  // Give Flutter, including plugins, an opportunity to handle window messages.
  if (flutter_controller_) {
    std::optional<LRESULT> result =
        flutter_controller_->HandleTopLevelWindowProc(hwnd, message, wparam,
                                                      lparam);
    if (result) {
      return *result;
    }
  }

  switch (message) {
    case WM_FONTCHANGE:
      flutter_controller_->engine()->ReloadSystemFonts();
      break;
  }

  return Win32Window::MessageHandler(hwnd, message, wparam, lparam);
}
