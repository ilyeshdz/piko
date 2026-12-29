#include "auth_webview_bridge.h"

#include <dwmapi.h>
#include <flutter/standard_method_codec.h>
#include <flutter_windows.h>

#pragma warning(push, 3)
#include <wrl/event.h>
#pragma warning(pop)

#include <cstdint>
#include <filesystem>
#include <string>
#include <system_error>

#include "utils.h"

#ifndef DWMWA_USE_IMMERSIVE_DARK_MODE
#define DWMWA_USE_IMMERSIVE_DARK_MODE 20
#endif

namespace {

constexpr wchar_t kAuthWindowClass[] = L"PikoAuthWebViewWindow";
constexpr wchar_t kPopupWindowClass[] = L"PikoAuthPopupWindow";
constexpr UINT_PTR kPollTimerId = 1001;
constexpr UINT kPollIntervalMs = 650;

constexpr wchar_t kStorageProbeScript[] =
    LR"((function() {
  try {
    var h = location.hostname.toLowerCase();
    if (location.protocol !== 'https:' ||
        (h !== 'www.yapin.gg' && h !== 'yapin.gg' &&
         h !== 'www.yapper.website' && h !== 'yapper.website')) {
      return '';
    }
    var obf = localStorage.getItem('yp:1n00fw') || '';
    var raw = localStorage.getItem('sb-dnfkuqzddwvtdojzgmdm-auth-token') || '';
    if (!obf && !raw) return '';
    return JSON.stringify({ obf: obf, raw: raw, origin: location.origin });
  } catch (e) {
    return '';
  }
})())";

std::uint64_t g_session_counter = 0;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) {
    return std::wstring();
  }
  const int target_length = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
      static_cast<int>(utf8.size()), nullptr, 0);
  if (target_length <= 0) {
    return std::wstring();
  }
  std::wstring utf16(static_cast<size_t>(target_length), L'\0');
  const int converted = ::MultiByteToWideChar(
      CP_UTF8, MB_ERR_INVALID_CHARS, utf8.data(),
      static_cast<int>(utf8.size()), utf16.data(), target_length);
  if (converted <= 0) {
    return std::wstring();
  }
  return utf16;
}

int ScaleForDpi(int logical, UINT dpi) {
  return ::MulDiv(logical, static_cast<int>(dpi), 96);
}

UINT GetMonitorDpi(HWND hwnd) {
  HMONITOR monitor = hwnd ? ::MonitorFromWindow(hwnd, MONITOR_DEFAULTTONEAREST)
                          : ::MonitorFromPoint(POINT{0, 0},
                                               MONITOR_DEFAULTTOPRIMARY);
  const UINT dpi = FlutterDesktopGetDpiForMonitor(monitor);
  return dpi > 0 ? dpi : 96;
}

void ApplyDarkTitlebar(HWND hwnd) {
  BOOL dark = TRUE;
  ::DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, &dark,
                          sizeof(dark));
}

std::wstring CreateTempUserDataDir() {
  wchar_t temp_root[MAX_PATH] = {};
  const DWORD len = ::GetTempPathW(MAX_PATH, temp_root);
  if (len == 0 || len >= MAX_PATH) {
    return std::wstring();
  }
  ++g_session_counter;
  std::wstring dir(temp_root);
  dir += L"piko-auth-webview2-";
  dir += std::to_wstring(::GetCurrentProcessId());
  dir += L"-";
  dir += std::to_wstring(g_session_counter);
  std::error_code ec;
  std::filesystem::remove_all(std::filesystem::path(dir), ec);
  ec.clear();
  std::filesystem::create_directories(std::filesystem::path(dir), ec);
  if (ec) {
    return std::wstring();
  }
  return dir;
}

}  // namespace

