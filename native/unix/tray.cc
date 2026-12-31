#include <libayatana-appindicator/app-indicator.h>
void install_files_channel(GtkWindow* window, FlBinaryMessenger* messenger);
static GtkWindow* desktop_window;
static FlMethodChannel* tray;
static gboolean connected;

struct TrayVisibility {
  bool hidden = false;
  constexpr void hide() { hidden = true; }
  constexpr void restore() { hidden = false; }
  constexpr bool show_first_frame() const { return !hidden; }
};
static TrayVisibility visibility;
constexpr bool test_first_frame_order() {
  TrayVisibility window;
  if (!window.show_first_frame()) return false;
  window.hide();
  if (window.show_first_frame()) return false;
  window.restore();
  return window.show_first_frame();
}
static_assert(test_first_frame_order(), "First frame must preserve tray intent");

static void emit_event(const char* type) {
  fl_method_channel_invoke_method(tray, type, nullptr, nullptr, nullptr, nullptr);
}

static gboolean on_close(GtkWidget*, GdkEvent*, gpointer) {
  emit_event("closeRequested");
  return TRUE;
}

static void on_connection(AppIndicator*, gboolean available, gpointer) {
  connected = available;
  if (!available) visibility.restore();
  emit_event(connected ? "trayReady" : "trayLost");
}

static void tray_call(FlMethodChannel*, FlMethodCall* call, gpointer) {
  const char* method = fl_method_call_get_name(call);
  gboolean ok = connected;
  if (g_str_equal(method, "windowPresented")) {
    ok = gtk_widget_get_mapped(GTK_WIDGET(desktop_window));
  } else if (g_str_equal(method, "trayPresented")) {
    ok = connected && !gtk_widget_get_visible(GTK_WIDGET(desktop_window));
  } else if (g_str_equal(method, "hide") && connected) {
    visibility.hide();
    gtk_widget_hide(GTK_WIDGET(desktop_window));
  } else if (g_str_equal(method, "show")) {
    visibility.restore();
    gtk_window_present(desktop_window);
    ok = TRUE;
  }
  g_autoptr(FlValue) result = fl_value_new_bool(ok);
  fl_method_call_respond_success(call, result, nullptr);
}

static void install_tray(GtkWindow* window, FlView* view) {
  desktop_window = window;
  auto messenger = fl_engine_get_binary_messenger(fl_view_get_engine(view));
  install_files_channel(window, messenger);
  g_autoptr(FlStandardMethodCodec) codec = fl_standard_method_codec_new();
  tray = fl_method_channel_new(messenger, "ru.serverdeck/tray", FL_METHOD_CODEC(codec));
  fl_method_channel_set_method_call_handler(tray, tray_call, nullptr, nullptr);
  g_signal_connect(window, "delete-event", G_CALLBACK(on_close), nullptr);
  auto indicator = app_indicator_new("serverdeck", "utilities-terminal",
                                     APP_INDICATOR_CATEGORY_APPLICATION_STATUS);
  g_signal_connect(indicator, "connection-changed", G_CALLBACK(on_connection), nullptr);
  auto menu = gtk_menu_new();
  auto open = gtk_menu_item_new_with_label("Открыть");
  auto quit = gtk_menu_item_new_with_label("Выход");
  g_signal_connect_swapped(open, "activate", G_CALLBACK(emit_event), (gpointer)"trayOpen");
  g_signal_connect_swapped(quit, "activate", G_CALLBACK(emit_event), (gpointer)"trayExit");
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), open);
  gtk_menu_shell_append(GTK_MENU_SHELL(menu), quit);
  gtk_widget_show_all(menu);
  app_indicator_set_menu(indicator, GTK_MENU(menu));
  app_indicator_set_status(indicator, APP_INDICATOR_STATUS_ACTIVE);
}
