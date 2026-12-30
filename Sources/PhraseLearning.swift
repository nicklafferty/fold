import Foundation
import CryptoKit

struct PhraseLearning {
  let defaults: UserDefaults
  init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

  private func key(_ phrase: String) -> String {
    "fold.reviewedCut." + Data(SHA256.hash(data: Data(phrase.utf8))).base64EncodedString()
  }

  func dismiss(_ phrase: String) { defaults.set(true, forKey: key(phrase)) }

  // Bound both decoding and diff work. Never open the history on the typing path.
  static func recent(_ store: Store) throws -> [Revision] {
    let dir = store.root.appendingPathComponent("Revisions")
    guard FileManager.default.fileExists(atPath: dir.path) else { return [] }
    let keys: Set<URLResourceKey> = [.contentModificationDateKey, .fileSizeKey]
    let files = try FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys))
    let recent = files.compactMap { file -> (URL, Date)? in
      guard file.pathExtension == "json", let info = try? file.resourceValues(forKeys: keys),
            let size = info.fileSize, size <= 256_000, let date = info.contentModificationDate else { return nil }
      return (file, date)
    }.sorted { $0.1 > $1.1 }.prefix(150)
    let decoder = JSONDecoder()
    return recent.compactMap { try? decoder.decode(Revision.self, from: Data(contentsOf: $0.0)) }
      .sorted { $0.time > $1.time }
  }

  struct Example: Hashable {
    let site, path: String
    let direct: Bool
  }

  struct Pattern: Identifiable {
    let phrase: String
    let examples: [Example]
    var id: String { phrase }
    var count: Int { examples.count }
    var direct: Int { examples.filter(\.direct).count }
  }

  // Count once per editing session, even across multiple save points.
  func patterns(_ history: [Revision], sites: [Site], style: HighlightStyle, includeApproved: Bool = false) -> [Pattern] {
    var evidence = [String: [UUID: Example]]()
    for site in sites {
      for edit in EditExample.grouped(history, site: site).reversed() where edit.author == nil {
        guard let id = edit.session else { continue }
        if Task.isCancelled { return [] }
        for (phrase, direct) in Self.cuts(edit) {
          if evidence[phrase]?[id]?.direct == true { continue }
          evidence[phrase, default: [:]][id] = Example(site: edit.site, path: edit.path, direct: direct)
        }
      }
    }
    var found = [Pattern]()
    for (phrase, sessions) in evidence where sessions.count >= 2 {
      guard !VoiceCleanup.commonPhrases.contains(phrase),
            VoiceCleanup.scan(phrase + ", we wrote.").isEmpty,
            VoiceCleanup.scan(phrase + " we wrote.").isEmpty else { continue }
      let examples = sessions.values.sorted { ($0.site, $0.path) < ($1.site, $1.path) }
      found.append(Pattern(phrase: phrase, examples: examples))
    }
    // Prefer the complete phrase when all its shorter fragments came
    // from the very same deletions.
    let redundant = Set(found.flatMap { item -> [String] in
      let parts = item.phrase.split(separator: " ")
      guard parts.count > 1 else { return [] }
      return parts.indices.flatMap { start in
        (start..<parts.count).compactMap { end -> String? in
          let sub = parts[start...end].joined(separator: " ")
          guard sub != item.phrase, let short = evidence[sub], let long = evidence[item.phrase],
                short.keys == long.keys, !short.values.contains(where: \.direct) else { return nil }
          return sub
        }
      }
    })
    return found.filter {
      if style.keptPhrases?.contains($0.phrase) == true { return false }
      if style.customPhrases?.contains($0.phrase) == true { return includeApproved }
      return !redundant.contains($0.phrase) && !defaults.bool(forKey: key($0.phrase))
    }.sorted {
      if $0.count != $1.count { return $0.count > $1.count }
      if $0.direct != $1.direct { return $0.direct > $1.direct }
      return $0.phrase < $1.phrase
    }
  }

  static func scan(store: Store, sites: [Site], current: Revision?, style: HighlightStyle) async throws -> [Pattern] {
    let job = Task.detached(priority: .utility) {
      var history = try recent(store)
      if let current, current.before != current.after { history.insert(current, at: 0) }
      return PhraseLearning().patterns(history, sites: sites, style: style)
    }
    return try await withTaskCancellationHandler { try await job.value } onCancel: { job.cancel() }
  }

  private static let words = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\d]+(?:['’-][\p{L}\p{M}]+)*"#)
  private static let common = Set("a an and are as at be been but by can do for from had has have he her here him his how i if in into is it its me my of on or our she so than that the their them then there these they this those to was we were what when where which who will with would you your".split(separator: " ").map(String.init))

  // Skip matching lines (including moves) before diffing words. Retain source
  // ranges to avoid joining text across punctuation, links or paragraph breaks.
  private struct Token {
    let value: String
    let range: NSRange
  }
  private static func tokens(_ body: String, excluding lines: [String:Int]) -> [Token] {
    var remaining = lines
    var result = [Token]()
    let text = body as NSString
    var offset = 0
    for line in body.components(separatedBy: "\n") {
      let length = line.utf16.count
      defer { offset += length + 1 }
      if remaining[line, default: 0] > 0 { remaining[line]! -= 1; continue }
      for match in words.matches(in: body, range: NSRange(location: offset, length: length)) {
        result.append(Token(value: VoiceCleanup.phrase(text.substring(with: match.range)), range: match.range))
      }
    }
    return result
  }

  // A direct cut is the full word sequence removed between two unchanged
  // anchors. Record weaker evidence separately for words inside larger cuts.
  static func cuts(_ edit: Revision) -> [String:Bool] {
    let old = Post(edit.path, edit.before).body
    let new = Post(edit.path, edit.after).body
    guard old != new, !new.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return [:] }
    func counts(_ text: String) -> [String:Int] {
      Dictionary(text.components(separatedBy: "\n").map { ($0,1) }, uniquingKeysWith: +)
    }
    let a = tokens(old, excluding: counts(new)), b = tokens(new, excluding: counts(old))
    guard !a.isEmpty, a.count + b.count <= 4000 else { return [:] }
    let x = a.map(\.value), y = b.map(\.value)
    let diff = y.difference(from: x)
    var removed = IndexSet()
    for case .remove(let index, _, _) in diff { removed.insert(index) }
    guard !removed.isEmpty else { return [:] }
    let text = old as NSString
    let protected = VoiceCleanup.protectedRanges(old)
    let skip = protected + VoiceCleanup.scan(old, excluding: protected).map(\.range)
    let remaining = " " + y.joined(separator: " ") + " "
    var result = [String:Bool]()
    for run in removed.rangeView where run.count <= 48 {
      for i in run {
        for j in i..<min(i + 6, run.upperBound) {
          let range = NSUnionRange(a[i].range, a[j].range)
          guard range.length <= 120, !skip.contains(where: { NSIntersectionRange(range,$0).length > 0 }) else { break }
          let phrase = x[i...j].joined(separator: " ")
          guard !x[j].contains(where: { $0.isNumber }), VoiceCleanup.phrase(text.substring(with: range)) == phrase else { break }
          let direct = i == run.lowerBound && j + 1 == run.upperBound
          if i == j {
            guard phrase.count >= 3, !common.contains(phrase),
                  direct || phrase.hasSuffix("ly") || phrase == "just" else { continue }
          } else if !direct && (common.contains(x[j]) || (j == i + 1 && common.contains(x[i]))) {
            continue
          }
          guard !remaining.contains(" " + phrase + " ") else { continue }
          result[phrase] = direct || result[phrase] == true
        }
      }
    }
    return result
  }
}