AuthWebviewBridge::AuthWebviewBridge(HWND host_hwnd,
                                     flutter::BinaryMessenger* messenger)
    : host_hwnd_(host_hwnd), alive_(std::make_shared<bool>(true)) {
  channel_ = std::make_unique<flutter::MethodChannel<flutter::EncodableValue>>(
      messenger, "dev.piko/native_browser",
      &flutter::StandardMethodCodec::GetInstance());
  channel_->SetMethodCallHandler(
      [this](const auto& call, auto result) {
        HandleMethodCall(call, std::move(result));
      });
}

AuthWebviewBridge::~AuthWebviewBridge() {
  *alive_ = false;
  if (channel_) {
    channel_->SetMethodCallHandler(nullptr);
  }
  CloseAuthWindow(false);
}

void AuthWebviewBridge::RegisterWindowClasses() {
  if (classes_registered_) {
    return;
  }
  HINSTANCE instance = ::GetModuleHandleW(nullptr);
  HBRUSH dark_brush = ::CreateSolidBrush(RGB(5, 5, 7));

  WNDCLASSW auth_class = {};
  auth_class.lpfnWndProc = &AuthWebviewBridge::AuthWndProc;
  auth_class.hInstance = instance;
  auth_class.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
  auth_class.hbrBackground = dark_brush;
  auth_class.lpszClassName = kAuthWindowClass;
  ::RegisterClassW(&auth_class);

  WNDCLASSW popup_class = {};
  popup_class.lpfnWndProc = &AuthWebviewBridge::PopupWndProc;
  popup_class.hInstance = instance;
  popup_class.hCursor = ::LoadCursorW(nullptr, IDC_ARROW);
  popup_class.hbrBackground = dark_brush;
  popup_class.lpszClassName = kPopupWindowClass;
  ::RegisterClassW(&popup_class);

  classes_registered_ = true;
}

void AuthWebviewBridge::HandleMethodCall(
    const flutter::MethodCall<flutter::EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  const std::string& method = call.method_name();
  if (method == "openAuthWindow") {
    std::string url = "https://www.yapin.gg/?auth=in";
    std::string title = "Sign in to Yapin' — Piko";
    if (const auto* args =
            std::get_if<flutter::EncodableMap>(call.arguments())) {
      const auto url_it = args->find(flutter::EncodableValue("url"));
      if (url_it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&url_it->second)) {
          url = *s;
        }
      }
      const auto title_it = args->find(flutter::EncodableValue("title"));
      if (title_it != args->end()) {
        if (const auto* s = std::get_if<std::string>(&title_it->second)) {
          title = *s;
        }
      }
    }
    if (url.rfind("https://", 0) != 0) {
      result->Error("invalid_url", "Invalid sign-in URL.");
      return;
    }
    OpenAuthWindow(Utf16FromUtf8(url), Utf16FromUtf8(title), std::move(result));
    return;
  }

  if (method == "setAuthWindowTitle") {
    if (auth_hwnd_) {
      if (const auto* args =
              std::get_if<flutter::EncodableMap>(call.arguments())) {
        const auto title_it = args->find(flutter::EncodableValue("title"));
        if (title_it != args->end()) {
          if (const auto* s = std::get_if<std::string>(&title_it->second)) {
            const std::wstring wide = Utf16FromUtf8(*s);
            if (!wide.empty()) {
              ::SetWindowTextW(auth_hwnd_, wide.c_str());
            }
          }
        }
      }
    }
    result->Success();
    return;
  }

  if (method == "closeAuthWindow") {
    CloseAuthWindow(false);
    result->Success();
    return;
  }

  result->NotImplemented();
}

