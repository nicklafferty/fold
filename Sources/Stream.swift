import SwiftUI

enum Provider: String, CaseIterable {
  case codex = "Codex"
  case claude = "Claude"
  case agy = "Antigravity"
  var command: String { self == .agy ? "agy" : rawValue.lowercased() }
}
typealias Object = [String: Any]
final class StreamJob: @unchecked Sendable {
  let process = Process()
  private let lock = NSLock()
  private var stopped = false
  func stop() {
    lock.lock()
    defer { lock.unlock() }
    stopped = true
    if process.isRunning { process.terminate() }
  }
  private(set) var artwork: Data?
  static func imageData(_ item: Object) -> Data? {
    guard item["type"] as? String == "imageGeneration" else { return nil }
    if let raw = item["result"] as? String, !raw.isEmpty,
      let bytes = Data(base64Encoded: raw) { return bytes }
    if let path = item["savedPath"] as? String {
      let url = URL(fileURLWithPath: path).resolvingSymlinksInPath()
      let folder = home.appendingPathComponent(".codex/generated_images").resolvingSymlinksInPath()
      if url.path.hasPrefix(folder.path + "/") { return try? Data(contentsOf: url) }
    }
    return nil
  }
  func run(
    _ engine: Provider, _ prompt: String,
    system: String = "You are a writing editor. Respond with text only.",
    choice: EngineChoice = EngineChoice(),
    catalog: Bool = false, images: [ChatImage] = [], imageReferences: [URL]? = nil, receive: (String) -> Void
  ) throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: dir) }
    process.currentDirectoryURL = dir
    guard let executable = engine.executable else {
      throw Failure("Open Settings → Models to install " + engine.rawValue + " and sign in.")
    }
    process.executableURL = URL(fileURLWithPath: executable)
    process.environment = Provider.environment
    let input = dir.appendingPathComponent("input")
    let err = dir.appendingPathComponent("err")
    let pipe = Pipe()
    let rpc = Pipe()
    try Data().write(to: err)
    process.standardError = try FileHandle(forWritingTo: err)
    process.standardOutput = pipe
    var attachments = [URL]()
    if engine == .codex || engine == .agy {
      for (i, image) in images.enumerated() {
        let url = dir.appendingPathComponent("quote-\(i + 1).png")
        try image.data.write(to: url)
        attachments.append(url)
      }
    }
    switch engine {
    case .codex:
      process.arguments = ["app-server", "--stdio"]
      process.standardInput = rpc
    case .claude:
      let instructions = dir.appendingPathComponent("system.txt")
      try Data(system.utf8).write(to: instructions)
      if images.isEmpty {
        try Data(prompt.utf8).write(to: input)
      } else {
        var content: [Object] = [["type": "text", "text": prompt]]
        for image in images {
          content.append(["type": "image", "source": ["type": "base64", "media_type": "image/png",
            "data": image.data.base64EncodedString()]])
        }
        let event: Object = ["type": "user", "message": ["role": "user", "content": content]]
        try (JSONSerialization.data(withJSONObject: event) + Data([10])).write(to: input)
      }
      process.standardInput = try FileHandle(forReadingFrom: input)
      process.arguments = [
        "-p", "--system-prompt-file", instructions.path, "--no-session-persistence",
        "--strict-mcp-config", "--tools", "", "--output-format",
        "stream-json", "--verbose", "--include-partial-messages",
      ]
    case .agy:
      let packet = WritingRequest(system: system, message: prompt, labels: [])
      try Data(packet.combined.utf8).write(to: input)
      process.standardInput = FileHandle.nullDevice
      process.arguments = [
        "--sandbox", "--no-server", "--disable-slash-commands", "--output-format", "stream-json",
        "--print-timeout", "180s", "-p",
        WritingRequest.bridge(for: attachments.map(\.lastPathComponent)),
      ]
    }
    if engine == .claude && catalog {
      let request = #"{"type":"control_request","request_id":"catalog","request":{"subtype":"initialize"}}"#
      try Data((request + "\n").utf8).write(to: input)
      process.standardInput = try FileHandle(forReadingFrom: input)
      process.arguments = ["-p", "--input-format", "stream-json", "--output-format", "stream-json",
        "--verbose", "--no-session-persistence", "--strict-mcp-config", "--tools", ""]
    } else if engine == .agy && catalog {
      process.arguments = ["models"]
    } else if engine != .codex {
      var args: [String] = []
      if engine == .claude && !images.isEmpty { args += ["--input-format","stream-json"] }
      if !choice.model.isEmpty { args += ["--model", choice.model] }
      if !choice.effort.isEmpty && engine == .claude { args += ["--effort", choice.effort] }
      process.arguments = args + (process.arguments ?? [])
    }
    func start() throws {
      lock.lock()
      defer { lock.unlock() }
      if stopped { throw CancellationError() }
      try process.run()
    }
    try start()
    defer { if process.isRunning { process.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + (catalog ? 25 : 900)) { [weak self] in
      self?.stop()
    }
    func send(_ message: Object) throws {
      var data = try JSONSerialization.data(withJSONObject: message)
      data.append(10)
      try rpc.fileHandleForWriting.write(contentsOf: data)
    }
    if engine == .codex {
      try send([
        "id": 1, "method": "initialize",
        "params": ["clientInfo": ["name": "folio", "version": "1.0", "title": "Fold"]],
      ])
    }
    var configuredModel: String?
    var standardSpeed = false
    func startThread() throws {
      var options: Object = [
        "ephemeral": true, "cwd": dir.path, "approvalPolicy": "never", "sandbox": "read-only",
        "config": ["features.shell_tool": false, "web_search": "disabled"],
        "baseInstructions":
          system,
      ]
      if !choice.model.isEmpty { options["model"] = choice.model }
      if standardSpeed { options["serviceTier"] = NSNull() }
      try send(["id": 2, "method": "thread/start", "params": options])
    }
    var buffer = Data()
    var emitted = false
    while true {
      let chunk = pipe.fileHandleForReading.availableData
      if chunk.isEmpty { break }
      buffer.append(chunk)
      while let end = buffer.firstIndex(of: 10) {
        let line = buffer[..<end]
        buffer.removeSubrange(...end)
        if catalog && engine == .agy {
          receive(String(decoding: line, as: UTF8.self))
          emitted = true
          continue
        }
        guard let obj = try? JSONSerialization.jsonObject(with: line) as? Object else { continue }
        var delta: String?
        switch engine {
        case .claude:
          if catalog {
            guard let envelope = obj["response"] as? Object,
              let result = envelope["response"] as? Object, let models = result["models"] as? [Object]
            else { continue }
            receive(String(decoding: try JSONSerialization.data(withJSONObject: models), as: UTF8.self))
            return
          }
          let event = obj["event"] as? Object
          delta = (event?["delta"] as? Object)?["text"] as? String
          if obj["type"] as? String == "result" {
            if obj["is_error"] as? Bool == true {
              throw Failure(obj["result"] as? String ?? "Claude failed.")
            }
            if !emitted { delta = obj["result"] as? String }
          }
        case .agy:
          if let step = obj["step_update"] as? Object,
            step["step_type"] as? String == "agent_response"
          {
            delta = step["text_delta"] as? String
          }
          if let result = obj["result"] as? Object {
            guard result["status"] as? String == "SUCCESS" else {
              throw Failure("Antigravity could not finish this turn.")
            }
            if !emitted { delta = result["response"] as? String }
          }
        case .codex:
          if catalog, obj["id"] as? Int == 4 {
            let config = (obj["result"] as? Object)?["config"] as? Object
            configuredModel = config?["model"] as? String
            try send(["id": 2, "method": "model/list", "params": Object()])
            continue
          }
          if let error = obj["error"] as? Object {
            throw Failure(error["message"] as? String ?? "Codex failed.")
          }
          let params = obj["params"] as? Object ?? [:]
          if let method = obj["method"] as? String {
            if let id = obj["id"] {
              try send(["id": id, "error": ["code": -32601, "message": "No tools available"]])
              continue
            }
            if imageReferences != nil, method == "item/completed", let item = params["item"] as? Object,
              let bytes = Self.imageData(item) {
              artwork = bytes
              emitted = true
            }
            if method == "item/agentMessage/delta" { delta = params["delta"] as? String }
            if method == "turn/completed", let turn = params["turn"] as? Object {
              guard turn["status"] as? String == "completed", emitted else {
                let message = (turn["error"] as? Object)?["message"] as? String ?? "Codex returned no answer."
                if !emitted, !standardSpeed, message.contains("Fast mode isn't available") {
                  standardSpeed = true
                  try startThread()
                  continue
                }
                throw Failure(message)
              }
              return
            }
          } else if obj["id"] as? Int == 1 {
            try send(["method": "initialized"])
            if catalog {
              try send(["id": 4, "method": "config/read", "params": ["includeLayers": false]])
              continue
            }
            try startThread()
          } else if catalog, obj["id"] as? Int == 2, let result = obj["result"] as? Object,
            let data = result["data"] as? [Object]
          {
            var models = data
            if let configuredModel, !configuredModel.isEmpty {
              for i in models.indices {
                models[i]["isDefault"] = (models[i]["model"] as? String) == configuredModel
              }
              if !models.contains(where: { $0["isDefault"] as? Bool == true }) {
                models.append(["model": configuredModel, "displayName": configuredModel, "isDefault": true])
              }
            }
            receive(String(decoding: try JSONSerialization.data(withJSONObject: models), as: UTF8.self))
            return
          } else if obj["id"] as? Int == 2, let result = obj["result"] as? Object,
            let thread = result["thread"] as? Object, let id = thread["id"] as? String
          {
            var inputs: [Object] = [["type": "text", "text": prompt]]
            for ref in (imageReferences ?? []) + attachments { inputs.append(["type": "localImage", "path": ref.path]) }
            var turn: Object = ["threadId": id, "input": inputs]
            if standardSpeed { turn["serviceTier"] = NSNull() }
            if !choice.effort.isEmpty { turn["effort"] = choice.effort }
            try send(["id": 3, "method": "turn/start", "params": turn])
          }
        }
        if let delta, !delta.isEmpty {
          emitted = true
          receive(delta)
        }
      }
    }
    process.waitUntilExit()
    if engine == .codex || process.terminationStatus != 0 || !emitted {
      let reason = (try? String(contentsOf: err, encoding: .utf8)) ?? ""
      throw Failure(
        reason.isEmpty
          ? "No response. Check your " + engine.rawValue + " sign-in." : String(reason.suffix(400)))
    }
  }
}
