import Foundation

// No engine, AppKit or real panel. Only the Foundation bridge and the native
// worker see these temporary paths.
private final class Ticket {
  let port = SDFilesPort()
  let epoch = UUID().uuidString.lowercased()
  var action = UUID().uuidString.lowercased()
  var token: String?

  func arguments(_ fields: [String: Any]) -> [String: Any] {
    var args: [String: Any] = ["version": 1, "ownerEpoch": epoch, "actionId": action]
    if let value = token { args["token"] = value }
    return args.merging(fields) { _, value in value }
  }

  @discardableResult
  func call(_ method: String, _ fields: [String: Any] = [:], selection: URL? = nil,
            error expected: String? = nil) -> Any? {
    var done = false
    var result: Any?
    let panel = port.handle(method, arguments: arguments(fields)) { value, error in
      precondition(Thread.isMainThread && !done && error == expected)
      precondition(error == nil || value == nil)
      result = value
      done = true
    }
    if panel == .open || panel == .save {
      precondition(!done && method == "pick")
      precondition(panel == (fields["direction"] as? String == "upload" ? .open : .save))
      port.selected(selection)
    } else {
      precondition(panel == .idle)
    }
    let deadline = ProcessInfo.processInfo.systemUptime + 5
    while !done {
      precondition(ProcessInfo.processInfo.systemUptime < deadline)
      _ = RunLoop.main.run(mode: .default, before: Date(timeIntervalSinceNow: 0.01))
    }
    return result
  }

  func pick(_ file: URL, upload: Bool, size: Int? = nil) {
    let result = call("pick", ["direction": upload ? "upload" : "download"],
                      selection: file) as! [String: Any]
    precondition(result.count == 3 && result["name"] as? String == file.lastPathComponent)
    token = result["token"] as? String
    precondition(token?.count == 32)
    if let count = size {
      precondition(result["size"] as? Int == count)
    } else {
      precondition(result["size"] is NSNull)
    }
  }
}

@main
private struct FilesTest {
  static let fm = FileManager.default

  static func roundTrip(_ file: URL, _ bytes: Data) throws {
    let output = Ticket()
    output.pick(file, upload: false)
    precondition(!fm.fileExists(atPath: file.path))
    if !bytes.isEmpty {
      let n = output.call("write", ["offset": 0, "bytes": bytes])
      precondition(n as? Int == bytes.count)
    }
    precondition(output.call("finish") as? Bool == true)
    let stored = try Data(contentsOf: file)
    precondition(stored == bytes)
    output.call("finish", error: "STALE")

    let input = Ticket()
    input.pick(file, upload: true, size: bytes.count)
    input.call("verifySource", ["token": String(repeating: "g", count: 32)], error: "INVALID_RESPONSE")
    let verified = input.call("verifySource") as! [String: Any]
    precondition(verified.count == 1 && verified["size"] as? Int == bytes.count)
    if !bytes.isEmpty {
      let read = input.call("read", ["offset": 0, "count": bytes.count])
      precondition(read as? Data == bytes)
    }
    precondition(input.call("read", ["offset": bytes.count, "count": 1]) == nil)
    precondition(input.call("finish") as? Bool == true)

    let collision = Ticket()
    collision.pick(file, upload: false)
    collision.call("finish", error: "CONFLICT")
    let kept = try Data(contentsOf: file)
    precondition(kept == bytes)
  }

  static func changed(_ file: URL, replace: Bool, afterRead: Bool) throws {
    try Data([1]).write(to: file)
    let date = Date(timeIntervalSince1970: 1_700_000_000)
    try fm.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    let source = Ticket()
    source.pick(file, upload: true, size: 1)
    if afterRead {
      source.call("verifySource")
      precondition(source.call("read", ["offset": 0, "count": 1]) as? Data == Data([1]))
      precondition(source.call("read", ["offset": 1, "count": 1]) == nil)
    }
    if replace {
      try fm.moveItem(at: file, to: file.appendingPathExtension("old"))
      try Data([2]).write(to: file)
      try fm.setAttributes([.modificationDate: date], ofItemAtPath: file.path)
    } else {
      let handle = try FileHandle(forWritingTo: file)
      try handle.write(contentsOf: Data([2]))
      try handle.close()
      try fm.setAttributes([.modificationDate: date.addingTimeInterval(2)], ofItemAtPath: file.path)
    }
    source.call(afterRead ? "finish" : "verifySource", error: "CONFLICT")
    source.call("verifySource", error: "STALE")
  }

  static func cancellation(_ file: URL) {
    let ticket = Ticket()
    let fields = ["direction": "download"]
    ticket.call("pick", ["direction": "download", "version": true], error: "INVALID_RESPONSE")
    ticket.call("pick", ["direction": "download", "extra": 0], error: "INVALID_RESPONSE")
    precondition(ticket.call("pick", fields) == nil)
    ticket.call("pick", ["direction": "download", "ownerEpoch": ticket.action], error: "STALE")
    ticket.action = UUID().uuidString.lowercased()
    var cancelled = false
    let panel = ticket.port.handle("pick", arguments: ticket.arguments(fields)) { value, error in
      precondition(!cancelled && value == nil && error == "STALE")
      cancelled = true
    }
    precondition(panel == .save)
    ticket.call("pick", fields, error: "BUSY")
    let cancel = ticket.port.handle("cancel", arguments: ticket.arguments([:])) { value, error in
      precondition(value as? Bool == true && error == nil)
    }
    precondition(cancel == .cancel && cancelled)
    ticket.port.selected(file)
    precondition(ticket.call("cancel") as? Bool == true)
    precondition(!fm.fileExists(atPath: file.path))
  }

  static func main() throws {
    let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    func fresh() -> URL { root.appendingPathComponent(UUID().uuidString) }
    cancellation(fresh())
    try roundTrip(fresh(), Data())
    try roundTrip(fresh(), Data([0, 1, 255]))
    for replace in [false, true] {
      for afterRead in [false, true] {
        try changed(fresh(), replace: replace, afterRead: afterRead)
      }
    }
    let missing = Ticket()
    missing.pick(fresh().appendingPathComponent("file"), upload: false)
    missing.call("finish", error: "NOT_FOUND")
  }
}