void AuthWebviewBridge::OpenAuthWindow(
    const std::wstring& url,
    const std::wstring& title,
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result) {
  LPWSTR version_info = nullptr;
  const HRESULT version_hr =
      ::GetAvailableCoreWebView2BrowserVersionString(nullptr, &version_info);
  const bool has_version = version_info != nullptr;
  if (has_version) {
    ::CoTaskMemFree(version_info);
  }
  if (FAILED(version_hr) || !has_version) {
    result->Error(
        "webview_unavailable",
        "Microsoft Edge WebView2 Runtime is required to sign in. Install "
        "Microsoft Edge WebView2 Runtime and try again.");
    return;
  }

  CloseAuthWindow(false);
  RegisterWindowClasses();

  user_data_dir_ = CreateTempUserDataDir();
  if (user_data_dir_.empty()) {
    result->Error("create_failed",
                  "Could not create a temporary browser profile directory.");
    return;
  }

  target_url_ = url;
  last_snapshot_.clear();

  const UINT dpi = GetMonitorDpi(host_hwnd_);
  const int width = ScaleForDpi(540, dpi);
  const int height = ScaleForDpi(740, dpi);
  int x = CW_USEDEFAULT;
  int y = CW_USEDEFAULT;
  RECT host_rect = {};
  if (host_hwnd_ && ::GetWindowRect(host_hwnd_, &host_rect)) {
    x = host_rect.left + ((host_rect.right - host_rect.left) - width) / 2;
    y = host_rect.top + ((host_rect.bottom - host_rect.top) - height) / 2;
  }

  auth_hwnd_ = ::CreateWindowExW(
      0, kAuthWindowClass, title.c_str(), WS_OVERLAPPEDWINDOW, x, y, width,
      height, nullptr, nullptr, ::GetModuleHandleW(nullptr), this);
  if (!auth_hwnd_) {
    RemoveTempUserDataDir();
    result->Error("create_failed", "Could not create the sign-in window.");
    return;
  }

  ApplyDarkTitlebar(auth_hwnd_);
  ::ShowWindow(auth_hwnd_, SW_SHOWNORMAL);
  ::UpdateWindow(auth_hwnd_);
  ::SetForegroundWindow(auth_hwnd_);

  result->Success(flutter::EncodableValue(true));
  InitializeWebView();
}

