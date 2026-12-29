import Foundation

struct FolderOption: Identifiable {
  let id: String
  var paths: [String]
  var label: String { id.isEmpty ? "Repository root" : id }
  var score: Int {
    let parts = id.lowercased().split(separator: "/")
    if parts.contains(where: { ["blog", "post", "posts", "_posts", "articles", "writing"].contains($0) }) {
      return 4
    }
    if parts.contains(where: { ["content", "pages", "newsletter", "docs", "guide", "guides", "tutorials", "notes", "handbook", "knowledge-base"].contains($0) }) {
      return 3
    }
    return 1
  }
  static func detect(_ paths: [String]) -> [FolderOption] {
    let grouped = Dictionary(grouping: paths) { Site.contentGroup($0) }
    return grouped.map { FolderOption(id: $0.key, paths: $0.value) }.sorted {
      if $0.score != $1.score { return $0.score > $1.score }
      if $0.paths.count != $1.paths.count { return $0.paths.count > $1.paths.count }
      return $0.id < $1.id
    }
  }
}

struct RepositoryList {
  var defaults = UserDefaults.standard
  let key = "folio.connected.v1"
  func read() -> [Site] {
    if let data = defaults.data(forKey: key),
      let list = try? JSONDecoder().decode([Site].self, from: data)
    {
      return list
    }
    return Site.all.filter { s in
      guard FileManager.default.fileExists(atPath: s.repo.appendingPathComponent(".git").path),
        let remote = try? Git(s).run(["remote", "get-url", "origin"])
      else { return false }
      return (try? Connect.slug(remote).lowercased()) == s.slug.lowercased()
    }
  }
  func save(_ sites: [Site]) throws {
    defaults.set(try JSONEncoder().encode(sites), forKey: key)
  }
}

