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

  func suggestion(_ history: [Revision], site: Site, style: HighlightStyle) -> String? {
    var sessions = [String: Set<UUID>]()
    for edit in EditExample.grouped(history, site: site) where edit.author == nil {
      guard let id = edit.session else { continue }
      for phrase in Self.cuts(edit) {
        sessions[phrase, default: []].insert(id)
      }
    }
    return sessions.keys.filter {
      sessions[$0]!.count >= TellHistory.threshold && style.customPhrases?.contains($0) != true
        && style.keptPhrases?.contains($0) != true && !defaults.bool(forKey: key($0))
    }.sorted {
      let a = sessions[$0]!.count, b = sessions[$1]!.count
      return a == b ? $0 < $1 : a > b
    }.first
  }

  private static let words = try! NSRegularExpression(pattern: #"[\p{L}\p{M}\d]+(?:['’-][\p{L}\p{M}]+)*"#)

  // A short, contiguous change with shared context is stronger evidence than
  // a paragraph disappearing during a restructure.
  static func cuts(_ edit: Revision) -> Set<String> {
    let old = Post(edit.path, edit.before).body
    let new = Post(edit.path, edit.after).body
    guard old != new, !new.isEmpty else { return [] }
    let a = old.components(separatedBy: "\n"), b = new.components(separatedBy: "\n")
    let changes: [(String, String)]
    if a.count == b.count {
      changes = Array(zip(a, b).filter { $0 != $1 }.prefix(9))
    } else {
      // A standalone sentence may have been removed with its line break.
      let start = zip(a, b).prefix(while: ==).count
      let end = zip(a.dropFirst(start).reversed(), b.dropFirst(start).reversed()).prefix(while: ==).count
      let removed = a.dropFirst(start).dropLast(end).filter { !$0.isEmpty }
      guard removed.count == 1, b.dropFirst(start).dropLast(end).allSatisfy({ $0.isEmpty }) else { return [] }
      changes = [(removed[0], "")]
    }
    guard (1...8).contains(changes.count) else { return [] }
    let normalized = VoiceCleanup.phrase(new)
    var candidates = Set<String>()
    func tokens(_ line: String) -> [String] {
      let text = line as NSString
      return words.matches(in: line, range: NSRange(location: 0, length: text.length))
        .map { VoiceCleanup.phrase(text.substring(with: $0.range)) }
    }
    for (before, after) in changes {
      guard before.utf8.count < 4096, after.utf8.count < 4096 else { continue }
      let x = tokens(before), y = tokens(after)
      let start = zip(x,y).prefix(while: ==).count
      let end = zip(x.dropFirst(start).reversed(), y.dropFirst(start).reversed()).prefix(while: ==).count
      let cut = x.dropFirst(start).dropLast(end)
      guard start + end > 0 || after.isEmpty, (2...6).contains(cut.count), y.count - start - end <= 6 else { continue }
      let phrase = cut.joined(separator: " ")
      guard phrase.count <= 120, !phrase.contains(where: { $0.isNumber }),
            !normalized.contains(phrase),
            VoiceCleanup.scan(phrase + ", we wrote.").isEmpty, VoiceCleanup.scan(phrase + " we wrote.").isEmpty, !VoiceCleanup.commonPhrases.contains(phrase) else { continue }
      candidates.insert(phrase)
    }
    guard !candidates.isEmpty else { return [] }
    // Reuse the editor's Markdown exclusions, including multi-line fences.
    let text = old as NSString
    let hits = VoiceCleanup.scan(old, custom: VoiceCleanup.customMatcher(candidates))
    return candidates.intersection(hits.map { VoiceCleanup.phrase(text.substring(with: $0.range)) })
  }
}
