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
    # Compile the shared file worker into the Runner target for both arches.
    # The test binary uses the same bridge, without Cocoa or Flutter.
    project = "macos/Runner.xcodeproj/project.pbxproj"
    source = "019F11E50000000000000001 /* files_bridge.mm */"
    build = "019F11E50000000000000002 /* files_bridge.mm in Sources */"
    patch(project, "/* Begin PBXFileReference section */",
          "/* Begin PBXFileReference section */\n\t\t" + source +
          ' = {isa = PBXFileReference; lastKnownFileType = sourcecode.cpp.objcpp; '
          'path = "../native/unix/files_bridge.mm"; sourceTree = SOURCE_ROOT; };')
    patch(project, "/* Begin PBXBuildFile section */",
          "/* Begin PBXBuildFile section */\n\t\t" + build +
          " = {isa = PBXBuildFile; fileRef = " + source + "; };")
    for existing, item in (("MainFlutterWindow.swift", source),
                           ("MainFlutterWindow.swift in Sources", build)):
        marker = f"/* {existing} */,"
        patch(project, marker, marker + "\n\t\t\t\t" + item + ",")
    with open("macos/Runner/Configs/AppInfo.xcconfig", "a") as out:
        out.write("""
CLANG_CXX_LANGUAGE_STANDARD = c++17
SWIFT_OBJC_BRIDGING_HEADER = $(SRCROOT)/../native/unix/files_bridge.h
""")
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
target_compile_features($EMPTY PRIVATE cxx_std_17)
target_sources($EMPTY PRIVATE "../../native/unix/files_channel.cc")
""".replace("$EMPTY", "$" + "{BINARY_NAME}"))
