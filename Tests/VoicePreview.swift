import SwiftUI

// A headless walk through the production view. Uses deterministic provider fixtures.
@main @MainActor struct VoicePreview {
  static func main() async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let path = URL(fileURLWithPath: ".build/voice-walk")
    try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
    for i in 0..<8 {
      let theme = [Look.midnight, .paper, .studio][i % 3]
      let domain = "test.voice.\(UUID())"
      let defaults = UserDefaults(suiteName: domain)!
      defer { defaults.removePersistentDomain(forName: domain) }
      defaults.set(theme.rawValue, forKey: "folioLook")
      let catalog = ProviderCatalog(entries: [.codex: .init(state: i == 0 ? .missing : .ready, models: [])])
      let text = i == 4 ? String(repeating: VoicePair.original + " ", count: 9) : VoicePair.original
      let content = VoiceTryout(guide: "Write in first person. Keep the numbers.", look: theme, catalog: catalog,
        apply: i == 3 || i == 4 ? { _ in true } : nil, passage: .constant(text), fixture: i)
        .frame(width: 530).padding(24).frame(width: 600, height: 450)
        .foregroundStyle(theme.text).background(theme.canvas).buttonStyle(.foldSecondary)
        .defaultAppStorage(defaults).environment(\.colorScheme, theme == .midnight ? .dark : .light)
      let host = NSHostingView(rootView: content)
      let window = NSWindow(contentRect: NSMakeRect(-5000,0,600,450),styleMask: .borderless, backing: .buffered, defer: false)
      window.alphaValue = 0
      window.contentView = host
      window.orderBack(nil)
      defer { window.orderOut(nil); window.contentView = nil }
      func snap(_ key: String) async throws {
        try await Task.sleep(for: .milliseconds(360))
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(to: path.appendingPathComponent("\(i)-\(key).png"))
      }
      func click(_ x: Double, _ y: Double) {
        for kind in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          let event = NSEvent.mouseEvent(with: kind, location: NSPoint(x:x,y:450-y),
            modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil,
            eventNumber: 1, clickCount: 1, pressure: 1)!
          window.sendEvent(event)
        }
      }
      try await snap("input")
      click(i == 3 ? 235 : 94, i == 0 ? 264 : 312)
      try await snap("response")
      if i == 7 { click(300,257) }
      else if i < 5 && i != 3 { click(i % 2 == 0 ? 82 : 354,i == 0 ? 300 : 284) }
      try await snap("finish")
      if i < 5 { click(74,i == 0 ? 382 : i == 3 ? 361 : i == 4 ? 364 : 360); try await snap("reset") }
      func shot(_ key: String) throws -> Data {
        try Data(contentsOf: path.appendingPathComponent("\(i)-\(key).png"))
      }
      let initial = try shot("input"), response = try shot("response"), finish = try shot("finish")
      guard response != initial else { throw Failure("No response in round \(i)") }
      if i < 5 {
        guard try shot("reset") == initial else { throw Failure("Retry failed in round \(i)") }
        if i != 3 && finish == response { throw Failure("Vote failed in round \(i)") }
      }
      if i == 7 && initial != finish { throw Failure("Stop did not return to the original text") }
      print("Round", i + 1, theme, "passed")
    }
  }
}