void AuthWebviewBridge::InitializeWebView() {
  const auto alive = alive_;
  const HWND target_hwnd = auth_hwnd_;
  const std::wstring user_data = user_data_dir_;

  const HRESULT hr = ::CreateCoreWebView2EnvironmentWithOptions(
      nullptr, user_data.c_str(), nullptr,
      Microsoft::WRL::Callback<
          ICoreWebView2CreateCoreWebView2EnvironmentCompletedHandler>(
          [this, alive, target_hwnd](HRESULT env_hr,
                                     ICoreWebView2Environment* env) -> HRESULT {
            if (!*alive || auth_hwnd_ != target_hwnd) {
              return S_OK;
            }
            if (FAILED(env_hr) || env == nullptr) {
              if (channel_) {
                flutter::EncodableMap payload;
                payload[flutter::EncodableValue("message")] =
                    flutter::EncodableValue(
                        "Could not initialize Microsoft Edge WebView2.");
                channel_->InvokeMethod(
                    "onAuthError",
                    std::make_unique<flutter::EncodableValue>(payload));
              }
              return S_OK;
            }

            env_ = env;
            env_->CreateCoreWebView2Controller(
                target_hwnd,
                Microsoft::WRL::Callback<
                    ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                    [this, alive, target_hwnd](
                        HRESULT ctrl_hr,
                        ICoreWebView2Controller* controller) -> HRESULT {
                      if (!*alive || auth_hwnd_ != target_hwnd) {
                        if (controller != nullptr) {
                          controller->Close();
                        }
                        return S_OK;
                      }
                      if (FAILED(ctrl_hr) || controller == nullptr) {
                        if (channel_) {
                          flutter::EncodableMap payload;
                          payload[flutter::EncodableValue("message")] =
                              flutter::EncodableValue(
                                  "Could not create WebView2 browser surface.");
                          channel_->InvokeMethod(
                              "onAuthError",
                              std::make_unique<flutter::EncodableValue>(
                                  payload));
                        }
                        return S_OK;
                      }

                      auth_controller_ = controller;
                      auth_controller_->get_CoreWebView2(&auth_webview_);
                      ResizeAuthWebView();
                      auth_controller_->put_IsVisible(TRUE);

                      if (!auth_webview_) {
                        return S_OK;
                      }

                      EventRegistrationToken nav_token = {};
                      auth_webview_->add_NavigationCompleted(
                          Microsoft::WRL::Callback<
                              ICoreWebView2NavigationCompletedEventHandler>(
                              [this, alive, target_hwnd](
                                  ICoreWebView2*,
                                  ICoreWebView2NavigationCompletedEventArgs*)
                                  -> HRESULT {
                                if (*alive && auth_hwnd_ == target_hwnd) {
                                  ProbeStorage();
                                }
                                return S_OK;
                              })
                              .Get(),
                          &nav_token);

                      EventRegistrationToken new_win_token = {};
                      auth_webview_->add_NewWindowRequested(
                          Microsoft::WRL::Callback<
                              ICoreWebView2NewWindowRequestedEventHandler>(
                              [this, alive, target_hwnd](
                                  ICoreWebView2*,
                                  ICoreWebView2NewWindowRequestedEventArgs*
                                      args) -> HRESULT {
                                if (!*alive || auth_hwnd_ != target_hwnd ||
                                    !env_ || args == nullptr) {
                                  return S_OK;
                                }

                                Microsoft::WRL::ComPtr<ICoreWebView2Deferral>
                                    deferral;
                                if (FAILED(args->GetDeferral(&deferral)) ||
                                    !deferral) {
                                  return S_OK;
                                }
                                Microsoft::WRL::ComPtr<
                                    ICoreWebView2NewWindowRequestedEventArgs>
                                    args_ref(args);

                                ClosePopupWindow();
                                const UINT dpi = GetMonitorDpi(auth_hwnd_);
                                const int popup_w = ScaleForDpi(500, dpi);
                                const int popup_h = ScaleForDpi(660, dpi);
                                int px = CW_USEDEFAULT;
                                int py = CW_USEDEFAULT;
                                RECT parent_rect = {};
                                if (::GetWindowRect(auth_hwnd_, &parent_rect)) {
                                  px = parent_rect.left +
                                       ((parent_rect.right - parent_rect.left) -
                                        popup_w) /
                                           2;
                                  py = parent_rect.top +
                                       ((parent_rect.bottom - parent_rect.top) -
                                        popup_h) /
                                           2;
                                }

                                HWND popup_hwnd = ::CreateWindowExW(
                                    0, kPopupWindowClass, L"Sign in",
                                    WS_OVERLAPPEDWINDOW, px, py, popup_w,
                                    popup_h, auth_hwnd_, nullptr,
                                    ::GetModuleHandleW(nullptr), this);
                                if (!popup_hwnd) {
                                  deferral->Complete();
                                  return S_OK;
                                }

                                popup_hwnd_ = popup_hwnd;
                                ApplyDarkTitlebar(popup_hwnd_);
                                ::ShowWindow(popup_hwnd_, SW_SHOWNORMAL);
                                ::UpdateWindow(popup_hwnd_);

                                const HRESULT popup_hr =
                                    env_->CreateCoreWebView2Controller(
                                        popup_hwnd_,
                                        Microsoft::WRL::Callback<
                                            ICoreWebView2CreateCoreWebView2ControllerCompletedHandler>(
                                            [this, alive, target_hwnd,
                                             popup_hwnd, args_ref, deferral](
                                                HRESULT p_hr,
                                                ICoreWebView2Controller*
                                                    p_ctrl) -> HRESULT {
                                              if (!*alive ||
                                                  auth_hwnd_ != target_hwnd ||
                                                  popup_hwnd_ != popup_hwnd ||
                                                  FAILED(p_hr) ||
                                                  p_ctrl == nullptr) {
                                                if (p_ctrl != nullptr) {
                                                  p_ctrl->Close();
                                                }
                                                deferral->Complete();
                                                return S_OK;
                                              }

                                              popup_controller_ = p_ctrl;
                                              popup_controller_
                                                  ->get_CoreWebView2(
                                                      &popup_webview_);
                                              ResizePopupWebView();
                                              popup_controller_->put_IsVisible(
                                                  TRUE);

                                              if (popup_webview_) {
                                                EventRegistrationToken
                                                    close_token = {};
                                                popup_webview_
                                                    ->add_WindowCloseRequested(
                                                        Microsoft::WRL::Callback<
                                                            ICoreWebView2WindowCloseRequestedEventHandler>(
                                                            [this, alive,
                                                             popup_hwnd](
                                                                ICoreWebView2*,
                                                                IUnknown*)
                                                                -> HRESULT {
                                                              if (*alive &&
                                                                  popup_hwnd_ ==
                                                                      popup_hwnd) {
                                                                ::DestroyWindow(
                                                                    popup_hwnd);
                                                              }
                                                              return S_OK;
                                                            })
                                                            .Get(),
                                                        &close_token);
                                                args_ref->put_NewWindow(
                                                    popup_webview_.Get());
                                                args_ref->put_Handled(TRUE);
                                              }

                                              deferral->Complete();
                                              return S_OK;
                                            })
                                            .Get());
                                if (FAILED(popup_hr)) {
                                  ClosePopupWindow();
                                  deferral->Complete();
                                }
                                return S_OK;
                              })
                              .Get(),
                          &new_win_token);

                      auth_webview_->Navigate(target_url_.c_str());
                      ::SetTimer(auth_hwnd_, kPollTimerId, kPollIntervalMs,
                                 nullptr);
                      return S_OK;
                    })
                    .Get());
            return S_OK;
          })
          .Get());

  if (FAILED(hr) && channel_) {
    flutter::EncodableMap payload;
    payload[flutter::EncodableValue("message")] = flutter::EncodableValue(
        "Could not start Microsoft Edge WebView2 environment.");
    channel_->InvokeMethod(
        "onAuthError", std::make_unique<flutter::EncodableValue>(payload));
  }
}

