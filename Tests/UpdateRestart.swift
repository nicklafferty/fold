import SwiftUI

// Run in a separate process so AppKit can actually quit. No real install or download.
@main struct UpdateRestartTest {
  @MainActor final class State: ObservableObject {
    @Published var presented = false
    var expectingRestart = false
  }

  struct Host: View {
    @ObservedObject var state: State
    var body: some View {
      Text("Test").frame(width: 600, height: 450)
        .modifier(UpdateSheet(presented: $state.presented, look: .midnight,
          available: .constant("1.0.5"), staged: "1.0.5", progress: nil,
          verifying: false, issue: nil, install: { exit(2) }) {
            guard state.expectingRestart, !FoldInstaller.restartBlocked else { exit(3) }
            _ = NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
              object: NSApp, queue: .main) { _ in
                FileManager.default.createFile(atPath: CommandLine.arguments[1], contents: nil)
              }
            NSApp.terminate(nil)
          })
    }
  }

  @MainActor static func main() {
    NSApplication.shared.setActivationPolicy(.prohibited)
    Task { @MainActor in
      let state = State()
      let window = NSWindow(contentRect: NSMakeRect(-10000, 0, 600, 450),
        styleMask: .titled, backing: .buffered, defer: false)
      window.alphaValue = 0
      window.contentView = NSHostingView(rootView: Host(state: state))
      window.setFrameOrigin(.init(x: -10000, y: 0))
      window.orderBack(nil)
      try? await Task.sleep(for: .milliseconds(200))
      for restart in [false, true] {
        state.expectingRestart = restart
        state.presented = true
        try? await Task.sleep(for: .milliseconds(600))
        guard let sheet = window.attachedSheet, FoldInstaller.restartBlocked else { exit(4) }
        // Send clicks directly to Later, then Restart Now, inside this test window only.
        let point = NSPoint(x: sheet.frame.width - (restart ? 75 : 170), y: 37)
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
          sheet.sendEvent(NSEvent.mouseEvent(with: type, location: point, modifierFlags: [],
            timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: sheet.windowNumber,
            context: nil, eventNumber: 1, clickCount: 1, pressure: 1)!)
        }
        try? await Task.sleep(for: .seconds(restart ? 3 : 1))
        guard window.attachedSheet == nil else { exit(5) }
      }
      exit(6) // Restart Now failed to terminate.
    }
    NSApplication.shared.run()
  }
}
