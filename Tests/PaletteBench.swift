import SwiftUI

@main struct Probe {
  @MainActor static func main() async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let m = Model()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: folder) }
    m.store = Store(root: folder)
    m.site = Site.all[0]
    m.sites = [m.site]
    m.posts = (1...300).map {
      Post(
        "content/blog/sample\($0).md",
        "# Sample \($0)\n" + String(repeating: "Long body about a model.\n", count: 250))
    }
    m.open(m.posts[0])
    let host = NSHostingView(rootView: Desk(m: m).frame(width: 1260, height: 790))
    let w = NSWindow(
      contentRect: NSRect(x: -5000, y: 0, width: 1260, height: 790), styleMask: [.titled],
      backing: .buffered, defer: false)
    w.alphaValue = 0
    w.contentView = host
    w.orderBack(nil)
    defer { w.orderOut(nil) }
    try await Task.sleep(for: .milliseconds(300))
    var times = [Double]()
    for i in 0..<11 {
      let start = Date()
      m.commandK()
      while Date().timeIntervalSince(start) < 1 {
        if let field = (w.attachedSheet ?? w).firstResponder as? NSTextView, field.isFieldEditor {
          times.append(-start.timeIntervalSinceNow * 1000)
          for letter in "model" {
            field.insertText(String(letter), replacementRange: field.selectedRange())
          }
          guard field.string == "model" else { throw Failure("Lost palette input") }
          break
        }
        try await Task.sleep(for: .milliseconds(1))
      }
      guard times.count == i + 1 else { throw Failure("No palette field") }
      try await Task.sleep(for: .milliseconds(25))
      m.commandK()
      try await Task.sleep(for: .milliseconds(400))
    }
    print("ms", times)
    print("First", times[0], "warm median", times.dropFirst().sorted()[4...5].reduce(0, +) / 2)
  }
}
