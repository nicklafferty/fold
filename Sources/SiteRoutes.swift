import Foundation

// Read route declarations only. Never run code from a checkout.
struct SiteRoutes {
  var pages: Set<String> = ["/"]
  var redirects = [String: String]()
  var dynamic = Set<[String]>()

  func destination(_ raw: String) -> String? {
    var path = PageFacts.path(raw)
    for _ in 0..<12 {
      guard let next = redirects[path] else { return path }
      path = next
    }
    return nil
  }

  func matches(_ path: String) -> Bool {
    if pages.contains(path) { return true }
    guard !dynamic.isEmpty else { return false }
    let parts = path.split(separator: "/").map(String.init)
    return dynamic.contains { pattern in
      pattern.count == parts.count && zip(pattern, parts).allSatisfy { $0 == "[]" || $0 == $1 }
    }
  }

  static func discover(_ root: URL) -> Self {
    var result = Self()
    let fm = FileManager.default
    let root = root.resolvingSymlinksInPath()
    func checked(_ name: String) -> URL? {
      let path = root.appendingPathComponent(name)
      guard fm.fileExists(atPath: path.path), path.resolvingSymlinksInPath().path == path.path
      else { return nil }
      return path
    }
    let hugo = ["config.toml", "hugo.toml", "hugo.yaml", "hugo.json", "config/_default/hugo.toml"]
      .contains { checked($0) != nil }
    for name in ["src/pages", "pages", "src/app", "app"] + (hugo ? ["content"] : []) {
      guard let base = checked(name),
        let files = fm.enumerator(
          at: base, includingPropertiesForKeys: [.isSymbolicLinkKey, .isRegularFileKey],
          options: [.skipsHiddenFiles, .skipsPackageDescendants])
      else { continue }
      for case let url as URL in files {
        if Task.isCancelled { return result }
        guard let info = try? url.resourceValues(forKeys: [.isSymbolicLinkKey, .isRegularFileKey]),
          info.isSymbolicLink != true, !["node_modules", "api"].contains(url.lastPathComponent)
        else {
          files.skipDescendants()
          continue
        }
        guard info.isRegularFile == true,
          ["astro", "md", "mdx", "js", "jsx", "ts", "tsx", "vue", "html"].contains(
            url.pathExtension)
        else { continue }
        var parts = Array(url.deletingPathExtension().pathComponents.suffix(files.level))
        if name == "content" && !["md", "html"].contains(url.pathExtension) { continue }
        if name.hasSuffix("app") {
          guard parts.popLast() == "page" else { continue }
          parts.removeAll { $0.hasPrefix("(") && $0.hasSuffix(")") }
        } else if parts.last == "index" || (name == "content" && parts.last == "_index") {
          parts.removeLast()
        }
        guard
          !parts.contains(where: { $0.hasPrefix("_") || $0.contains("...") || $0.hasPrefix("@") })
        else { continue }
        let route = PageFacts.path("/" + parts.joined(separator: "/"))
        if parts.contains(where: { $0.hasPrefix("[") && $0.hasSuffix("]") }) {
          // Only scoped, single-segment parameters. A root slug would hide every typo.
          if parts.count > 1, parts.first?.hasPrefix("[") == false {
            result.dynamic.insert(
              route.split(separator: "/").map { $0.hasPrefix("[") ? "[]" : String($0) })
          }
        } else {
          result.pages.insert(route)
        }
      }
    }
    func read(_ file: String) -> String? {
      guard let url = checked(file),
        let info = try? url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey]),
        info.isRegularFile == true, (info.fileSize ?? Int.max) < 2_000_000
      else { return nil }
      return try? String(contentsOf: url, encoding: .utf8)
    }
    func add(_ from: String, _ to: String) {
      guard from.hasPrefix("/"), to.hasPrefix("/"), !to.hasPrefix("//"), !from.contains("*"),
        !from.contains(":")
      else { return }
      let key = PageFacts.path(from)
      let target = PageFacts.path(to)
      if key != target { result.redirects[key] = target }
    }
    for name in ["public/_redirects", "static/_redirects", "_redirects"] {
      guard let rules = read(name) else { continue }
      for line in rules.split(whereSeparator: \.isNewline) {
        let fields = line.split(whereSeparator: \.isWhitespace)
        if fields.count == 2 || (fields.count > 2 && fields[2].hasPrefix("3")) {
          add(String(fields[0]), String(fields[1]))
        }
      }
    }
    for ext in ["mjs", "js", "ts"] {
      guard let source = read("astro.config." + ext),
        let start = source.range(of: #"(?m)^\s*redirects\s*:\s*\{"#, options: .regularExpression)
      else { continue }
      let block = String(source[start.upperBound...].prefix { $0 != ";" })
      let rule = try! NSRegularExpression(
        pattern:
          #"(?m)^\s*["'](/[^"']*)["']\s*:\s*(?:\{\s*(?:status:\s*30[1278],\s*)?destination:\s*)?["'](/[^"']*)["']"#
      )
      for hit in rule.matches(in: block, range: NSRange(block.startIndex..., in: block)) {
        add(
          (block as NSString).substring(with: hit.range(at: 1)),
          (block as NSString).substring(with: hit.range(at: 2)))
      }
    }
    return result
  }
}
