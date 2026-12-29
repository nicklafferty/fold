import SwiftUI

/// One in-memory catalog per Fold session. No prompts or account credentials are stored.
@MainActor final class ProviderCatalog: ObservableObject {
  struct Entry: Sendable {
    let state: ModelSetup.State
    let models: [EngineInfo]
    var problem: String?

    static func discover(_ provider: Provider, _ known: ModelSetup.State?) -> Self {
      let state = known ?? ModelSetup.check(provider)
      guard state == .ready else { return Entry(state: state, models: []) }
      do { return Entry(state: state, models: try EngineInfo.list(provider)) }
      catch { return Entry(state: state, models: [], problem: error.localizedDescription) }
    }
  }

  @Published private(set) var entries: [Provider: Entry]
  private var pending = [Provider: Task<Entry, Never>]()
  private let discover: @Sendable (Provider, ModelSetup.State?) -> Entry

  init(entries: [Provider: Entry] = [:],
       discover: @escaping @Sendable (Provider, ModelSetup.State?) -> Entry = { Entry.discover($0,$1) }) {
    self.entries = entries
    self.discover = discover
  }

  func warm() {
    for p in Provider.allCases { _ = start(p) }
  }

  func refresh(_ p: Provider, state: ModelSetup.State? = nil) {
    pending[p]?.cancel()
    pending[p] = nil
    entries[p] = nil
    _ = start(p, known: state)
  }

  func load(_ p: Provider) async -> Entry {
    if let task = start(p) { return await task.value }
    return entries[p]!
  }

  // Concurrent callers share a task, even when the sheet closes before discovery finishes.
  private func start(_ p: Provider, known: ModelSetup.State? = nil) -> Task<Entry, Never>? {
    if let task = pending[p] { return task }
    if entries[p] != nil { return nil }
    let task = Task { [discover] in
      let entry = await Task.detached(priority: .utility) { discover(p, known) }.value
      if !Task.isCancelled {
        entries[p] = entry
        pending[p] = nil
      }
      return entry
    }
    pending[p] = task
    return task
  }
}
