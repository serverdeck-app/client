  static weak var owner: MainFlutterWindow?
  private var tray: NSStatusItem?
  private var channel: FlutterMethodChannel?
  private var observation: NSKeyValueObservation?
  private var filesPicker: NSSavePanel?

  func installTray(_ controller: FlutterViewController) {
    Self.owner = self
    delegate = self
    installFiles(controller)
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

  private func installFiles(_ controller: FlutterViewController) {
    let files = SDFilesPort()
    let bridge = FlutterMethodChannel(name: "serverdeck/files.v1", binaryMessenger: controller.engine.binaryMessenger)
    bridge.setMethodCallHandler { [weak self] call, reply in
      guard let window = self else {
        reply(FlutterError(code: "SHUTTING_DOWN", message: nil, details: nil))
        return
      }
      guard var args = call.arguments as? [String: Any] else {
        reply(FlutterError(code: "INVALID_RESPONSE", message: nil, details: nil))
        return
      }
      if let value = args["bytes"] {
        // Only UInt8 has one-byte elements in StandardMethodCodec.
        guard let bytes = value as? FlutterStandardTypedData, bytes.elementSize == 1 else {
          reply(FlutterError(code: "INVALID_RESPONSE", message: nil, details: nil))
          return
        }
        args["bytes"] = bytes.data
      }
      let action = files.handle(call.method, arguments: args) { value, error in
        if let code = error {
          reply(FlutterError(code: code, message: nil, details: nil))
        } else if let bytes = value as? Data {
          reply(FlutterStandardTypedData(bytes: bytes))
        } else {
          reply(value)
        }
      }
      switch action {
      case .idle: return
      case .cancel:
        let panel = window.filesPicker
        window.filesPicker = nil
        panel?.cancel(nil)
      case .open, .save:
        let panel: NSSavePanel
        if action == .open {
          let open = NSOpenPanel()
          open.allowsMultipleSelection = false
          open.canChooseDirectories = false
          open.canChooseFiles = true
          open.resolvesAliases = false
          panel = open
        } else {
          panel = NSSavePanel()
          panel.nameFieldStringValue = "download.bin"
        }
        panel.canCreateDirectories = false
        window.filesPicker = panel
        panel.beginSheetModal(for: window) { [weak window, weak panel, weak files] response in
          // A dismissed sheet may return after a different pick has started.
          guard let selected = panel, window?.filesPicker === selected else { return }
          window?.filesPicker = nil
          files?.selected(response == .OK ? selected.url : nil)
        }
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
