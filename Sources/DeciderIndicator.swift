import SwiftUI

struct DeciderStatus: Equatable {
  let bytes: UInt64?
  let active: Bool
  let remaining: Duration?

  // Use the same physical footprint as Activity Monitor. RSS also counts mapped model pages.
  static func footprint(_ pid: pid_t) -> UInt64? {
    var usage = rusage_info_v0()
    let result = withUnsafeMutablePointer(to: &usage) {
      $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) {
        proc_pid_rusage(pid, RUSAGE_INFO_V0, $0)
      }
    }
    return result == 0 ? usage.ri_phys_footprint : nil
  }

  var memory: String? {
    guard let bytes else { return nil }
    let mb = Double(bytes) / 1_000_000
    return mb < 1000 ? String(format: "%.0f MB", mb) : String(format: "%.1f GB", mb / 1000)
  }

  var countdown: String? {
    guard !active, let remaining else { return nil }
    let parts = remaining.components
    let seconds = max(0, parts.seconds + (parts.attoseconds > 0 ? 1 : 0))
    return String(format: "%lld:%02lld", seconds / 60, seconds % 60)
  }

  var description: String {
    let ram = memory.map { "Memory footprint \($0)." } ?? "Memory reading unavailable."
    let state = active ? "Reviewing." : countdown.map { "Quits in \($0) if idle." } ?? "No automatic quit scheduled."
    return "Decider is running. \(ram) \(state)"
  }
}

struct DeciderIndicator: View {
  let accent: Color
  #if VISUAL_TESTS
    static var fixture: DeciderStatus?
  #else
    @State private var pid: pid_t?
    @State private var sample: DeciderStatus?
  #endif

  var body: some View {
    #if VISUAL_TESTS
      Spacer()
      if let status = Self.fixture { readout(status) }
    #else
      // Listen for process changes without probing the server or starting its model.
      Spacer()
        .onReceive(NSWorkspace.shared.publisher(for: \.runningApplications)) { apps in
          let next = apps.first { $0.bundleIdentifier == "ai.perplexity.decider" && !$0.isTerminated }?.processIdentifier
          if next != pid { sample = nil; pid = next }
        }
        .task(id: pid) {
          guard let pid else { return }
          while !Task.isCancelled {
            let value = await Decider.shared.status(for: pid)
            guard !Task.isCancelled, self.pid == pid else { return }
            if sample != value { sample = value }
            do { try await Task.sleep(for: .seconds(1)) } catch { return }
          }
        }
      if let sample { readout(sample) }
    #endif
  }

  private func readout(_ status: DeciderStatus) -> some View {
    ViewThatFits(in: .horizontal) {
      label(status, full: true)
      label(status, full: false)
    }
    .layoutPriority(1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(status.description)
    .help(status.description)
  }

  private func label(_ status: DeciderStatus, full: Bool) -> some View {
    HStack(spacing: 6) {
      Image(systemName: "waveform.circle.fill").foregroundStyle(accent)
      if full { Text("Decider").foregroundStyle(accent) }
      if let ram = status.memory { Text(ram) }
      if let time = status.countdown {
        Image(systemName: "timer").imageScale(.small)
        Text(time)
      } else if status.active && full {
        Text("Reviewing")
      }
    }.monospacedDigit().fixedSize()
  }
}
