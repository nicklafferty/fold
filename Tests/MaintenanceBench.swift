import Foundation

@main struct MaintenanceBench {
  @MainActor static func main() async throws {
    let store = Store(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: store.root) }
    let site = Site.all[0]
    for n in [100, 1000, 10000] {
      let folder = AuditDB.folder(store, site).appendingPathComponent(String(n))
      let posts = (0..<n).map { i in
        Post(
          "content/blog/page-\(i).md",
          """
          ---
          title: Marketing performance report \(i)
          date: 2023-05-01
          category: Group \(i % 10)
          ---
          Today 12% of readers use the [previous report](/blog/page-\(max(0,i-1))/).
          \(i % 50 == 0 ? "campaign" : "organic")
          """
            + String(
              repeating: " These results show the distribution of traffic across our library.",
              count: 45))
      }
      let t = Date()
      let audit = try SiteAudit(posts, site: site, folder: folder)
      let u = Date()
      let cached = try SiteAudit(posts, site: site, folder: folder)
      let v = Date()
      precondition(
        audit.counts == cached.counts && cached.updates == 0 && cached.missing.allSatisfy(\.isEmpty)
      )
      var samples = [Double]()
      let db = try AuditDB(folder)
      for _ in 0..<50 {
        let start = Date()
        let ids = try db.search("campaign")
        precondition(ids.count == n / 50)
        samples.append(-start.timeIntervalSinceNow * 1000)
      }
      // Include the actual debounce, database open, row filtering and main actor delivery.
      let state = MaintenanceState()
      state.audit = cached
      var delivered = [Double]()
      for step in 0..<20 {
        let start = Date()
        state.find = SiteFind(query: step % 2 == 0 ? "campaign" : "campa", mode: .words)
        state.updateRows()
        await state.searchTask?.value
        precondition(state.shown.count == n / 50)
        delivered.append(-start.timeIntervalSinceNow * 1000)
      }
      let size = try FileManager.default.contentsOfDirectory(
        at: folder, includingPropertiesForKeys: nil
      ).reduce(0) {
        $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
      }
      print(
        n, "posts, changed", audit.updates, "index ms", Int(u.timeIntervalSince(t) * 1000),
        "warm ms", Int(v.timeIntervalSince(u) * 1000), "search p50/p95 ms", samples.sorted()[24],
        samples.sorted()[47], "results ready p50/p95 ms", delivered.sorted()[9],
        delivered.sorted()[18], "disk bytes", size)
      fflush(stdout)
    }
  }
}
