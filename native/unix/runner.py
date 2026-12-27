"""Attach desktop services to a freshly generated, pinned Flutter runner."""
from pathlib import Path
import sys


def patch(path, before, after):
    file = Path(path)
    text = file.read_text()
    if text.count(before) != 1:
        raise ValueError(f"Unexpected runner template: {path}")
    file.write_text(text.replace(before, after))


if sys.argv[1] == "macos":
    window = "macos/Runner/MainFlutterWindow.swift"
    patch(window, "class MainFlutterWindow: NSWindow {",
          "class MainFlutterWindow: NSWindow, NSWindowDelegate {\n" +
          Path("native/unix/tray.swift").read_text())
    patch(window, "super.awakeFromNib()", "super.awakeFromNib()\n    installTray(flutterViewController)")
    patch("macos/Runner/AppDelegate.swift", "class AppDelegate: FlutterAppDelegate {",
          """class AppDelegate: FlutterAppDelegate {
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    MainFlutterWindow.owner?.reopen()
    return true
  }""")
else:
    file = "linux/runner/my_application.cc"
    patch(file, "G_APPLICATION_NON_UNIQUE", "G_APPLICATION_DEFAULT_FLAGS")
    patch(file, "// Called when first Flutter frame received.", Path("native/unix/tray.cc").read_text())
    patch(file, "  gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));",
          "  if (visibility.show_first_frame()) gtk_widget_show(gtk_widget_get_toplevel(GTK_WIDGET(view)));")
    patch(file, "  GtkWindow* window =", """  if (desktop_window) {
    visibility.restore();
    gtk_window_present(desktop_window);
    emit_event("activationRequested");
    return;
  }
  GtkWindow* window =""")
    patch(file, "  gtk_widget_realize(GTK_WIDGET(view));",
          "  install_tray(window, view);\n  gtk_widget_realize(GTK_WIDGET(view));")
    with open("linux/runner/CMakeLists.txt", "a") as out:
        out.write("""
pkg_check_modules(INDICATOR REQUIRED IMPORTED_TARGET ayatana-appindicator3-0.1)
target_link_libraries($EMPTY PRIVATE PkgConfig::INDICATOR)
""".replace("$EMPTY", "$" + "{BINARY_NAME}"))
