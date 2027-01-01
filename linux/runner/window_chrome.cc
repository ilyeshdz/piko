#include "window_chrome.h"

#include <cstring>
#include <sys/resource.h>

namespace {

struct WindowChrome {
  GtkWindow* window;
  GtkWidget* native_titlebar;
  FlMethodChannel* channel;
  GtkGesture* press_gesture;
  GdkEvent* press_event = nullptr;
};

void remember_press(GtkGestureMultiPress* gesture, gint, gdouble, gdouble,
                    gpointer user_data) {
  auto* chrome = static_cast<WindowChrome*>(user_data);
  auto* sequence =
      gtk_gesture_single_get_current_sequence(GTK_GESTURE_SINGLE(gesture));
  const GdkEvent* event =
      gtk_gesture_get_last_event(GTK_GESTURE(gesture), sequence);
  if (event != nullptr && event->type == GDK_BUTTON_PRESS) {
    g_clear_pointer(&chrome->press_event, gdk_event_free);
    chrome->press_event = gdk_event_copy(event);
  }
}

void start_dragging(WindowChrome* chrome) {
  // The method call arrives after GTK has dispatched the original press.
  // Keep the initiating device and timestamp for the compositor's move grab.
  g_autoptr(GdkEvent) event = g_steal_pointer(&chrome->press_event);
  if (event == nullptr) return;

  GdkWindow* surface = gtk_widget_get_window(GTK_WIDGET(chrome->window));
  GdkDevice* device = gdk_event_get_device(event);
  if (surface == nullptr || device == nullptr) return;

  GdkModifierType modifiers{};
  gdk_window_get_device_position(surface, device, nullptr, nullptr, &modifiers);
  if ((modifiers & GDK_BUTTON1_MASK) == 0) return;

  const auto& press = event->button;
  gdk_window_begin_move_drag_for_device(
      surface, device, press.button, static_cast<gint>(press.x_root),
      static_cast<gint>(press.y_root), press.time);
}

gboolean on_window_state(GtkWidget*, GdkEventWindowState* event,
                         gpointer user_data) {
  auto* chrome = static_cast<WindowChrome*>(user_data);
  if (event->changed_mask & GDK_WINDOW_STATE_MAXIMIZED) {
    g_autoptr(FlValue) maximized =
        fl_value_new_bool(event->new_window_state & GDK_WINDOW_STATE_MAXIMIZED);
    fl_method_channel_invoke_method(chrome->channel, "maximizedChanged",
                                    maximized, nullptr, nullptr, nullptr);
  }
  return FALSE;
}

void handle_call(FlMethodChannel*, FlMethodCall* call, gpointer user_data) {
  auto* chrome = static_cast<WindowChrome*>(user_data);
  const char* method = fl_method_call_get_name(call);
  g_autoptr(FlValue) result = nullptr;

  if (std::strcmp(method, "processCpuMicros") == 0) {
    rusage usage{};
    if (getrusage(RUSAGE_SELF, &usage) == 0) {
      result = fl_value_new_int(
          (usage.ru_utime.tv_sec + usage.ru_stime.tv_sec) * 1000000LL +
          usage.ru_utime.tv_usec + usage.ru_stime.tv_usec);
    }
  } else if (std::strcmp(method, "setNativeTitleBar") == 0) {
    FlValue* args = fl_method_call_get_args(call);
    if (fl_value_get_type(args) != FL_VALUE_TYPE_BOOL) {
      fl_method_call_respond_error(call, "invalid_arguments",
                                   "Expected a titlebar preference.", nullptr,
                                   nullptr);
      return;
    }
    gtk_widget_set_visible(chrome->native_titlebar, fl_value_get_bool(args));
    result = fl_value_new_bool(TRUE);
  } else if (std::strcmp(method, "startDragging") == 0) {
    start_dragging(chrome);
  } else if (std::strcmp(method, "zoom") == 0) {
    if (gtk_window_is_maximized(chrome->window)) {
      gtk_window_unmaximize(chrome->window);
    } else {
      gtk_window_maximize(chrome->window);
    }
  } else if (std::strcmp(method, "isMaximized") == 0) {
    result = fl_value_new_bool(gtk_window_is_maximized(chrome->window));
  } else if (std::strcmp(method, "minimize") == 0) {
    gtk_window_iconify(chrome->window);
  } else if (std::strcmp(method, "close") == 0) {
    fl_method_call_respond_success(call, nullptr, nullptr);
    gtk_window_close(chrome->window);
    return;
  } else {
    fl_method_call_respond_not_implemented(call, nullptr);
    return;
  }
  fl_method_call_respond_success(call, result, nullptr);
}

void destroy_chrome(GtkWidget* window, gpointer user_data) {
  auto* chrome = static_cast<WindowChrome*>(user_data);
  g_signal_handlers_disconnect_by_func(window, gpointer(on_window_state),
                                       chrome);
  fl_method_channel_set_method_call_handler(chrome->channel, nullptr, nullptr,
                                            nullptr);
  g_clear_object(&chrome->press_gesture);
  g_clear_object(&chrome->channel);
  g_clear_pointer(&chrome->press_event, gdk_event_free);
  delete chrome;
}

}  // namespace

void register_window_chrome(GtkWindow* window, FlView* view) {
  // Keep GTK's client-side resize frame in both modes. Hiding the header bar
  // lets Flutter fill the space without recreating the window or its surface.
  GtkWidget* titlebar = gtk_header_bar_new();
  gtk_header_bar_set_title(GTK_HEADER_BAR(titlebar), gtk_window_get_title(window));
  gtk_header_bar_set_has_subtitle(GTK_HEADER_BAR(titlebar), FALSE);
  gtk_header_bar_set_show_close_button(GTK_HEADER_BAR(titlebar), TRUE);
  gtk_window_set_titlebar(window, titlebar);
  gtk_widget_show(titlebar);

  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  FlMethodChannel* channel = fl_method_channel_new(
      fl_engine_get_binary_messenger(fl_view_get_engine(view)),
      "dev.piko/window", FL_METHOD_CODEC(codec));
  GtkGesture* press_gesture = gtk_gesture_multi_press_new(GTK_WIDGET(window));
  gtk_event_controller_set_propagation_phase(GTK_EVENT_CONTROLLER(press_gesture),
                                             GTK_PHASE_CAPTURE);

  auto* chrome = new WindowChrome{window, titlebar, channel, press_gesture};
  g_signal_connect(press_gesture, "pressed", G_CALLBACK(remember_press), chrome);
  g_signal_connect(window, "window-state-event", G_CALLBACK(on_window_state),
                   chrome);
  g_signal_connect(window, "destroy", G_CALLBACK(destroy_chrome), chrome);
  fl_method_channel_set_method_call_handler(channel, handle_call, chrome,
                                            nullptr);
}
