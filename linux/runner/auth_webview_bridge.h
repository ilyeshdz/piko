#ifndef FLUTTER_AUTH_WEBVIEW_BRIDGE_H_
#define FLUTTER_AUTH_WEBVIEW_BRIDGE_H_

#include <flutter_linux/flutter_linux.h>
#include <gtk/gtk.h>

// Opaque native WebKitGTK sign-in window bridge behind dev.piko/native_browser.
typedef struct _AuthWebviewBridge AuthWebviewBridge;

AuthWebviewBridge* auth_webview_bridge_new(GtkWindow* host_window, FlView* view);
void auth_webview_bridge_free(AuthWebviewBridge* bridge);

#endif  // FLUTTER_AUTH_WEBVIEW_BRIDGE_H_
