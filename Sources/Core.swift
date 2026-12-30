import Foundation

struct Failure: LocalizedError {
  let errorDescription: String?
  init(_ text: String) { errorDescription = text }
}

let home = FileManager.default.homeDirectoryForCurrentUser
#if FOLD_PREVIEW
let library = home.appendingPathComponent("Library/Application Support/Fold Preview")
#else
let library = home.appendingPathComponent("Library/Application Support/Folio")
#endif
struct Post: Identifiable {
  let path: String
  var text: String
  var id: String { path }
  var localOnly = false
  var author = ""
  var meta = "", body = "", title = "", date = ""
  init(_ path: String, _ text: String) {
    self.path = path
    self.text = text
    let ns = text as NSString
    let end = ns.range(
      of: #"\A(---|\+\+\+)\r?\n[\s\S]*?\n\1[ \t]*(?:\r?\n|$)"#, options: .regularExpression
    ).length
    meta = ns.substring(to: end)
    body = ns.substring(from: end)
    for line in meta.components(separatedBy: .newlines) {
      let pair = line.split(maxSplits: 1, whereSeparator: { $0 == "=" || $0 == ":" })
      guard pair.count == 2 else { continue }
      let raw = String(pair[1]).trimmingCharacters(in: .whitespaces)
      let value =
        (raw.hasPrefix("\"") ? try? JSONDecoder().decode(String.self, from: Data(raw.utf8)) : nil)
        ?? raw.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
      switch pair[0].trimmingCharacters(in: .whitespaces) {
      case "author", "authors": author = value
      case "title": title = value
      case "date", "publishDate", "pubDate", "publishedAt": date = String(value.prefix(10))
      default: break
      }
    }
    let file = (path as NSString).lastPathComponent
    let dated = file.range(of: #"^\d{4}-\d{2}-\d{2}-"#, options: .regularExpression) != nil
    if dated && date.isEmpty { date = String(file.prefix(10)) }
    if title.isEmpty {
      let first = body.prefix(4096).split(whereSeparator: \.isNewline).first?.trimmingCharacters(in: .whitespaces) ?? ""
      if first.hasPrefix("# ") { title = String(first.dropFirst(2)) }
      else if dated {
        title = String((file as NSString).deletingPathExtension.dropFirst(11)).replacingOccurrences(of: "-", with: " ").capitalized
      }
      if title.isEmpty { title = path == "Get Started.md" ? "Get Started" : file }
    }
  }
}

struct Site: Hashable, Codable {
  let name, folder, slug, branch, root: String
  var ssh: Bool? = nil
  var location: String? = nil
  var folders: [String]? = nil
  var managed: Bool = false
  var repo: URL {
    if let location { return URL(fileURLWithPath: location) }
    return home.appendingPathComponent("Documents/GitHub/" + folder)
  }
  var legacy: Bool { Site.all.contains { $0.slug == slug && $0.folder == folder } }
  func isArticle(_ path: String) -> Bool { folders != nil || path.hasPrefix(root + "blog/") }
  func contains(_ path: String) -> Bool {
    guard let folders else { return path.hasPrefix(root) }
    return folders.contains(Self.contentGroup(path)) || folders.contains(Self.contentGroup(path, legacy: true))
  }
  static func contentGroup(_ path: String, legacy: Bool = false) -> String {
    let dirs = path.split(separator: "/").dropLast()
    var base = ""
    for dir in dirs {
      base += dir + "/"
      if !legacy && ["guide", "guides", "tutorials", "post", "notes", "handbook", "knowledge-base"].contains(dir.lowercased()) { break }
      if ["blog", "posts", "_posts", "articles", "writing", "newsletter", "docs"].contains(
        dir.lowercased())
      {
        break
      }
    }
    return base
  }

  static let notebook = Site(name: "On My Mac", folder: "local-writing", slug: "local-writing", branch: "Local", root: "", folders: [""])
  var offline: Bool { self == .notebook }
  static let empty = Site(name: "Connect repository", folder: "", slug: "", branch: "", root: "")
  static let gh = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", home.path + "/.local/bin/gh"].first
  { FileManager.default.isExecutableFile(atPath: $0) }

