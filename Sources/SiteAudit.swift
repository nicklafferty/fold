import CryptoKit
import Foundation
import SQLite3

// A separate file per checkout and content selection. Never index on the typing path.
final class AuditDB {
  private var handle: OpaquePointer?
  static func key(_ string: String) -> String {
    SHA256.hash(data: Data(string.utf8)).map {
      String($0, radix: 16).count == 1 ? "0" + String($0, radix: 16) : String($0, radix: 16)
    }.joined()
  }
  static func folder(_ store: Store, _ site: Site) -> URL {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    let key = Self.key(String(decoding: try! encoder.encode(site), as: UTF8.self))
    return store.root.appendingPathComponent("Maintenance/" + key)
  }
  init(_ folder: URL) throws {
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    guard sqlite3_open(folder.appendingPathComponent("index-v1.sqlite").path, &handle) == SQLITE_OK
    else {
      throw Failure("Cannot open the local content index.")
    }
    sqlite3_busy_timeout(handle, 3000)
    try run(
      "CREATE TABLE IF NOT EXISTS pages(path TEXT PRIMARY KEY, fingerprint TEXT, details TEXT)")
    try run("CREATE VIRTUAL TABLE IF NOT EXISTS words USING fts5(path UNINDEXED, title, body)")
  }
  deinit { sqlite3_close(handle) }
  func run(_ sql: String, _ args: [String] = [], visit: ([String]) throws -> Void = { _ in }) throws
  {
    var stmt: OpaquePointer?
    defer { sqlite3_finalize(stmt) }
    func issue() -> Failure { Failure("Local index: " + String(cString: sqlite3_errmsg(handle))) }
    guard sqlite3_prepare_v2(handle, sql, -1, &stmt, nil) == SQLITE_OK else { throw issue() }
    for (n, value) in args.enumerated() {
      guard
        sqlite3_bind_text(
          stmt, Int32(n + 1), value, Int32(value.utf8.count),
          unsafeBitCast(-1, to: sqlite3_destructor_type.self)) == SQLITE_OK
      else { throw issue() }
    }
    while true {
      switch sqlite3_step(stmt) {
      case SQLITE_DONE: return
      case SQLITE_ROW:
        try visit(
          (0..<sqlite3_column_count(stmt)).map {
            sqlite3_column_text(stmt, $0).map { String(cString: $0) } ?? ""
          })
      default: throw issue()
      }
    }
  }
  func search(_ query: String) throws -> Set<String> {
    let words = LinkPlan.words(query).prefix(24)
    guard !words.isEmpty else { return [] }
    var paths = Set<String>()
    try run(
      "SELECT path FROM words WHERE words MATCH ?",
      [words.map { "\"" + $0 + "\"*" }.joined(separator: " AND ")]
    ) { paths.insert($0[0]) }
    return paths
  }
  func sync(_ posts: [Post], site: Site) throws -> ([PageFacts], Int) {
    try run("BEGIN IMMEDIATE")
    defer { try? run("ROLLBACK") }
    var last = [String: [String]]()
    try run("SELECT path,rowid,fingerprint,details FROM pages") { last[$0[0]] = $0 }
    var facts = [PageFacts]()
    var updates = 0
    let decoder = JSONDecoder()
    let encoder = JSONEncoder()
    for p in posts {
      try Task.checkCancellation()
      let hash = "claims3:" + Data(SHA256.hash(data: Data(p.text.utf8))).base64EncodedString()
      let old = last.removeValue(forKey: p.id)
      if let old, old[2] == hash,
        let item = try? decoder.decode(PageFacts.self, from: Data(old[3].utf8))
      {
        facts.append(item)
        continue
      }
      if let old { try run("DELETE FROM words WHERE rowid=?", [old[1]]) }
      let item = PageFacts(p, site)
      updates += 1
      facts.append(item)
      try run(
        "INSERT OR REPLACE INTO pages VALUES(?,?,?)",
        [p.id, hash, String(decoding: try encoder.encode(item), as: UTF8.self)])
      try run(
        "INSERT INTO words(rowid,path,title,body) VALUES(last_insert_rowid(),?,?,?)",
        [p.id, p.title, p.body])
    }
    for (path, row) in last {
      try run("DELETE FROM words WHERE rowid=?", [row[1]])
      try run("DELETE FROM pages WHERE path=?", [path])
    }
    try run("COMMIT")
    return (facts, updates)
  }
}

