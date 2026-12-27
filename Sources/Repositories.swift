import Foundation

struct FolderOption: Identifiable {
  let id: String
  var paths: [String]
  var label: String { id.isEmpty ? "Repository root" : id }
  var score: Int {
    let parts = id.lowercased().split(separator: "/")
    if parts.contains(where: { ["blog", "posts", "_posts", "articles", "writing"].contains($0) }) {
      return 4
    }
    if parts.contains(where: { ["content", "pages", "newsletter", "docs"].contains($0) }) {
      return 3
    }
    return 1
  }
  static func detect(_ paths: [String]) -> [FolderOption] {
    let grouped = Dictionary(grouping: paths, by: Site.contentGroup)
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
    let origin: String
    if let local {
      origin = try Git(.empty, dir: local).run(["remote", "get-url", "origin"])
    } else {
      origin = raw
    }
    let id = try slug(origin)
    let known = sites.first { $0.slug.lowercased() == id.lowercased() }
    let folder =
      known?.folder ?? "github-" + id.lowercased().replacingOccurrences(of: "/", with: "+")
    let url = local ?? known?.repo ?? storage.appendingPathComponent("Repositories/" + folder)
    var site = Site(
      name: known?.name ?? id, folder: folder, slug: known?.slug ?? id, branch: "", root: "",
      location: url.path, managed: local == nil && (known?.managed ?? true))
    site.ssh = local == nil ? known?.ssh : origin.hasPrefix("git@") || origin.hasPrefix("ssh://")
    if site.managed {
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
        attributes: [.posixPermissions: 0o700])
    }
    let probe = Git(site, dir: site.managed ? url.deletingLastPathComponent() : url)
    let branch = try branch(probe)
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
