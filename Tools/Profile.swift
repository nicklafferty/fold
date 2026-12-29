import SwiftUI

// Local, read-only workload. Never send text to a provider or log post content.
@main struct ProfileFold {
  static func bench(_ label: String, _ repeats: Int = 5, _ work: () throws -> Int) rethrows {
    var times = [Double]()
    var result = 0
    for _ in 0..<repeats {
      let start = DispatchTime.now().uptimeNanoseconds
      result = try work()
      times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6)
    }
    print(label, "median ms", String(format:"%.4f", times.sorted()[repeats/2]), "n", repeats, "result", result)
  }

  @MainActor static func main() async throws {
    setbuf(stdout, nil)
    let store = Store()
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false, attributes:[.posixPermissions:0o700])
    defer { try? FileManager.default.removeItem(at: folder) }
    let scratch = Store(root: folder)
    let history = try store.history()
    try bench("read history") { try store.history().count }
    try bench("rebuild voice profile") { try scratch.writeProfile(history); return history.count }
    try bench("voice profile at 10x history",3) {
      try scratch.writeProfile(Array(repeating: history,count:10).flatMap { $0 })
      return history.count*10
    }
    for site in Site.all {
      let git = Git(site)
      let posts = try git.posts()
      let articles = posts.filter { site.isArticle($0.path) && Preflight.published($0) }
      print(site.name, posts.count, "files", articles.count, "published", posts.reduce(0){$0+$1.text.utf8.count}, "source bytes")
      try await Task.detached {
      try bench("read repository") { try git.posts().count }
      try bench("check ref") { try git.run(["rev-parse","--verify",git.ref]).count }
      }.value
      try bench("local changes") { try store.libraryChanges(site, posts).dirty.count }
      bench("library rows") { posts.map { LibraryItem($0,site) }.count }
      bench("topic index") { TopicIndex(posts,site).isolated.count }
      guard let first = articles.first, let longest = articles.max(by: {$0.body.utf8.count < $1.body.utf8.count}) else { continue }
      let index = TopicIndex(posts,site)
      bench("link paths") { index.suggestions(first).count }
      let cache = RepositoryCache()
      let cold = try await cache.posts(site)
      precondition(cold.map(\.path) == posts.map(\.path))
      var hits = [Double]()
      for _ in 0..<5 {
        let start = Date()
        let hot = try await cache.posts(site)
        hits.append(Date().timeIntervalSince(start)*1000)
        precondition(hot.map(\.text) == posts.map(\.text))
      }
      print("cached repository median ms",hits.sorted()[2])
      let m = Model()
      m.site = site
      m.posts = posts
      for p in [first,longest] {
        m.selected = p
        m.draft = Draft(base:p.text,text:p.text)
        print("post bytes",p.text.utf8.count)
        bench("100 post reads") { (0..<100).reduce(0){ x,_ in x + m.post.body.utf8.count } }
        bench("100 stored post reads") { (0..<100).reduce(0){ x,_ in x + m.selected!.body.utf8.count } }
        bench("highlights") { Analysis(p.body).words }
        bench("diff") { RevisionDiff(before:p.body,after:p.body+"One more line.").additions }
        m.chat.request = "Rewrite this in my voice"
        m.chat.rewrite = true
        try bench("context") { try m.chat.build(.codex,m,m.settings).combined.utf8.count }
      }
      let preflight = Preflight(site:site,selected:[first],older:articles,enabled:[],port:nil)
      for kind in [PublishCheck.outgoing,.incoming] {
        try bench(kind.rawValue,3) { try preflight.linkOptions(first,older:articles,kind:kind,excluding:[]).count }
      }
      let queries = articles.prefix(10).map { ($0.id,Set(LinkPlan.words($0.title).filter(LinkPlan.substantial))) }
      func rank(_ sets:IncomingTerms?) -> [[String]] {
        queries.map { id, keys in
          var scored = [(String, Int)]()
          for (i, item) in articles.enumerated() where id != item.id {
            let count: Int
            if let sets { count = sets.hits(keys,at:i) }
            else { count = keys.intersection(LinkPlan.words(item.body)).count }
            if count >= 2 { scored.append((item.id,count)) }
          }
          return scored.sorted { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }.prefix(24).map { $0.0 }
        }
      }
      let before = DeciderStatus.footprint(getpid()) ?? 0
      let started = Date()
      let targets = Array(articles.prefix(10))
      let indexSets = try IncomingTerms(articles,targets:targets)
      print("index build ms",Date().timeIntervalSince(started)*1000,"footprint delta",Int(DeciderStatus.footprint(getpid()) ?? 0)-Int(before))
      let expected = rank(nil)
      precondition(expected == rank(indexSets))
      print("identical candidate order for",queries.count,"posts")
      bench("rank batch uncached",3) { rank(nil).flatMap { $0 }.count }
      try bench("rank batch build plus lookup",3) { rank(try IncomingTerms(articles, targets:targets)).flatMap { $0 }.count }
      func batch(_ index:IncomingTerms?) throws -> [String] {
        try targets.flatMap { p in
          try preflight.linkOptions(p,older:articles,kind:.incoming,excluding:[],index:index).map {
            $0.source.path + $0.replacement + String($0.range.location)
          }
        }
      }
      let a = try batch(nil), b = try batch(indexSets)
      precondition(a == b)
      try bench("incoming suggestions baseline",3) { try batch(nil).count }
      try bench("incoming suggestions indexed incl build",3) {
        try batch(IncomingTerms(articles,targets:targets)).count
      }
      bench("rank batch warm") { rank(indexSets).flatMap { $0 }.count }
    }
  }
}
