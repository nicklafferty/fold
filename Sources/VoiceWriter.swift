import Foundation

// Revision files are immutable and UUID-named. Keep only their small derived
// contributions on the serial queue, never a second copy of the draft history.
final class VoiceWriter: @unchecked Sendable {
  private let queue = DispatchQueue(label:"fold.voice",qos:.utility)
  private var cache = [URL:Store.Contribution]()
  private let lock = NSLock()
  private var generation = 0

  func schedule(_ store:Store, failure:@escaping @MainActor @Sendable (String)->Void) {
    let ticket = lock.withLock { generation += 1; return generation }
    queue.async { [self] in
      guard lock.withLock({ generation == ticket }) else { return }
      do {
        let directory = store.root.appendingPathComponent("Revisions")
        let files = try FileManager.default.contentsOfDirectory(at:directory,includingPropertiesForKeys:nil)
          .filter { $0.pathExtension == "json" }
        var next = [URL:Store.Contribution]()
        let decoder = JSONDecoder()
        for url in files {
          if let existing = cache[url] { next[url] = existing }
          else {
            let revision = try decoder.decode(Revision.self,from:Data(contentsOf:url))
            next[url] = Store.Contribution(revision)
          }
        }
        cache = next
        guard lock.withLock({ generation == ticket }) else { return }
        try store.renderProfile(files.compactMap { next[$0] }.sorted { $0.time > $1.time })
      } catch {
        let message = "Revision saved. Voice profile update failed. " + error.localizedDescription
        DispatchQueue.main.async { failure(message) }
      }
    }
  }
  func flush() { queue.sync {} }
}