enum Connect {
  static func slug(_ raw: String) throws -> String {
    var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    for prefix in [
      "https://github.com/", "git@github.com:", "ssh://git@github.com/", "github.com/",
    ] where text.hasPrefix(prefix) {
      text.removeFirst(prefix.count)
      break
    }
    if text.hasSuffix("/") { text.removeLast() }
    if text.hasSuffix(".git") { text.removeLast(4) }
    guard
      text.range(
        of: #"^[A-Za-z0-9][A-Za-z0-9-]{0,38}/[A-Za-z0-9_.-]{1,100}$"#, options: .regularExpression)
        != nil, ![".", ".."].contains(String(text.split(separator: "/").last ?? ""))
    else {
      throw Failure(
        "Enter a GitHub URL or owner/repository. Leave out branch names and credentials.")
    }
    return text
  }
  // Only normalize pasted browser links. Keep Git remote validation strict.
  static func pastedSlug(_ raw: String) throws -> String {
    let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if let parts = URLComponents(string: value), parts.scheme?.lowercased() == "https",
       parts.host?.lowercased() == "github.com", parts.user == nil, parts.password == nil, parts.port == nil {
      let path = parts.percentEncodedPath.split(separator: "/")
      if path.count == 2 || (path.count >= 4 && ["tree", "blob"].contains(String(path[2]))) {
        return try slug(path.prefix(2).joined(separator: "/"))
      }
    }
    return try slug(value)
  }

  struct FolderChoices: Error {
    let folders: [URL]
  }

  static func checkout(_ folder: URL) throws -> (root: URL, origin: String) {
    let manager = FileManager.default
    guard manager.isReadableFile(atPath: folder.path) else {
      throw Failure("Fold can’t read this folder. Choose a folder you have permission to open.")
    }
    let path: String
    do {
      path = try Git(.empty, dir: folder).run(["rev-parse", "--show-toplevel"])
        .trimmingCharacters(in: .newlines)
    } catch {
      let message = error.localizedDescription.lowercased()
      if message.contains("xcode-select") || message.contains("developer tools") {
        throw Failure("Install Apple’s Command Line Tools to open a GitHub project.")
      }
      guard message.contains("not a git repository") else {
        throw Failure("Fold couldn’t read this project. Try its GitHub URL instead.")
      }
      let children = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)) ?? []
      let projects = children.filter { child in
        guard let values = try? child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]),
              values.isDirectory == true, values.isSymbolicLink != true else { return false }
        return manager.fileExists(atPath: child.appendingPathComponent(".git").path)
      }.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
      if !projects.isEmpty { throw FolderChoices(folders: projects) }
      throw Failure("This folder isn’t a Git project. Choose a folder you cloned from GitHub or paste its GitHub URL.")
    }
    let root = URL(fileURLWithPath: path, isDirectory: true)
    guard let origin = try? Git(.empty, dir: root).run(["remote", "get-url", "origin"]) else {
      throw Failure("This project has no GitHub connection. Paste its GitHub URL or choose another folder.")
    }
    guard (try? slug(origin)) != nil else {
      throw Failure("Fold needs a GitHub repository. Choose a project hosted on github.com or paste its URL.")
    }
    return (root, origin)
  }

  static func branch(_ git: Git) throws -> String {
    let output = try git.run(["ls-remote", "--symref", git.destination, "HEAD"])
    guard
      let row = output.components(separatedBy: "\n").first(where: {
        $0.hasPrefix("ref: refs/heads/")
      }), let tab = row.firstIndex(of: "\t")
    else {
      throw Failure("No default branch found. Check that the repository contains committed files.")
    }
    return String(row[..<tab].dropFirst("ref: refs/heads/".count))
  }
  static func inspect(_ raw: String, local: URL? = nil, sites: [Site], storage: URL = library)
    throws -> (Site, [FolderOption])
  {
    let checkout = try local.map { try Self.checkout($0) }
    let origin = checkout?.origin ?? raw
    let id = try local == nil ? pastedSlug(raw) : slug(origin)
    let known = sites.first { $0.slug.lowercased() == id.lowercased() }
    let folder =
      known?.folder ?? "github-" + id.lowercased().replacingOccurrences(of: "/", with: "+")
    let url = checkout?.root ?? known?.repo ?? storage.appendingPathComponent("Repositories/" + folder)
    var site = Site(
      name: known?.name ?? id, folder: folder, slug: known?.slug ?? id, branch: "", root: "",
      location: url.path, managed: local == nil && (known?.managed ?? true))
    site.ssh = local == nil ? known?.ssh : origin.hasPrefix("git@") || origin.hasPrefix("ssh://")
    if site.managed {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
    }
    guard FileManager.default.isExecutableFile(atPath: "/usr/bin/git") else {
      throw Failure("Install Git on this Mac, then try again.")
    }
    let probe = Git(site, dir: site.managed ? url.deletingLastPathComponent() : url)
    let branch: String
    do { branch = try Self.branch(probe) }
    catch {
      let message = error.localizedDescription.lowercased()
      if ["authentication failed", "repository not found", "could not read username", "permission denied"].contains(where: message.contains) {
        throw Failure("Can’t access " + id + ". Check the name or sign in with GitHub CLI for private access.")
      }
      if message.contains("xcode-select") || message.contains("developer tools") {
        throw Failure("Git needs Apple’s Command Line Tools. Run xcode-select --install in Terminal, then try again.")
      }
      throw error
    }
    site = Site(
      name: site.name, folder: folder, slug: site.slug, branch: branch, root: "", ssh: site.ssh,
      location: url.path, managed: site.managed)
    let git = Git(site)
    if site.managed
      && !FileManager.default.fileExists(atPath: url.appendingPathComponent(".git").path)
    {
      try probe.run([
        "clone", "--depth=1", "--filter=blob:none", "--single-branch", "--no-checkout", "--no-tags",
        probe.destination, url.path,
      ])
    } else {
      let actual = try slug(git.run(["remote", "get-url", "origin"]))
      guard actual.lowercased() == id.lowercased() else {
        throw Failure("This folder points to another repository. Choose a different checkout.")
      }
      try git.fetch()
    }
    let options = FolderOption.detect(try git.markdown().map { $0.0 })
    guard !options.isEmpty else {
      throw Failure(
        "No Markdown, MDX or .markdown content was found on " + branch + ". Try another repository."
      )
    }
    return (site, options)
  }
}

