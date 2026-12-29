import Foundation

// Immutable Git content only. Callers overlay local drafts after each read.
// The key includes the checkout and content folders, even for the same remote.
actor RepositoryCache {
  private struct Key: Hashable { let site:Site; let sha:String }
  private struct Snapshot { let key:Key; let posts:[Post]; let embeds:EmbedCatalog; let bytes:Int }
  private var recent = [Snapshot]()
  private var pending = [Key: Task<Snapshot, Error>]()
  private var pressure: DispatchSourceMemoryPressure?

  func posts(_ site:Site) async throws -> [Post] {
    try await library(site).posts
  }
  func library(_ site:Site) async throws -> (posts:[Post], embeds:EmbedCatalog) {
    if site.offline { return ([], EmbedCatalog()) }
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
      return (hit.posts, hit.embeds)
    }
    if let work = pending[key] {
      let hit = try await work.value
      return (hit.posts, hit.embeds)
    }
    let task = Task.detached {
      var paths: [String] = []
      let posts = try git.posts(at:sha) { paths.append($0) }
      let embeds = EmbedCatalog.detect(paths: paths, posts: posts, folder: site.folders?.first ?? site.root)
      let bytes = posts.reduce(0) { $0 + $1.text.utf8.count + $1.body.utf8.count + $1.meta.utf8.count }
      return Snapshot(key:key,posts:posts,embeds:embeds,bytes:bytes)
    }
    pending[key] = task
    defer { pending[key] = nil }
    let result = try await task.value
    let bytes = result.bytes
    let budget = 16 * 1024 * 1024
    if !task.isCancelled, bytes <= budget {
      recent.removeAll { $0.key.site == site }
      recent.append(result)
      while recent.count > 2 || recent.reduce(0, { $0 + $1.bytes }) > budget { recent.removeFirst() }
    }
    return (result.posts, result.embeds)
  }
  func clear() {
    recent.removeAll()
    for job in pending.values { job.cancel() }
  }
}
