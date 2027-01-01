#include "flutter_window.h"

#include <flutter/standard_method_codec.h>

#include <optional>

#include "flutter/generated_plugin_registrant.h"

FlutterWindow::FlutterWindow(const flutter::DartProject& project)
    : project_(project) {}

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
  RegisterWindowChannel();
  auth_webview_bridge_ = std::make_unique<AuthWebviewBridge>(
      GetHandle(), flutter_controller_->engine()->messenger());
  SetChildContent(flutter_controller_->view()->GetNativeWindow());

  flutter_controller_->engine()->SetNextFrameCallback([&]() {
    this->Show();
  });

  // Flutter can complete the first frame before the "show window" callback is
  // registered. The following call ensures a frame is pending to ensure the
  // window is shown. It is a no-op if the first frame hasn't completed yet.
  flutter_controller_->ForceRedraw();

  return true;
}

void FlutterWindow::OnDestroy() {
  window_channel_.reset();
  auth_webview_bridge_.reset();
  if (flutter_controller_) {
    flutter_controller_ = nullptr;
  }

  Win32Window::OnDestroy();
}

void FlutterWindow::RegisterWindowChannel() {
  window_channel_ =
      std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
          flutter_controller_->engine()->messenger(), "dev.piko/window",
          &flutter::StandardMethodCodec::GetInstance());
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    const auto& method = call.method_name();
    HWND window = GetHandle();
    if (method == "processCpuMicros") {
      FILETIME created{}, exited{}, kernel{}, user{};
      if (!GetProcessTimes(GetCurrentProcess(), &created, &exited, &kernel,
                           &user)) {
        result->Success();
        return;
      }
      const auto ticks = [](FILETIME t) {
        return (static_cast<uint64_t>(t.dwHighDateTime) << 32) |
               t.dwLowDateTime;
      };
      result->Success(flutter::EncodableValue(
          static_cast<int64_t>((ticks(kernel) + ticks(user)) / 10)));
    } else if (method == "setNativeTitleBar") {
      const auto* native = std::get_if<bool>(call.arguments());
      if (!native) {
        result->Error("invalid_arguments", "Expected a titlebar preference.");
        return;
      }

      LONG_PTR style = GetWindowLongPtr(window, GWL_STYLE);
      LONG_PTR new_style = *native ? style | WS_CAPTION : style & ~WS_CAPTION;
      if (new_style != style) {
        SetLastError(ERROR_SUCCESS);
        if (SetWindowLongPtr(window, GWL_STYLE, new_style) == 0 &&
            GetLastError() != ERROR_SUCCESS) {
          result->Success(flutter::EncodableValue(false));
          return;
        }
        constexpr UINT flags = SWP_FRAMECHANGED | SWP_NOMOVE | SWP_NOSIZE |
                               SWP_NOZORDER | SWP_NOACTIVATE;
        if (!SetWindowPos(window, nullptr, 0, 0, 0, 0, flags)) {
          SetWindowLongPtr(window, GWL_STYLE, style);
          SetWindowPos(window, nullptr, 0, 0, 0, 0, flags);
          result->Success(flutter::EncodableValue(false));
          return;
        }
      }
      result->Success(flutter::EncodableValue(true));
    } else if (method == "startDragging") {
      POINT cursor;
      if (GetCursorPos(&cursor) && GetKeyState(VK_LBUTTON) < 0) {
        ReleaseCapture();
        PostMessage(window, WM_NCLBUTTONDOWN, HTCAPTION,
                    MAKELPARAM(cursor.x, cursor.y));
      }
      result->Success();
    } else if (method == "zoom") {
      ShowWindow(window, IsZoomed(window) ? SW_RESTORE : SW_MAXIMIZE);
      result->Success();
    } else if (method == "isMaximized") {
      result->Success(flutter::EncodableValue(IsZoomed(window) != FALSE));
    } else if (method == "minimize") {
      ShowWindow(window, SW_MINIMIZE);
      result->Success();
    } else if (method == "close") {
      PostMessage(window, WM_CLOSE, 0, 0);
      result->Success();
    } else {
      result->NotImplemented();
    }
  });
}

LRESULT
FlutterWindow::MessageHandler(HWND hwnd, UINT const message,
                              WPARAM const wparam,
                              LPARAM const lparam) noexcept {
  if (message == WM_SIZE && (wparam == SIZE_MAXIMIZED || wparam == SIZE_RESTORED)) {
    const bool maximized = wparam == SIZE_MAXIMIZED;
    if (maximized != maximized_) {
      maximized_ = maximized;
      if (window_channel_) {
        window_channel_->InvokeMethod("maximizedChanged",
            std::make_unique<flutter::EncodableValue>(maximized));
      }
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
