#ifndef RUNNER_AUTH_WEBVIEW_BRIDGE_H_
#define RUNNER_AUTH_WEBVIEW_BRIDGE_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <windows.h>

#pragma warning(push, 3)
#include <wrl/client.h>
#include <WebView2.h>
#pragma warning(pop)

#include <memory>
#include <string>

// Hosts a top-level Win32 Microsoft Edge WebView2 sign-in window (with popup
// window support for Google Identity Services) behind dev.piko/native_browser.
class AuthWebviewBridge {
 public:
  AuthWebviewBridge(HWND host_hwnd, flutter::BinaryMessenger* messenger);
  ~AuthWebviewBridge();

  AuthWebviewBridge(const AuthWebviewBridge&) = delete;
  AuthWebviewBridge& operator=(const AuthWebviewBridge&) = delete;

 private:
  void HandleMethodCall(
      const flutter::MethodCall<flutter::EncodableValue>& call,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  void OpenAuthWindow(
      const std::wstring& url,
      const std::wstring& title,
      std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void CloseAuthWindow(bool notify_dart);
  void ClosePopupWindow();
  void InitializeWebView();
  void ResizeAuthWebView();
  void ResizePopupWebView();
  void ProbeStorage();
  void RemoveTempUserDataDir();
  void RegisterWindowClasses();

  static LRESULT CALLBACK AuthWndProc(HWND hwnd,
                                      UINT message,
                                      WPARAM wparam,
                                      LPARAM lparam);
  static LRESULT CALLBACK PopupWndProc(HWND hwnd,
                                       UINT message,
                                       WPARAM wparam,
                                       LPARAM lparam);

  HWND host_hwnd_ = nullptr;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> channel_;
  std::shared_ptr<bool> alive_;

  HWND auth_hwnd_ = nullptr;
  HWND popup_hwnd_ = nullptr;
  Microsoft::WRL::ComPtr<ICoreWebView2Environment> env_;
  Microsoft::WRL::ComPtr<ICoreWebView2Controller> auth_controller_;
  Microsoft::WRL::ComPtr<ICoreWebView2> auth_webview_;
  Microsoft::WRL::ComPtr<ICoreWebView2Controller> popup_controller_;
  Microsoft::WRL::ComPtr<ICoreWebView2> popup_webview_;

  std::wstring target_url_;
  std::wstring user_data_dir_;
  std::string last_snapshot_;
  bool classes_registered_ = false;
  bool is_closing_programmatically_ = false;
};

#endif  // RUNNER_AUTH_WEBVIEW_BRIDGE_H_
