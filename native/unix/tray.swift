  static weak var owner: MainFlutterWindow?
  private var tray: NSStatusItem?
  private var channel: FlutterMethodChannel?
  private var observation: NSKeyValueObservation?

  func installTray(_ controller: FlutterViewController) {
    Self.owner = self
    delegate = self
    let bridge = FlutterMethodChannel(name: "ru.serverdeck/tray", binaryMessenger: controller.engine.binaryMessenger)
    channel = bridge
    let status = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    tray = status
    status.button?.title = "ServerDeck"
    let menu = NSMenu()
    menu.addItem(withTitle: "Открыть", action: #selector(openTray), keyEquivalent: "").target = self
    menu.addItem(withTitle: "Выход", action: #selector(exitTray), keyEquivalent: "").target = self
    status.menu = menu
    observation = status.observe(\.isVisible, options: [.new]) { [weak self] item, _ in
      self?.channel?.invokeMethod(item.isVisible ? "trayReady" : "trayLost", arguments: nil)
    }
    bridge.setMethodCallHandler { [weak self] call, reply in
      guard let window = self else { reply(false); return }
      switch call.method {
      case "windowPresented": reply(window.isVisible && !window.isMiniaturized)
      case "trayPresented": reply(!window.isVisible && window.tray?.isVisible == true)
      case "show":
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        reply(true)
      case "hide":
        guard window.tray?.isVisible == true else { reply(false); return }
        window.orderOut(nil)
        reply(true)
      case "available":
        window.tray?.isVisible = true
        reply(window.tray?.isVisible == true)
      default: reply(FlutterMethodNotImplemented)
      }
    }
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    channel?.invokeMethod("closeRequested", arguments: nil)
    return false
  }
  func reopen() { channel?.invokeMethod("activationRequested", arguments: nil) }
  @objc private func openTray() { channel?.invokeMethod("trayOpen", arguments: nil) }
  @objc private func exitTray() { channel?.invokeMethod("trayExit", arguments: nil) }
