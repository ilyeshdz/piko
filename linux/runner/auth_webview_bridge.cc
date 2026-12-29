#include "auth_webview_bridge.h"

#include <cstring>
#include <string>

#if PIKO_HAVE_WEBKITGTK
#include <webkit2/webkit2.h>
#endif

namespace {

constexpr char kChannelName[] = "dev.piko/native_browser";

#if PIKO_HAVE_WEBKITGTK
constexpr char kSafariUserAgent[] =
    "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/605.1.15 (KHTML, like Gecko) "
    "Version/18.0 Safari/605.1.15";

constexpr char kStorageProbeScript[] =
    "(function() {"
    "  try {"
    "    var h = location.hostname.toLowerCase();"
    "    if (location.protocol !== 'https:' ||"
    "        (h !== 'www.yapin.gg' && h !== 'yapin.gg' &&"
    "         h !== 'www.yapper.website' && h !== 'yapper.website')) {"
    "      return '';"
    "    }"
    "    var obf = localStorage.getItem('yp:1n00fw') || '';"
    "    var raw = localStorage.getItem('sb-dnfkuqzddwvtdojzgmdm-auth-token') || '';"
    "    if (!obf && !raw) return '';"
    "    return JSON.stringify({ obf: obf, raw: raw, origin: location.origin });"
    "  } catch (e) {"
    "    return '';"
    "  }"
    "})()";

constexpr guint kPollIntervalMs = 650;
#endif

}  // namespace

struct _AuthWebviewBridge {
  gint ref_count;
  gboolean alive;
  GtkWindow* host_window;
  FlMethodChannel* channel;
  GtkWidget* auth_window;
  GtkWidget* auth_webview;
  GtkWidget* popup_window;
  guint poll_timer_id;
  GCancellable* probe_cancellable;
  std::string last_snapshot;
  bool is_closing_programmatically;
};

static AuthWebviewBridge* bridge_ref(AuthWebviewBridge* self) {
  g_atomic_int_inc(&self->ref_count);
  return self;
}

static void bridge_unref(AuthWebviewBridge* self) {
  if (g_atomic_int_dec_and_test(&self->ref_count)) {
    g_clear_object(&self->channel);
    g_clear_object(&self->probe_cancellable);
    delete self;
  }
}

#if PIKO_HAVE_WEBKITGTK
static void close_popup_window(AuthWebviewBridge* self) {
  if (self->popup_window != nullptr) {
    GtkWidget* popup = self->popup_window;
    self->popup_window = nullptr;
    gtk_widget_destroy(popup);
  }
}

static void stop_poll_timer(AuthWebviewBridge* self) {
  if (self->poll_timer_id != 0) {
    g_source_remove(self->poll_timer_id);
    self->poll_timer_id = 0;
  }
}

static void cancel_probe(AuthWebviewBridge* self) {
  if (self->probe_cancellable != nullptr) {
    g_cancellable_cancel(self->probe_cancellable);
    g_clear_object(&self->probe_cancellable);
  }
}

static void close_auth_window(AuthWebviewBridge* self, bool notify_dart) {
  self->is_closing_programmatically = true;
  stop_poll_timer(self);
  cancel_probe(self);
  self->last_snapshot.clear();
  close_popup_window(self);
  if (self->auth_window != nullptr) {
    GtkWidget* window = self->auth_window;
    self->auth_window = nullptr;
    self->auth_webview = nullptr;
    gtk_widget_destroy(window);
  }
  self->is_closing_programmatically = false;

  if (notify_dart && self->alive && self->channel != nullptr) {
    fl_method_channel_invoke_method(self->channel, "onAuthWindowClosed",
                                    nullptr, nullptr, nullptr, nullptr);
  }
}

static void emit_storage_snapshot(AuthWebviewBridge* self, const gchar* json) {
  if (!self->alive || self->auth_window == nullptr || self->channel == nullptr ||
      json == nullptr || json[0] == '\0') {
    return;
  }
  if (self->last_snapshot == json) {
    return;
  }
  self->last_snapshot = json;
  g_autoptr(FlValue) payload = fl_value_new_map();
  fl_value_set_string_take(payload, "json", fl_value_new_string(json));
  fl_method_channel_invoke_method(self->channel, "onStorageSnapshot", payload,
                                  nullptr, nullptr, nullptr);
}