struct PageFacts: Codable {
  let route, topic, author, date, modified: String
  let count: Int
  let descriptionMissing, imageMissing: Bool
  let links, examples, terms: [String]
  static let link = try! NSRegularExpression(pattern: #"(?<!!)\[[^\]\n]*\]\(<?([^\s)>]+)"#)
  // A number alone says nothing about whether a statement is still current.
  static let claim = try! NSRegularExpression(
    pattern:
      #"(?i)\b(?:currently|latest|as of 20\d\d|(?:this|next) year|today(?=[, ]+[0-9])|now costs|pricing starts|(?:is|are|still) (?:100% )?free|(?:sign up|register|apply) by|offer ends|available until)\b|(?:\b(?:costs?|starts? at|priced at|discounted rate of|on sale for|only|plans? (?:is|are))\s+\$\d|\$\d[\d,.]*\s*(?:/|per |a )(?:mo(?:nth)?|yr|year|week|user|seat)s?\b|\d+%\s+off\b)"#
  )
  static let noise = try! NSRegularExpression(
    pattern: #"\{\{[^\n]*?\}\}|https?://\S+|\]\([^)\n]*\)|<[^>\n]+>"#)
  static let code = try! NSRegularExpression(pattern: #"(?ms)^`{3}.*?^`{3}|^~~~.*?^~~~|`[^`\n]*`"#)
  static func path(_ raw: String) -> String {
    let path = URLComponents(string: raw)?.path ?? raw
    return "/" + path.trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
  }
  init(_ p: Post, _ site: Site) {
    var fields = [String: String]()
    for line in p.meta.split(whereSeparator: \.isNewline) {
      let pair = line.split(maxSplits: 1, whereSeparator: { $0 == ":" || $0 == "=" })
      guard pair.count == 2 else { continue }
      let key = pair[0].trimmingCharacters(in: .whitespaces).lowercased()
      fields[key] = pair[1].trimmingCharacters(
        in: .whitespaces.union(CharacterSet(charactersIn: "\"'")))
    }
    func field(_ keys: [String]) -> String {
      for key in keys {
        if let value = fields[key.lowercased()], !value.isEmpty { return value }
      }
      return ""
    }
    route = Self.path(PostTitle.address(p, site: site)?.path ?? ArticleHit(p, site: site).route)
    topic = TopicIndex.topic(p, generic: !site.legacy)
    author = p.author
    date = p.date
    modified = String(
      field(["lastmod", "updatedDate", "updated", "modified", "dateModified"]).prefix(10))
    descriptionMissing = field(["description", "summary", "excerpt"]).isEmpty
    imageMissing =
      field(["image", "cover", "featuredImage", "heroImage", "thumbnail", "images"]).isEmpty
    count = p.body.split(whereSeparator: { $0.isWhitespace }).count
    let body = Self.code.stringByReplacingMatches(
      in: p.body, range: NSRange(location: 0, length: p.body.utf16.count), withTemplate: " ")
    let ns = body as NSString
    let range = NSRange(location: 0, length: ns.length)
    links = Self.link.matches(in: body, range: range).map { ns.substring(with: $0.range(at: 1)) }
    var lines = [String]()
    let prose = Self.noise.stringByReplacingMatches(in: body, range: range, withTemplate: " ")
    let source = prose as NSString
    Self.claim.enumerateMatches(in: prose, range: NSRange(location: 0, length: source.length)) {
      match, _, stop in
      guard let match else { return }
      let full = source.lineRange(for: match.range)
      let start = max(full.location, match.range.location - 100)
      let lead = source.substring(
        with: NSRange(location: start, length: match.range.location - start))
      if lead.range(
        of: #"(?i)\b(?:paid|earned|spent|made|cost me|was|were|in 20\d\d)\b[^.!?]*$"#,
        options: .regularExpression) != nil
      {
        return
      }
      let line = NSRange(location: start, length: min(240, NSMaxRange(full) - start))
      let snippet = String(
        source.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines).prefix(240))
      if lines.last != snippet { lines.append(snippet) }
      if lines.count == 8 { stop.pointee = true }
    }
    examples = lines
    let headings = body.split(whereSeparator: \.isNewline).filter { $0.hasPrefix("#") }.prefix(8)
      .joined(separator: " ")
    terms = Array(
      Set(
        LinkPlan.words(p.title + " " + headings).filter {
          $0.count > 2 && !LinkPlan.stop.contains($0)
        })
    ).sorted()
  }
}

enum HealthFlag: String, Codable, CaseIterable {
  case old = "Over a year old"
  case claims = "Check claims"
  case broken = "Unresolved links"
  case isolated = "No links in"
  case summary = "No description"
  case image = "No cover"
  case short = "Under 500 words"
  case scheduled = "Future dates"
  case similar = "Topic overlap"
}
struct SavedFilter: Codable, Identifiable, Hashable {
  var id = UUID()
  var name = ""
  var query = ""
  var flag: HealthFlag?
  var topic = "", author = "", folder = ""
  var age: Int?
}
struct SiteAudit {
  var posts: [Post]
  var facts: [PageFacts]
  var inbound, outbound: [Set<Int>]
  var missing: [[String]]
  var related: [[Int]]
  var flags: [Set<HealthFlag>]
  var ages: [Int]
  var counts = [HealthFlag: Int]()
  let today: String
  let updates: Int
  let folder: URL
  let site: Site
  static func load(_ site: Site, _ store: Store, _ posts: [Post], dirty: Set<String>) throws -> Self
  {
    let live = try posts.map { p -> Post in
      guard dirty.contains(p.id) || p.localOnly, let draft = try store.draft(site, p.id) else {
        return p
      }
      var current = Post(p.id, draft.text)
      current.localOnly = p.localOnly
      return current
    }
    return try Self(
      live, site: site, folder: AuditDB.folder(store, site), routes: SiteRoutes.discover(site.repo))
  }

  init(
    _ posts: [Post], site: Site, folder: URL, now: Date = Date(), routes: SiteRoutes = SiteRoutes()
  ) throws {
    self.site = site
    self.folder = folder
    self.posts = posts
    today = ModifiedDate.today(now)
    let (details, changed) = try AuditDB(folder).sync(posts, site: site)
    facts = details
    updates = changed
    let n = posts.count
    inbound = Array(repeating: [], count: n)
    outbound = inbound
    related = Array(repeating: [], count: n)
    missing = Array(repeating: [], count: n)
    flags = Array(repeating: [], count: n)
    ages = Array(repeating: 4, count: n)
    let dates = DateFormatter()
    dates.locale = Locale(identifier: "en_US_POSIX")
    dates.dateFormat = "yyyy-MM-dd"
    let calendar = Calendar.current
    var byRoute = [String: Int]()
    var byPath = [String: Int]()
    var buckets = [String: [Int]]()
    var days = [String: Int]()
    for (i, f) in details.enumerated() {
      byRoute[f.route] = byRoute[f.route] == nil ? i : -1
      byPath[posts[i].path] = i
      for word in f.terms where buckets[word, default: []].count < 81 {
        buckets[word, default: []].append(i)
      }
    }
    let host = site.personal ? "nicklafferty.com" : site.growth ? "growthcircuit.club" : ""
    for (i, f) in details.enumerated() {
      try Task.checkCancellation()
      for raw in f.links {
        guard !raw.hasPrefix("#"), !raw.hasPrefix("//"), let url = URLComponents(string: raw) else {
          continue
        }
        if let h = url.host {
          guard h.lowercased() == host else { continue }
        } else if url.scheme != nil {
          continue
        }
        let path = url.path
        if path.hasPrefix("/") {
          guard path != "/" else { continue }
          guard let resolved = routes.destination(path) else {
            missing[i].append(raw)
            continue
          }
          if let target = byRoute[resolved] {
            if target >= 0 { outbound[i].insert(target) }
          } else if !routes.matches(resolved) {
            missing[i].append(raw)
          }
        } else if path.hasSuffix(".md") || path.hasSuffix(".mdx") {
          let full = ((posts[i].id as NSString).deletingLastPathComponent as NSString)
            .appendingPathComponent(path)
          if let target = byPath[(full as NSString).standardizingPath] {
            outbound[i].insert(target)
          } else {
            missing[i].append(raw)
          }
        }
      }
      outbound[i].remove(i)
      for j in outbound[i] { inbound[j].insert(i) }
      // Common terms can't trigger an all-pairs scan.
      var hits = [Int: Int]()
      for term in f.terms {
        guard let group = buckets[term], group.count <= 80 else { continue }
        for j in group where j != i { hits[j, default: 0] += 1 }
      }
      related[i] = hits.filter {
        $0.value >= 2 && $0.value * 3 >= max(f.terms.count, details[$0.key].terms.count)
      }
      .sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(5).map(\.key)
    }
    for (i, f) in details.enumerated() {
      let stamp = max(f.modified, f.date)
      if let d = days[stamp] {
        ages[i] = d
      } else if let date = dates.date(from: stamp) {
        let diff = calendar.dateComponents([.day], from: date, to: now).day ?? 0
        ages[i] = diff < 0 ? 5 : diff < 180 ? 0 : diff < 365 ? 1 : diff < 730 ? 2 : 3
        days[stamp] = ages[i]
      }
      if ages[i] == 2 || ages[i] == 3 { flags[i].insert(.old) }
      if !f.examples.isEmpty { flags[i].insert(.claims) }
      if !missing[i].isEmpty { flags[i].insert(.broken) }
      if inbound[i].isEmpty { flags[i].insert(.isolated) }
      if f.descriptionMissing { flags[i].insert(.summary) }
      if f.imageMissing { flags[i].insert(.image) }
      if f.count < 500 { flags[i].insert(.short) }
      if f.date > today { flags[i].insert(.scheduled) }
      if !related[i].isEmpty { flags[i].insert(.similar) }
      for flag in flags[i] { counts[flag, default: 0] += 1 }
    }
  }
  func matching(_ filter: SavedFilter) -> [Int] {
    posts.indices.filter { i in
      let f = facts[i]
      return (filter.flag.map { flags[i].contains($0) } ?? true)
        && (filter.age == nil || ages[i] == filter.age)
        && (filter.topic.isEmpty || filter.topic == f.topic)
        && (filter.author.isEmpty || filter.author == f.author)
        && (filter.folder.isEmpty || posts[i].id.hasPrefix(filter.folder))
        && (filter.query.isEmpty || posts[i].text.localizedCaseInsensitiveContains(filter.query))
    }
  }
}

extension SiteAudit {
  // Match only unique, host-qualified URLs. Never attach another site's page by slug alone.
  func trafficIndex(_ report: SearchReport?) -> [String: Int] {
    guard let report else { return [:] }
    let fallback =
      report.property.hasPrefix("sc-domain:")
      ? String(report.property.dropFirst(10)) : URL(string: report.property)?.host
    var lookup = [String: Int]()
    for i in posts.indices {
      guard let host = PostTitle.address(posts[i], site: site)?.host ?? fallback else { continue }
      let key = host.lowercased() + facts[i].route
      lookup[key] = lookup[key] == nil ? i : -1
    }
    var index = [String: Int]()
    for page in report.pages {
      guard let url = URL(string: page.path), let host = url.host, url.query == nil,
        let row = lookup[host.lowercased() + PageFacts.path(page.path)], row >= 0
      else { continue }
      index[page.path] = row
    }
    return index
  }

  struct Impact {
    let score: Int
    let reason: String
    init(flags: Set<HealthFlag>, incoming: Int, page: SearchReport.Page?) {
      var cues = [(Int, String)]()
      if let page {
        if page.loss > 0 {
          cues.append((40 + min(40, Int(log2(Double(page.loss)) * 4)), "\(page.loss) fewer clicks"))
        }
        if page.lowCTR { cues.append((24, "Low CTR")) }
        if !page.queries.isEmpty { cues.append((12, "Ranks 4 to 10")) }
      }
      if flags.contains(.broken) { cues.append((22, "Unresolved links")) }
      if flags.contains(.claims) { cues.append((flags.contains(.old) ? 18 : 10, "Check claims")) }
      if flags.contains(.isolated) { cues.append((8, "No links in")) }
      if flags.contains(.summary) { cues.append((6, "No description")) }
      if flags.contains(.similar) { cues.append((5, "Topic overlap")) }
      if flags.contains(.old) { cues.append((4, "Over a year old")) }
      if flags.contains(.image) { cues.append((2, "No cover")) }
      if flags.contains(.short) { cues.append((1, "Short post")) }
      if !cues.isEmpty && incoming > 0 { cues.append((min(incoming, 15), "\(incoming) links in")) }
      score = flags.contains(.scheduled) ? 0 : cues.reduce(0) { $0 + $1.0 }
      reason = cues.sorted { $0.0 > $1.0 }.prefix(2).map { $0.1 }.joined(separator: " · ")
    }
  }
}