enum VoiceAnalysis {
  static func suggested(_ posts: [Post]) -> Set<String> {
    let candidates = posts.lazy.filter { p in
      p.body.utf8.count >= 600 && !p.path.lowercased().contains("draft")
        && !p.path.contains("_index.")
        && p.meta.range(of: #"(?im)^draft\s*[:=]\s*true"#, options: .regularExpression) == nil
    }
    return Set(candidates.prefix(12).map(\.path))
  }
  static func describe(_ posts: [Post]) throws -> String {
    var lengths = [Int]()
    var paragraphs = [Int]()
    var questions = 0
    var first = 0
    var reader = 0
    var numbers = 0
    var headings = 0
    var words = 0
    for post in posts {
      let prose = post.body.replacingOccurrences(
        of:
          #"(?ms)^\s*```.*?^`{3}[^\n]*|^\s*~~~.*?^~~~[^\n]*|^\s*>[^\n]*|!\[[^\]]*\]\([^)]*\)|\]\([^)]*\)|<[^>]*>|`[^`]*`|https?://\S+"#,
        with: " ", options: .regularExpression)
      var count = 0
      for line in prose.components(separatedBy: .newlines) {
        if line.hasPrefix("#") { headings += 1 }
        if line.hasPrefix("#") || line.trimmingCharacters(in: .whitespaces).isEmpty {
          if count > 0 {
            paragraphs.append(count)
            count = 0
          }
          continue
        }
        for part in line.replacingOccurrences(
          of: #"([.!?]+)\s+"#, with: "$1\n", options: .regularExpression
        ).split(separator: "\n") {
          let tokens = part.lowercased().split { !$0.isLetter && !$0.isNumber }
          if tokens.isEmpty { continue }
          if part.last == "?" { questions += 1 }
          if tokens.contains(where: { ["i", "we", "my", "our", "me", "us"].contains($0) }) {
            first += 1
          }
          if tokens.contains("you") || tokens.contains("your") { reader += 1 }
          if part.contains(where: { $0.isNumber }) { numbers += 1 }
          lengths.append(tokens.count)
          words += tokens.count
          count += tokens.count
        }
      }
      if count > 0 { paragraphs.append(count) }
    }
    guard lengths.count >= 3, words >= 50 else {
      throw Failure("Pick a few longer pieces with at least 50 words of prose in total.")
    }
    func pct(_ n: Int) -> Int { Int((100.0 * Double(n) / Double(lengths.count)).rounded()) }
    return """
      Follow the rhythm of these \(posts.count) writing samples (\(words.formatted()) words). Typical sentence length is \(lengths.sorted()[lengths.count/2]) words. About \(pct(lengths.filter{$0<=6}.count))% of sentences are six words or shorter. Paragraphs typically run \(paragraphs.sorted()[paragraphs.count/2]) words.

      In these samples, \(pct(first))% of sentences use first person, \(pct(reader))% address the reader directly, \(pct(questions))% ask a question and \(pct(numbers))% include a number. The samples have \(headings) Markdown headings. Treat these patterns as cues, never quotas. Keep the draft’s facts and point of view.
      """
  }
}

enum SiteFramework {
  static func detect(_ paths: [String], near folder: String) -> String? {
    project(paths, near: folder)?.name
  }
  static func project(_ paths: [String], near folder: String) -> (name: String, root: String)? {
    let files = Set(paths)
    var root = folder
    while true {
      func has(_ file: String) -> Bool { files.contains(root + file) }
      func config(_ name: String) -> Bool {
        ["js","mjs","cjs","ts","mts"].contains { has(name + ".config." + $0) }
      }
      if config("astro") { return ("Astro", root) }
      if config("next") { return ("Next.js", root) }
      if config("nuxt") { return ("Nuxt", root) }
      if config("svelte") { return ("SvelteKit", root) }
      if config("docusaurus") { return ("Docusaurus", root) }
      if config("eleventy") || has(".eleventy.js") { return ("Eleventy", root) }
      if has("gatsby-config.js") || has("gatsby-config.ts") { return ("Gatsby", root) }
      if has("mkdocs.yml") || has("mkdocs.yaml") { return ("MkDocs", root) }
      if config(".vitepress/config") || has(".vitepress/config.ts") || has(".vitepress/config.js") { return ("VitePress", root) }
      if has("_config.yml") && paths.contains(where: { $0.hasPrefix(root + "_posts/") }) { return ("Jekyll", root) }
      if ["toml","yaml","yml","json"].contains(where: { has("hugo." + $0) || has("config/_default/hugo." + $0) }) ||
          (has("config.toml") && paths.contains(where: { $0.hasPrefix(root + "layouts/") })) { return ("Hugo", root) }
      if root.isEmpty { return nil }
      let parent = root.split(separator: "/").dropLast().joined(separator: "/")
      root = parent.isEmpty ? "" : parent + "/"
    }
  }
}