static void on_probe_finished(GObject* source_object,
                              GAsyncResult* result,
                              gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  WebKitWebView* webview = WEBKIT_WEB_VIEW(source_object);
  g_autoptr(GError) error = nullptr;

#if WEBKIT_CHECK_VERSION(2, 40, 0)
  JSCValue* value =
      webkit_web_view_evaluate_javascript_finish(webview, result, &error);
  if (error == nullptr && value != nullptr && jsc_value_is_string(value)) {
    g_autofree gchar* str = jsc_value_to_string(value);
    emit_storage_snapshot(self, str);
  }
  if (value != nullptr) {
    g_object_unref(value);
  }
#else
  WebKitJavascriptResult* js_result =
      webkit_web_view_run_javascript_finish(webview, result, &error);
  if (error == nullptr && js_result != nullptr) {
    JSCValue* value = webkit_javascript_result_get_js_value(js_result);
    if (value != nullptr && jsc_value_is_string(value)) {
      g_autofree gchar* str = jsc_value_to_string(value);
      emit_storage_snapshot(self, str);
    }
  }
  if (js_result != nullptr) {
    webkit_javascript_result_unref(js_result);
  }
#endif

  bridge_unref(self);
}

static void probe_storage(AuthWebviewBridge* self) {
  if (!self->alive || self->auth_webview == nullptr) {
    return;
  }
  if (self->probe_cancellable == nullptr) {
    self->probe_cancellable = g_cancellable_new();
  }
  bridge_ref(self);
#if WEBKIT_CHECK_VERSION(2, 40, 0)
  webkit_web_view_evaluate_javascript(
      WEBKIT_WEB_VIEW(self->auth_webview), kStorageProbeScript, -1, nullptr,
      nullptr, self->probe_cancellable, on_probe_finished, self);
#else
  webkit_web_view_run_javascript(WEBKIT_WEB_VIEW(self->auth_webview),
                                 kStorageProbeScript, self->probe_cancellable,
                                 on_probe_finished, self);
#endif
}

static gboolean on_poll_timer(gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  if (!self->alive || self->auth_webview == nullptr) {
    self->poll_timer_id = 0;
    return G_SOURCE_REMOVE;
  }
  probe_storage(self);
  return G_SOURCE_CONTINUE;
}

static void on_load_changed(WebKitWebView* /*web_view*/,
                            WebKitLoadEvent load_event,
                            gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  if (load_event == WEBKIT_LOAD_FINISHED) {
    probe_storage(self);
  }
}

static void configure_webview_settings(WebKitWebView* webview) {
  WebKitSettings* settings = webkit_web_view_get_settings(webview);
  webkit_settings_set_enable_javascript(settings, TRUE);
  webkit_settings_set_javascript_can_open_windows_automatically(settings, TRUE);
  webkit_settings_set_user_agent(settings, kSafariUserAgent);
}

static void on_popup_ready_to_show(WebKitWebView* /*web_view*/,
                                   gpointer user_data) {
  GtkWidget* popup_window = GTK_WIDGET(user_data);
  gtk_widget_show_all(popup_window);
}

static void on_popup_close_requested(WebKitWebView* /*web_view*/,
                                     gpointer user_data) {
  GtkWidget* popup_window = GTK_WIDGET(user_data);
  gtk_widget_destroy(popup_window);
}

static void on_popup_destroyed(GtkWidget* widget, gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  if (self->popup_window == widget) {
    self->popup_window = nullptr;
  }
}