void AuthWebviewBridge::ResizeAuthWebView() {
  if (!auth_hwnd_ || !auth_controller_) {
    return;
  }
  RECT bounds = {};
  if (::GetClientRect(auth_hwnd_, &bounds)) {
    auth_controller_->put_Bounds(bounds);
  }
}

void AuthWebviewBridge::ResizePopupWebView() {
  if (!popup_hwnd_ || !popup_controller_) {
    return;
  }
  RECT bounds = {};
  if (::GetClientRect(popup_hwnd_, &bounds)) {
    popup_controller_->put_Bounds(bounds);
  }
}

void AuthWebviewBridge::ProbeStorage() {
  if (!auth_webview_ || !*alive_) {
    return;
  }
  const auto alive = alive_;
  const HWND target_hwnd = auth_hwnd_;
  auth_webview_->ExecuteScript(
      kStorageProbeScript,
      Microsoft::WRL::Callback<ICoreWebView2ExecuteScriptCompletedHandler>(
          [this, alive, target_hwnd](HRESULT hr,
                                     LPCWSTR result_object_as_json) -> HRESULT {
            if (!*alive || auth_hwnd_ != target_hwnd || FAILED(hr) ||
                result_object_as_json == nullptr) {
              return S_OK;
            }
            const std::string utf8 = Utf8FromUtf16(result_object_as_json);
            if (utf8.empty() || utf8 == "null" || utf8 == "\"\"" ||
                utf8 == last_snapshot_) {
              return S_OK;
            }
            last_snapshot_ = utf8;
            if (channel_) {
              flutter::EncodableMap payload;
              payload[flutter::EncodableValue("json")] =
                  flutter::EncodableValue(utf8);
              channel_->InvokeMethod(
                  "onStorageSnapshot",
                  std::make_unique<flutter::EncodableValue>(payload));
            }
            return S_OK;
          })
          .Get());
}

void AuthWebviewBridge::ClosePopupWindow() {
  if (popup_controller_) {
    popup_controller_->Close();
    popup_controller_.Reset();
  }
  popup_webview_.Reset();
  if (popup_hwnd_) {
    HWND hwnd = popup_hwnd_;
    popup_hwnd_ = nullptr;
    ::DestroyWindow(hwnd);
  }
}

