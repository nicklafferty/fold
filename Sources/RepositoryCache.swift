import Foundation

// Immutable Git content only. Callers overlay local drafts after each read.
// The key includes the checkout and content folders, even for the same remote.
actor RepositoryCache {
  private struct Key: Hashable { let site:Site; let sha:String }
  private struct Snapshot { let key:Key; let posts:[Post]; let bytes:Int }
  private var recent = [Snapshot]()
  private var pending = [Key: Task<[Post], Error>]()
  private var pressure: DispatchSourceMemoryPressure?

  func posts(_ site:Site) async throws -> [Post] {
    if site.offline { return [] }
    if pressure == nil {
      let pressure = DispatchSource.makeMemoryPressureSource(eventMask:[.warning,.critical],queue:.global(qos:.utility))
      pressure.setEventHandler { [weak self] in Task { await self?.clear() } }
      pressure.resume()
      self.pressure = pressure
    }
    let git = Git(site)
    let sha = try await Task.detached {
      try git.run(["rev-parse","--verify",git.ref]).trimmingCharacters(in:.whitespacesAndNewlines)
    }.value
    try Task.checkCancellation()
    let key = Key(site:site,sha:sha)
    if let i = recent.firstIndex(where: { $0.key == key }) {
      let hit = recent.remove(at:i)
      recent.append(hit)
      return hit.posts
    }
    if let work = pending[key] { return try await work.value }
    let task = Task.detached { try git.posts(at:sha) }
    pending[key] = task
    defer { pending[key] = nil }
    let result = try await task.value
    let bytes = result.reduce(0) { $0 + $1.text.utf8.count + $1.body.utf8.count + $1.meta.utf8.count }
    let budget = 16 * 1024 * 1024
    if !task.isCancelled, bytes <= budget {
      recent.removeAll { $0.key.site == site }
      recent.append(Snapshot(key:key,posts:result,bytes:bytes))
      while recent.count > 2 || recent.reduce(0, { $0 + $1.bytes }) > budget { recent.removeFirst() }
    }
    return result
  }
  func clear() {
    recent.removeAll()
    for job in pending.values { job.cancel() }
  }
}