static GtkWidget* on_create_popup(WebKitWebView* web_view,
                                  WebKitNavigationAction* /*navigation_action*/,
                                  gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  if (!self->alive || self->auth_window == nullptr) {
    return nullptr;
  }

  close_popup_window(self);

  GtkWidget* popup_webview = GTK_WIDGET(
      g_object_new(WEBKIT_TYPE_WEB_VIEW, "related-view", web_view, nullptr));
  configure_webview_settings(WEBKIT_WEB_VIEW(popup_webview));

  GtkWidget* popup_window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_title(GTK_WINDOW(popup_window), "Sign in");
  gtk_window_set_default_size(GTK_WINDOW(popup_window), 500, 660);
  gtk_window_set_transient_for(GTK_WINDOW(popup_window),
                               GTK_WINDOW(self->auth_window));
  gtk_window_set_position(GTK_WINDOW(popup_window),
                          GTK_WIN_POS_CENTER_ON_PARENT);
  gtk_container_add(GTK_CONTAINER(popup_window), popup_webview);

  self->popup_window = popup_window;

  g_signal_connect(popup_webview, "ready-to-show",
                   G_CALLBACK(on_popup_ready_to_show), popup_window);
  g_signal_connect(popup_webview, "close",
                   G_CALLBACK(on_popup_close_requested), popup_window);
  g_signal_connect(popup_window, "destroy", G_CALLBACK(on_popup_destroyed),
                   self);

  return popup_webview;
}

static void on_auth_window_destroyed(GtkWidget* widget, gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  if (self->auth_window != widget) {
    return;
  }
  const bool should_notify = !self->is_closing_programmatically && self->alive;
  stop_poll_timer(self);
  cancel_probe(self);
  self->last_snapshot.clear();
  close_popup_window(self);
  self->auth_window = nullptr;
  self->auth_webview = nullptr;

  if (should_notify && self->channel != nullptr) {
    fl_method_channel_invoke_method(self->channel, "onAuthWindowClosed",
                                    nullptr, nullptr, nullptr, nullptr);
  }
}

static void open_auth_window(AuthWebviewBridge* self,
                             const gchar* url,
                             const gchar* title) {
  close_auth_window(self, false);

  WebKitWebsiteDataManager* data_manager =
      webkit_website_data_manager_new_ephemeral();
  WebKitCookieManager* cookie_manager =
      webkit_website_data_manager_get_cookie_manager(data_manager);
  webkit_cookie_manager_set_accept_policy(cookie_manager,
                                          WEBKIT_COOKIE_POLICY_ACCEPT_ALWAYS);
  WebKitWebContext* context =
      webkit_web_context_new_with_website_data_manager(data_manager);
  g_object_unref(data_manager);

  GtkWidget* webview = GTK_WIDGET(
      g_object_new(WEBKIT_TYPE_WEB_VIEW, "web-context", context, nullptr));
  g_object_unref(context);
  configure_webview_settings(WEBKIT_WEB_VIEW(webview));

  GtkWidget* window = gtk_window_new(GTK_WINDOW_TOPLEVEL);
  gtk_window_set_title(GTK_WINDOW(window), title);
  gtk_window_set_default_size(GTK_WINDOW(window), 540, 740);
  if (self->host_window != nullptr) {
    gtk_window_set_transient_for(GTK_WINDOW(window), self->host_window);
    gtk_window_set_position(GTK_WINDOW(window), GTK_WIN_POS_CENTER_ON_PARENT);
  } else {
    gtk_window_set_position(GTK_WINDOW(window), GTK_WIN_POS_CENTER);
  }
  gtk_container_add(GTK_CONTAINER(window), webview);

  self->auth_window = window;
  self->auth_webview = webview;
  self->last_snapshot.clear();

  g_signal_connect(webview, "load-changed", G_CALLBACK(on_load_changed), self);
  g_signal_connect(webview, "create", G_CALLBACK(on_create_popup), self);
  g_signal_connect(window, "destroy", G_CALLBACK(on_auth_window_destroyed),
                   self);

  gtk_widget_show_all(window);
  gtk_window_present(GTK_WINDOW(window));
  webkit_web_view_load_uri(WEBKIT_WEB_VIEW(webview), url);

  self->poll_timer_id = g_timeout_add(kPollIntervalMs, on_poll_timer, self);
}
#endif