void AuthWebviewBridge::CloseAuthWindow(bool notify_dart) {
  is_closing_programmatically_ = true;
  if (auth_hwnd_) {
    ::KillTimer(auth_hwnd_, kPollTimerId);
  }
  ClosePopupWindow();
  if (auth_controller_) {
    auth_controller_->Close();
    auth_controller_.Reset();
  }
  auth_webview_.Reset();
  env_.Reset();
  last_snapshot_.clear();
  if (auth_hwnd_) {
    HWND hwnd = auth_hwnd_;
    auth_hwnd_ = nullptr;
    ::DestroyWindow(hwnd);
  }
  RemoveTempUserDataDir();
  is_closing_programmatically_ = false;

  if (notify_dart && channel_ && *alive_) {
    channel_->InvokeMethod("onAuthWindowClosed", nullptr);
  }
}

void AuthWebviewBridge::RemoveTempUserDataDir() {
  if (user_data_dir_.empty()) {
    return;
  }
  std::error_code ec;
  std::filesystem::remove_all(std::filesystem::path(user_data_dir_), ec);
  user_data_dir_.clear();
}

// static
LRESULT CALLBACK AuthWebviewBridge::AuthWndProc(HWND hwnd,
                                                UINT message,
                                                WPARAM wparam,
                                                LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<AuthWebviewBridge*>(cs->lpCreateParams);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    return TRUE;
  }

  auto* self = reinterpret_cast<AuthWebviewBridge*>(
      ::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (!self) {
    return ::DefWindowProcW(hwnd, message, wparam, lparam);
  }

  switch (message) {
    case WM_SIZE:
      self->ResizeAuthWebView();
      return 0;
    case WM_TIMER:
      if (wparam == kPollTimerId) {
        self->ProbeStorage();
        return 0;
      }
      break;
    case WM_DESTROY: {
      const bool should_notify =
          !self->is_closing_programmatically_ && *self->alive_;
      ::KillTimer(hwnd, kPollTimerId);
      self->auth_hwnd_ = nullptr;
      self->ClosePopupWindow();
      if (self->auth_controller_) {
        self->auth_controller_->Close();
        self->auth_controller_.Reset();
      }
      self->auth_webview_.Reset();
      self->env_.Reset();
      self->last_snapshot_.clear();
      self->RemoveTempUserDataDir();
      if (should_notify && self->channel_) {
        self->channel_->InvokeMethod("onAuthWindowClosed", nullptr);
      }
      return 0;
    }
    default:
      break;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}

// static
LRESULT CALLBACK AuthWebviewBridge::PopupWndProc(HWND hwnd,
                                                 UINT message,
                                                 WPARAM wparam,
                                                 LPARAM lparam) {
  if (message == WM_NCCREATE) {
    auto* cs = reinterpret_cast<CREATESTRUCTW*>(lparam);
    auto* self = static_cast<AuthWebviewBridge*>(cs->lpCreateParams);
    ::SetWindowLongPtrW(hwnd, GWLP_USERDATA, reinterpret_cast<LONG_PTR>(self));
    return TRUE;
  }

  auto* self = reinterpret_cast<AuthWebviewBridge*>(
      ::GetWindowLongPtrW(hwnd, GWLP_USERDATA));
  if (!self) {
    return ::DefWindowProcW(hwnd, message, wparam, lparam);
  }

  switch (message) {
    case WM_SIZE:
      self->ResizePopupWebView();
      return 0;
    case WM_DESTROY:
      if (self->popup_hwnd_ == hwnd) {
        self->popup_hwnd_ = nullptr;
        if (self->popup_controller_) {
          self->popup_controller_->Close();
          self->popup_controller_.Reset();
        }
        self->popup_webview_.Reset();
      }
      return 0;
    default:
      break;
  }

  return ::DefWindowProcW(hwnd, message, wparam, lparam);
}