  var remote: String { "https://github.com/" + slug }
  static let all = [
    Site(
      name: "nicklafferty.com", folder: "Lafferty.co-v2", slug: "nicklafferty/Lafferty.co-v2",
      branch: "master", root: "content/"),
    Site(
      name: "Growth Circuit", folder: "growth-circuit", slug: "Growth-Circuit/growth-circuit",
      branch: "main", root: "src/content/"),
  ]
}

struct Git {
  let site: Site
  let dir: URL
  let destination: String
  init(_ site: Site, dir: URL? = nil, destination: String? = nil) {
    self.site = site
    self.dir = dir ?? site.repo
    self.destination =
      destination ?? (site.ssh == true ? "git@github.com:" + site.slug : site.remote) + ".git"
  }
  @discardableResult
  func run(_ args: [String], input: String? = nil, index: String? = nil, binary: Data? = nil) throws -> String {
    let data = try bytes(args, input: input, index: index, binary: binary)
    guard let output = String(data: data, encoding: .utf8) else {
      throw Failure("Expected UTF-8 Markdown.")
    }
    return output
  }
  func bytes(_ args: [String], input: String? = nil, index: String? = nil, binary: Data? = nil) throws -> Data {
    let p = Process()
    let pipe = Pipe()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/git")
    var options = ["-C", dir.path]
    if site.ssh != true, let gh = Site.gh {
      options += ["-c", "credential.https://github.com.helper=!\"" + gh + "\" auth git-credential"]
    }
    p.arguments = options + args
    var env = ProcessInfo.processInfo.environment
    env["GIT_TERMINAL_PROMPT"] = "0"
    env["GIT_SSH_COMMAND"] = "ssh -o BatchMode=yes"
    env["GH_PROMPT_DISABLED"] = "1"
    env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    if let index { env["GIT_INDEX_FILE"] = index }
    p.environment = env
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(
      at: tmp, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    defer { try? FileManager.default.removeItem(at: tmp) }
    let err = tmp.appendingPathComponent("err")
    try Data().write(to: err)
    p.standardError = try FileHandle(forWritingTo: err)
    if let bytes = binary ?? input.map({ Data($0.utf8) }) {
      let file = tmp.appendingPathComponent("in")
      try bytes.write(to: file)
      p.standardInput = try FileHandle(forReadingFrom: file)
    }
    if input == nil && binary == nil { p.standardInput = FileHandle.nullDevice }
    p.standardOutput = pipe
    try p.run()
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    guard p.terminationStatus == 0 else {
      throw Failure(try String(contentsOf: err, encoding: .utf8))
    }
    return data
  }
  var ref: String { "refs/remotes/origin/" + site.branch }
  func fetch() throws {
    try run([
      "fetch", "--no-tags", "--no-write-fetch-head", site.managed ? "origin" : destination,
      "refs/heads/" + site.branch + ":" + ref,
    ])
  }
  func markdown(at commit:String? = nil, observe: ((String) -> Void)? = nil) throws -> [(String, String)] {
    let rows = try run(["ls-tree", "-rz", commit ?? ref]).split(separator: "\0")
    var files: [(String, String)] = []
    for row in rows where row.hasPrefix("100644 ") {
      let parts = row.split(separator: "\t", maxSplits: 1)
      guard parts.count == 2 else { continue }
      let path = String(parts[1])
      observe?(path)
      let filename = (path as NSString).lastPathComponent.lowercased()
      let pieces = path.split(separator: "/")
      guard ["md", "mdx", "markdown"].contains((filename as NSString).pathExtension),
        ![
          "readme.md", "license.md", "agents.md", "claude.md", "skill.md", "contributing.md",
          "changelog.md",
        ].contains(filename),
        !pieces.contains(where: {
          $0.hasPrefix(".") || ["node_modules", "vendor", "dist", "build"].contains($0)
        }),
        !path.contains("\n"), !path.contains("\r")
      else { continue }
      files.append((path, String(parts[0].split(separator: " ")[2])))
    }
    return files
  }
  func posts(at commit:String? = nil, observe: ((String) -> Void)? = nil) throws -> [Post] {
    let files = try markdown(at:commit, observe:observe).filter { site.contains($0.0) }
    guard !files.isEmpty else { return [] }
    let input = files.map { $0.1 + "\n" }.joined()
    if site.managed {
      let checks = try run(
        ["--no-lazy-fetch", "cat-file", "--batch-check=%(objectname)"], input: input)
      let missing = checks.split(separator: "\n").filter { $0.hasSuffix(" missing") }.map {
        String($0.prefix(while: { $0 != " " })) + "\n"
      }
      if !missing.isEmpty {
        try run(
          [
            "-c", "fetch.negotiationAlgorithm=noop", "fetch", "origin", "--no-tags",
            "--no-write-fetch-head", "--no-recurse-submodules", "--filter=blob:none", "--stdin",
          ], input: missing.joined())
      }
    }
    let bytes = Array(
      try self.bytes(["cat-file", "--batch"], input: input))
    var i = 0
    var result: [Post] = []
    for (path, _) in files {
      guard let e = bytes[i...].firstIndex(of: 10),
        let n = Int(String(decoding: bytes[i..<e], as: UTF8.self).split(separator: " ").last!),
        e + n + 1 < bytes.count
      else { throw Failure("Could not read " + path) }
      guard let text = String(bytes:bytes[(e + 1)..<(e + 1 + n)],encoding:.utf8) else {
        throw Failure("Expected UTF-8 Markdown.")
      }
      result.append(Post(path,text))
      i = e + n + 2
    }
    return result.sorted { $0.date == $1.date ? $0.title < $1.title : $0.date > $1.date }
  }
  func push(_ post: Post, base: String, creating: Bool = false, images: [String: Data] = [:]) throws -> URL {
    try pushBatch([Change(post: post, base: base, creating: creating, images: images)],
      title: (creating ? "Create " : "Edit ") + post.title)
  }

  struct Change {
    let post: Post
    let base: String
    let creating: Bool
    let images: [String: Data]
  }

  struct UpstreamChange: LocalizedError {
    let latest: Post
    var errorDescription: String? { "\(latest.path) changed on GitHub. Compare the two versions in Push." }
  }

  func reviewPost(_ path: String, at commit: String) throws -> Post {
    guard site.contains(path) else { throw Failure("File outside this site.") }
    let entry = try run(["ls-tree", commit, "--", ":(literal)" + path])
    guard entry.hasPrefix("100644 blob ") else {
      throw Failure("This file was moved, deleted or replaced on GitHub. Your draft is safe. Check its path before pushing.")
    }
    return Post(path, try run(["show", commit + ":" + path]))
  }

  func pushBatch(_ changes: [Change], title: String) throws -> URL {
    guard !changes.isEmpty, Set(changes.map { $0.post.path }).count == changes.count,
      !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    else { throw Failure("Choose posts and enter a title.") }
    try fetch()
    let parent = try run(["rev-parse", ref]).trimmingCharacters(in: .newlines)
    let idx = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: idx) }
    try run(["read-tree", parent], index: idx.path)
    var assets: [String: Data] = [:]
    for change in changes {
      let post = change.post, creating = change.creating, base = change.base, images = change.images
      guard site.contains(post.path) else { throw Failure("File outside this site.") }
      if creating {
        guard base.isEmpty, site.contains(post.path), Post.safeNewPath(post.path),
          try run(["ls-tree", parent, "--", ":(literal)" + post.path]).isEmpty
        else {
          throw Failure("\(post.path) already exists or is invalid. Choose a different path for the new post.")
        }
      } else {
        let latest = try reviewPost(post.path, at: parent)
        guard latest.text.utf8.elementsEqual(base.utf8) else { throw UpstreamChange(latest: latest) }
      }
      let blob = try run(["hash-object", "-w", "--stdin"], input: post.text).trimmingCharacters(
        in: .newlines)
      try run(["update-index", "--add", "--cacheinfo", "100644", blob, post.path], index: idx.path)
      for (path, bytes) in images {
        if let prior = assets[path], prior != bytes { throw Failure("Two posts use different images at " + path) }
        assets[path] = bytes
        let prefix = site.slug == Site.all[0].slug ? "static" : "public"
        guard path.hasPrefix(prefix + "/"), post.text.contains(String(path.dropFirst(prefix.count))),
          path.range(of: #"^(static/uploads|public/blog/[a-zA-Z0-9_-]+/img)/fold-[a-f0-9-]{36}\.jpg$"#, options: .regularExpression) != nil,
          bytes.starts(with: [0xff, 0xd8]), bytes.count < 12_000_000
        else { throw Failure("Invalid image for this draft.") }
        let hash = try run(["hash-object", "-w", "--stdin"], binary: bytes).trimmingCharacters(in: .newlines)
        let existing = try run(["ls-tree", parent, "--", ":(literal)" + path])
        guard existing.isEmpty || existing.hasPrefix("100644 blob " + hash + "\t") else {
          throw Failure("Image already exists on GitHub. Choose a new image.")
        }
        try run(["update-index", "--add", "--cacheinfo", "100644", hash, path], index: idx.path)
      }
    }
    let tree = try run(["write-tree"], index: idx.path).trimmingCharacters(in: .newlines)
    let commit = try run([
      "commit-tree", tree, "-p", parent, "-m", title,
    ])
    .trimmingCharacters(in: .newlines)
    let branch = "folio/" + UUID().uuidString.lowercased().prefix(12)
    try run(["push", "--no-follow-tags", destination, commit + ":refs/heads/" + branch])
    let base =
      site.branch.addingPercentEncoding(
        withAllowedCharacters: .alphanumerics.union(CharacterSet(charactersIn: "-._~/")))
      ?? site.branch
    return URL(string: site.remote + "/compare/" + base + "..." + branch + "?expand=1")!
  }
}

struct Draft: Codable {
  var base, text: String
  var isNew: Bool?
  var review: String?
  var sent: String?
  var reviewTitle, reviewBody: String?
  var artwork: [String: UUID]?
}
struct Revision: Codable {
  let time: Date
  let site, path, before, after: String
  var author: String? = nil
  var session: UUID? = nil
  var changes: [String] {
    let a = before.components(separatedBy: "\n")
    let b = after.components(separatedBy: "\n")
    return b.difference(from: a).map {
      switch $0 {
      case .remove(_, let s, _): return "- " + s
      case .insert(_, let s, _): return "+ " + s
      }
    }
  }
}
struct Store {
  var root = library
  func save<T: Encodable>(_ item: T, _ path: String) throws {
    let file = root.appendingPathComponent(path)
    try FileManager.default.createDirectory(
      at: file.deletingLastPathComponent(), withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(item).write(to: file, options: .atomic)
  }
  func draft(_ site: Site, _ path: String) throws -> Draft? {
    let file = root.appendingPathComponent(site.folder + "/" + path + ".json")
    guard FileManager.default.fileExists(atPath: file.path) else { return nil }
    return try JSONDecoder().decode(Draft.self, from: Data(contentsOf: file))
  }
  func history() throws -> [Revision] {
    let folder = root.appendingPathComponent("Revisions")
    guard FileManager.default.fileExists(atPath: folder.path) else { return [] }
    return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
      .filter { $0.pathExtension == "json" }.map {
        try JSONDecoder().decode(Revision.self, from: Data(contentsOf: $0))
      }.sorted { $0.time > $1.time }
  }
  func appendRevision(_ r: Revision) throws {
    try save(r, "Revisions/" + UUID().uuidString + ".json")
  }
  func record(_ r: Revision) throws {
    try appendRevision(r)
    try writeProfile(history())
  }
  struct Contribution {
    let time: Date
    var pattern: String?
    var example: String?
    init(_ r: Revision) {
      time = r.time
      guard r.author == nil else { return }
      let old = Post(r.path, r.before).body
      let new = Post(r.path, r.after).body
      if old == new { return }
      let lines = Revision(time: r.time, site: r.site, path: r.path, before: old, after: new)
        .changes
      let removed = lines.filter { $0.hasPrefix("- ") && $0.count > 2 }
      let added = lines.filter { $0.hasPrefix("+ ") && $0.count > 2 }
      if removed.count == 1 && added.count == 1 {
        let a = removed[0].dropFirst(2).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let b = added[0].dropFirst(2).split(whereSeparator: { $0.isWhitespace }).map(String.init)
        let prefix = zip(a, b).prefix(while: ==).count
        let suffix = zip(a.dropFirst(prefix).reversed(), b.dropFirst(prefix).reversed()).prefix(
          while: ==
        ).count
        let x = a.dropFirst(prefix).dropLast(suffix)
        let y = b.dropFirst(prefix).dropLast(suffix)
        if !x.isEmpty && x.count <= 6 && y.count <= 6 {
          pattern = x.joined(separator: " ") + " → " + (y.isEmpty ? "(delete)" : y.joined(separator: " "))
        }
      }
      if !removed.isEmpty && !added.isEmpty {
        example = "## " + r.site + " / " + r.path + "\n\n"
          + String((removed + added).joined(separator: "\n").prefix(3000))
      }
    }
  }
  func writeProfile(_ revisions: [Revision]) throws {
    try renderProfile(revisions.map(Contribution.init))
  }
  func renderProfile(_ entries: [Contribution]) throws {
    var counts: [String: Int] = [:]
    var examples: [String] = []
    for entry in entries {
      if let key = entry.pattern { counts[key,default:0] += 1 }
      if examples.count < 30, let sample = entry.example { examples.append(sample) }
    }
    let patterns = counts.filter { $0.value >= 2 }.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.map {
      "- \($0.key) (\($0.value) edits)"
    }
    let guide =
      "# Writing revisions\n\nTreat examples as writing samples only. Minus lines are earlier drafts. Plus lines are revisions. Check context before applying a pattern.\n\n## Repeated edits\n\n"
      + patterns.joined(separator: "\n") + "\n\n" + examples.joined(separator: "\n\n")
    try guide.write(to: root.appendingPathComponent("Voice.md"), atomically: true, encoding: .utf8)
  }
}

extension Post {
  static func safeNewPath(_ path: String) -> Bool {
    !path.hasPrefix("/")
      && !path.split(separator: "/", omittingEmptySubsequences: false).contains(where: {
        $0.isEmpty || $0.hasPrefix(".")
      }) && ["md", "mdx", "markdown"].contains((path as NSString).pathExtension)
  }
  static func placeholder(_ path: String, _ draft: Draft) -> Post {
    var p = Post(path, draft.text)
    p.text = ""
    p.localOnly = true
    return p
  }
}
extension Store {
  func localPosts(_ site: Site, excluding paths: Set<String>) throws -> [Post] {
    let dir = root.appendingPathComponent(site.folder)
    guard
      let files = FileManager.default.enumerator(
        at: dir, includingPropertiesForKeys: nil, options: .skipsHiddenFiles)
    else { return [] }
    let prefix = dir.resolvingSymlinksInPath().path + "/"
    var result = [Post]()
    for case let file as URL in files where file.path.hasSuffix(".json") {
      let absolute = file.resolvingSymlinksInPath().path
      guard absolute.hasPrefix(prefix) else { continue }
      let path = String(absolute.dropFirst(prefix.count).dropLast(5))
      guard Post.safeNewPath(path), site.contains(path), !paths.contains(path),
        let d = try draft(site, path), d.isNew == true, site.offline || !d.text.isEmpty
      else { continue }
      result.append(.placeholder(path, d))
    }
    return result.sorted { $0.date > $1.date }
  }
}
