#include "single_instance.h"

#include <algorithm>
#include <cctype>
#include <iterator>

namespace {

constexpr wchar_t kMutexName[] = L"Local\\RemiApp.Remi.UnaInstancia";

// Tiene que ser el mismo GUID que FlutterNotificationPlatform.windowsGuid en
// lib/notify/notification_platform.dart.
constexpr wchar_t kToastActivatorClsid[] =
    L"{eaa373c4-4615-4a51-8595-c5889cd877cb}";

std::string Lower(std::string text) {
  std::transform(text.begin(), text.end(), text.begin(), [](unsigned char c) {
    return static_cast<char>(std::tolower(c));
  });
  return text;
}

}  // namespace

SingleInstance::SingleInstance() {
  mutex_ = ::CreateMutexW(nullptr, TRUE, kMutexName);
  const DWORD error = ::GetLastError();
  // Si no se pudo crear el mutex, Remi arranca igual (mejor dos copias que
  // ninguna).
  first_ = mutex_ == nullptr || error != ERROR_ALREADY_EXISTS;
}

SingleInstance::~SingleInstance() {
  if (mutex_ != nullptr) {
    if (first_) {
      ::ReleaseMutex(mutex_);
    }
    ::CloseHandle(mutex_);
  }
}

bool ForwardToFirstInstance(const std::vector<std::string>& args) {
  std::string joined;
  for (size_t i = 0; i < args.size(); ++i) {
    if (i > 0) {
      joined.push_back('\n');
    }
    joined += args[i];
  }

  // La primera instancia puede estar creando su ventana todavia.
  HWND window = nullptr;
  for (int attempt = 0; attempt < 50 && window == nullptr; ++attempt) {
    window = ::FindWindowW(kRemiWindowClassName, nullptr);
    if (window == nullptr) {
      ::Sleep(100);
    }
  }
  if (window == nullptr) {
    return false;
  }

  // Permite que la primera instancia pase al frente al mostrarse.
  DWORD process_id = 0;
  ::GetWindowThreadProcessId(window, &process_id);
  if (process_id != 0) {
    ::AllowSetForegroundWindow(process_id);
  }

  COPYDATASTRUCT data = {};
  data.dwData = kRemiCopyDataId;
  data.cbData = static_cast<DWORD>(joined.size());
  data.lpData = joined.empty() ? nullptr : joined.data();
  DWORD_PTR result = 0;
  return ::SendMessageTimeoutW(window, WM_COPYDATA, 0,
                               reinterpret_cast<LPARAM>(&data),
                               SMTO_ABORTIFHUNG, 5000, &result) != 0;
}

bool DecodeForwardedArgs(const COPYDATASTRUCT* data,
                         std::vector<std::string>* args) {
  if (data == nullptr || data->dwData != kRemiCopyDataId || args == nullptr) {
    return false;
  }
  args->clear();
  if (data->cbData == 0 || data->lpData == nullptr) {
    return true;
  }
  const std::string joined(static_cast<const char*>(data->lpData),
                           data->cbData);
  size_t start = 0;
  while (start <= joined.size()) {
    size_t end = joined.find('\n', start);
    if (end == std::string::npos) {
      end = joined.size();
    }
    if (end > start) {
      args->push_back(joined.substr(start, end - start));
    }
    start = end + 1;
  }
  return true;
}

void RegisterToastActivator() {
  wchar_t exe[MAX_PATH * 4] = {};
  const DWORD length = ::GetModuleFileNameW(
      nullptr, exe, static_cast<DWORD>(std::size(exe)));
  if (length == 0 || length >= std::size(exe)) {
    return;
  }
  const std::wstring command =
      L"\"" + std::wstring(exe, length) + L"\" -ToastActivated";
  const std::wstring key_path = std::wstring(L"Software\\Classes\\CLSID\\") +
                                kToastActivatorClsid + L"\\LocalServer32";
  HKEY key = nullptr;
  if (::RegCreateKeyExW(HKEY_CURRENT_USER, key_path.c_str(), 0, nullptr, 0,
                        KEY_SET_VALUE, nullptr, &key,
                        nullptr) != ERROR_SUCCESS) {
    return;
  }
  ::RegSetValueExW(
      key, nullptr, 0, REG_SZ, reinterpret_cast<const BYTE*>(command.c_str()),
      static_cast<DWORD>((command.size() + 1) * sizeof(wchar_t)));
  ::RegCloseKey(key);
}

bool ShouldStartHidden(const std::vector<std::string>& args) {
  for (const std::string& arg : args) {
    const std::string lower = Lower(arg);
    if (lower == "--oculto" || lower == "--resumen" ||
        lower == "-toastactivated" || lower == "-embedding") {
      return true;
    }
  }
  return false;
}