static void method_call_cb(FlMethodChannel* /*channel*/,
                           FlMethodCall* method_call,
                           gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
  const gchar* method = fl_method_call_get_name(method_call);
  FlValue* args = fl_method_call_get_args(method_call);

  if (std::strcmp(method, "openAuthWindow") == 0) {
#if PIKO_HAVE_WEBKITGTK
    const gchar* url = "https://www.yapper.website/?auth=in";
    const gchar* title = "Sign in to Yapin' — Piko";
    if (args != nullptr && fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* url_val = fl_value_lookup_string(args, "url");
      if (url_val != nullptr &&
          fl_value_get_type(url_val) == FL_VALUE_TYPE_STRING) {
        url = fl_value_get_string(url_val);
      }
      FlValue* title_val = fl_value_lookup_string(args, "title");
      if (title_val != nullptr &&
          fl_value_get_type(title_val) == FL_VALUE_TYPE_STRING) {
        title = fl_value_get_string(title_val);
      }
    }
    if (std::strncmp(url, "https://", 8) != 0) {
      fl_method_call_respond_error(method_call, "invalid_url",
                                   "Invalid sign-in URL.", nullptr, nullptr);
      return;
    }
    open_auth_window(self, url, title);
    g_autoptr(FlValue) result = fl_value_new_bool(TRUE);
    fl_method_call_respond_success(method_call, result, nullptr);
#else
    (void)args;
    (void)self;
    fl_method_call_respond_error(
        method_call, "webview_unavailable",
        "WebKitGTK is required for in-app sign-in on Linux. Install "
        "libwebkit2gtk-4.1-0 and rebuild Piko.",
        nullptr, nullptr);
#endif
    return;
  }

  if (std::strcmp(method, "setAuthWindowTitle") == 0) {
    if (self->auth_window != nullptr && args != nullptr &&
        fl_value_get_type(args) == FL_VALUE_TYPE_MAP) {
      FlValue* title_val = fl_value_lookup_string(args, "title");
      if (title_val != nullptr &&
          fl_value_get_type(title_val) == FL_VALUE_TYPE_STRING) {
        gtk_window_set_title(GTK_WINDOW(self->auth_window),
                             fl_value_get_string(title_val));
      }
    }
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  if (std::strcmp(method, "closeAuthWindow") == 0) {
#if PIKO_HAVE_WEBKITGTK
    close_auth_window(self, false);
#endif
    fl_method_call_respond_success(method_call, nullptr, nullptr);
    return;
  }

  fl_method_call_respond_not_implemented(method_call, nullptr);
}

static void on_host_window_destroy(GtkWidget* /*widget*/, gpointer user_data) {
  AuthWebviewBridge* self = static_cast<AuthWebviewBridge*>(user_data);
#if PIKO_HAVE_WEBKITGTK
  close_auth_window(self, false);
#endif
  self->host_window = nullptr;
}

AuthWebviewBridge* auth_webview_bridge_new(GtkWindow* host_window,
                                           FlView* view) {
  AuthWebviewBridge* self = new AuthWebviewBridge();
  self->ref_count = 1;
  self->alive = TRUE;
  self->host_window = host_window;
  self->channel = nullptr;
  self->auth_window = nullptr;
  self->auth_webview = nullptr;
  self->popup_window = nullptr;
  self->poll_timer_id = 0;
  self->probe_cancellable = nullptr;
  self->is_closing_programmatically = false;

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlBinaryMessenger* messenger =
      fl_engine_get_binary_messenger(fl_view_get_engine(view));
  self->channel =
      fl_method_channel_new(messenger, kChannelName, FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(self->channel, method_call_cb, self,
                                            nullptr);

  if (host_window != nullptr) {
    g_signal_connect(host_window, "destroy", G_CALLBACK(on_host_window_destroy),
                     self);
  }

  return self;
}

void auth_webview_bridge_free(AuthWebviewBridge* self) {
  if (self == nullptr) {
    return;
  }
  self->alive = FALSE;
  if (self->host_window != nullptr) {
    g_signal_handlers_disconnect_by_data(self->host_window, self);
    self->host_window = nullptr;
  }
#if PIKO_HAVE_WEBKITGTK
  close_auth_window(self, false);
#endif
  if (self->channel != nullptr) {
    fl_method_channel_set_method_call_handler(self->channel, nullptr, nullptr,
                                              nullptr);
  }
  bridge_unref(self);
}
