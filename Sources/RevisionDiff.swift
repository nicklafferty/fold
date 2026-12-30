import Foundation

struct RevisionDiff {
  struct Line {
    let old, new: Int?
    let text: String
    var changed: Bool { old == nil || new == nil }
  }
  struct Block {
    let range: Range<Int>
    let old, new: String
    let oldTokens, newTokens: [Token]
    struct Token {
      let text: String
      let changed: Bool
    }
    init(_ range: Range<Int>, _ lines: [Line]) {
      self.range = range
      let old = lines[range].filter { $0.old != nil }.map(\.text).joined(separator: "\n")
      let new = lines[range].filter { $0.new != nil }.map(\.text).joined(separator: "\n")
      self.old = old
      self.new = new
      // Bound token work on wholesale rewrites and pasted files.
      guard !old.isEmpty, !new.isEmpty, old.utf8.count + new.utf8.count < 16000 else {
        oldTokens = [Token(text: old, changed: true)]
        newTokens = [Token(text: new, changed: true)]
        return
      }
      func tokens(_ text: String) -> [String] {
        text.matches(of: #/[\p{L}\p{N}\p{M}_]+|\s+|./#).map { String($0.output) }
      }
      let a = tokens(old), b = tokens(new)
      var removed = Set<Int>(), added = Set<Int>()
      if a.count + b.count < 2200 {
        for change in b.difference(from: a) {
          switch change {
          case .remove(let i, _, _): removed.insert(i)
          case .insert(let i, _, _): added.insert(i)
          }
        }
      } else {
        removed = Set(a.indices)
        added = Set(b.indices)
      }
      oldTokens = a.indices.map { Token(text: a[$0], changed: removed.contains($0)) }
      newTokens = b.indices.map { Token(text: b[$0], changed: added.contains($0)) }
    }
  }
  struct Pair {
    let left, right: Line?
  }

  // Align each replacement independently so extra lines never shift later context.
  func pairs(in range: Range<Int>) -> [Pair] {
    var result = [Pair]()
    var i = range.lowerBound
    while i < range.upperBound {
      if !lines[i].changed {
        result.append(Pair(left: lines[i], right: lines[i]))
        i += 1
        continue
      }
      let start = i
      while i < range.upperBound && lines[i].changed { i += 1 }
      let old = lines[start..<i].filter { $0.old != nil }
      let new = lines[start..<i].filter { $0.new != nil }
      for n in 0..<max(old.count, new.count) {
        result.append(Pair(left: n < old.count ? old[n] : nil, right: n < new.count ? new[n] : nil))
      }
    }
    return result
  }

  let lines: [Line]
  let blocks: [Block]
  let hunks: [Range<Int>]
  let additions, deletions: Int

  init(before: String, after: String) {
    let a = before.isEmpty ? [] : before.components(separatedBy: "\n")
    let b = after.isEmpty ? [] : after.components(separatedBy: "\n")
    var removed = Set<Int>(), added = Set<Int>()
    for change in b.difference(from: a) {
      switch change {
      case .remove(let i, _, _): removed.insert(i)
      case .insert(let i, _, _): added.insert(i)
      }
    }
    additions = added.count
    deletions = removed.count
    var rows = [Line](), edits = [Block](), groups = [Range<Int>]()
    var i = 0, j = 0
    while i < a.count || j < b.count {
      let start = rows.count
      while removed.contains(i) {
        rows.append(Line(old: i + 1, new: nil, text: a[i]))
        i += 1
      }
      while added.contains(j) {
        rows.append(Line(old: nil, new: j + 1, text: b[j]))
        j += 1
      }
      if rows.count > start {
        edits.append(Block(start..<rows.count, rows))
      } else {
        rows.append(Line(old: i + 1, new: j + 1, text: a[i]))
        i += 1
        j += 1
      }
    }
    for edit in edits {
      var start = max(0, edit.range.lowerBound - 3)
      let end = min(rows.count, edit.range.upperBound + 3)
      if let last = groups.last, last.upperBound >= start {
        start = groups.removeLast().lowerBound
      }
      groups.append(start..<end)
    }
    lines = rows
    blocks = edits
    hunks = groups
  }
}
