import SwiftUI

/// Keep absent lines distinct from blank lines when assembling a partial rewrite.
struct RefreshPlan: Sendable {
  struct Row: Sendable {
    let original: RevisionDiff.Line?
    let proposed: RevisionDiff.Line?
    let edit: RevisionDiff.Block?
  }
  let rows: [Row]
  let changes: [Int]
  let separator: String
  struct Section: Sendable {
    let title: String
    let range: Range<Int>
    let changes: [Int]
  }
  let sections: [Section]

  private static func sections(in rows: [Row]) -> [Section] {
    var sections = [Section]()
    var title = "Introduction", start = 0, words = 0, part = 1
    var changed = [Int]()
    var spacingStart: Int?
    var spacing = [Int]()
    var fence: Character?
    func finish(_ end: Int) {
      if !changed.isEmpty && changed.allSatisfy({ (rows[$0].original?.text ?? "").isEmpty && (rows[$0].proposed?.text ?? "").isEmpty }) {
        if let last = sections.popLast() {
          sections.append(Section(title: last.title, range: last.range.lowerBound..<end, changes: last.changes + changed))
        } else {
          spacingStart = spacingStart ?? start
          spacing += changed
        }
      } else if !changed.isEmpty {
        sections.append(Section(title: part == 1 ? title : "\(title) · Part \(part)",
                                range: (spacingStart ?? start)..<end, changes: spacing + changed))
        spacingStart = nil
        spacing = []
        part += 1
      }
      start = end
      changed = []
      words = 0
    }
    for (i, row) in rows.enumerated() {
      let old = row.original?.text ?? "", new = row.proposed?.text ?? ""
      let line = (row.original?.text ?? new).trimmingCharacters(in: .whitespaces)
      let marker = line.hasPrefix("```") || line.hasPrefix("~~~") ? line.first : nil
      if fence == nil, marker == nil {
        if let heading = line.firstMatch(of: #/^[#]{1,6}\s+(.+)/#) {
          finish(i)
          title = String(heading.1)
          part = 1
        } else if words >= 320 && (!old.isEmpty || !new.isEmpty) {
          finish(i)
        }
      }
      if let marker { fence = fence == marker ? nil : fence ?? marker }
      if row.edit != nil { changed.append(i) }
      words += max(old.split(whereSeparator: \.isWhitespace).count, new.split(whereSeparator: \.isWhitespace).count)
    }
    finish(rows.count)
    if let spacingStart {
      return [Section(title: "Paragraph spacing", range: spacingStart..<rows.count, changes: spacing)]
    }
    return sections
  }


  init(before: String, after: String) {
    separator = before.contains("\r\n") ? "\r\n" : "\n"
    let diff = RevisionDiff(before: before.replacingOccurrences(of: "\r\n", with: "\n"),
                            after: after.replacingOccurrences(of: "\r\n", with: "\n"))
    var rows = [Row](), index = 0
    for block in diff.blocks {
      for line in diff.lines[index..<block.range.lowerBound] {
        rows.append(Row(original: line, proposed: line, edit: nil))
      }
      let removed = diff.lines[block.range].filter { $0.old != nil }
      let added = diff.lines[block.range].filter { $0.new != nil }
      for i in 0..<max(removed.count, added.count) {
        let old = i < removed.count ? removed[i] : nil
        let new = i < added.count ? added[i] : nil
        let pair = [old, new].compactMap { $0 }
        let edit = pair.count == block.range.count ? block : RevisionDiff.Block(pair.indices, pair)
        rows.append(Row(original: old, proposed: new, edit: edit))
      }
      index = block.range.upperBound
    }
    for line in diff.lines[index...] {
      rows.append(Row(original: line, proposed: line, edit: nil))
    }
    self.rows = rows
    sections = Self.sections(in: rows)
    changes = rows.indices.filter { rows[$0].edit != nil }
  }

  func suggestion(_ section: Section, kept: Set<Int>, edits: [Int: String]) -> String {
    section.range.compactMap { i in
      kept.contains(i) ? rows[i].original?.text : edits[i] ?? rows[i].proposed?.text
    }.joined(separator: "\n")
  }

  func result(_ selected: Set<Int>, edits: [Int: String] = [:], passages: [Int: String] = [:]) -> String {
    var skipUntil = 0
    var overrides = [Int: (Int, String)]()
    for (index, text) in passages where sections.indices.contains(index) {
      let section = sections[index]
      guard selected.isSuperset(of: section.changes) else { continue }
      overrides[section.range.lowerBound] = (section.range.upperBound, text)
    }
    return rows.indices.compactMap { i -> String? in
      guard i >= skipUntil else { return nil }
      if let (end, text) = overrides[i] {
        skipUntil = end
        return text.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: separator)
      }
      guard selected.contains(i), rows[i].edit != nil else { return rows[i].original?.text }
      if let custom = edits[i] {
        return custom.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: separator)
      }
      return rows[i].proposed?.text
    }.joined(separator: separator)
  }
}

struct RefreshReview: View {
  @ObservedObject var m: Model
  let turn: Turn
  let look: Look
  @Environment(\.dismiss) private var dismiss
  @State private var plan: RefreshPlan?
  @State private var selected = Set<Int>()
  @State private var kept = Set<Int>()
  @State private var edits = [Int: String]()
  @State private var editing: Int?
  @State private var buffer = ""
  @FocusState private var editingText: Bool
  @State private var index = 0
  @State private var detailed = false
  @State private var writing = false
  @State private var passages = [Int: String]()
  @State private var meaning: Turn?

  var body: some View {
    VStack(spacing: 14) {
      if let plan, !plan.sections.isEmpty {
        let section = plan.sections[index]
        let decided = selected.union(kept)
        let pending = section.changes.filter { !decided.contains($0) }
        let reviewed = plan.sections.filter { $0.changes.allSatisfy(decided.contains) }.count
        HStack {
          Text("Review refresh").font(.title2.bold())
          Spacer()
          Text("\(reviewed) of \(plan.sections.count) reviewed").foregroundStyle(look.subtle)
          ProgressView(value: Double(reviewed), total: Double(plan.sections.count)).frame(width: 110).tint(look.accent)
        }
        Divider()
        HStack {
          Button { detailed = false; index -= 1 } label: { Image(systemName: "chevron.left") }
            .disabled(index == 0).accessibilityLabel("Previous section")
          Text("\(index + 1) / \(plan.sections.count)").monospacedDigit()
          Button { detailed = false; index += 1 } label: { Image(systemName: "chevron.right") }
            .disabled(index + 1 == plan.sections.count).accessibilityLabel("Next section")
          Menu {
            ForEach(plan.sections.indices, id: \.self) { i in
              let item = plan.sections[i]
              Button { detailed = false; index = i } label: {
                Label(item.title, systemImage: item.changes.allSatisfy(decided.contains) ? "checkmark.circle" : "circle")
              }
            }
          } label: { Text(section.title).font(.headline).lineLimit(1) }
          .menuStyle(.borderlessButton).frame(maxWidth: 440)
          Spacer()
          if passages[index] == nil {
            Button(detailed ? "Section view" : "Review by line") { detailed.toggle() }
          }
        }.disabled(editing != nil || writing)
        HStack(spacing: 12) {
          Text("Original").frame(maxWidth: .infinity, alignment: .leading)
          HStack {
            Text(passages[index] == nil ? "Suggested" : "Your version")
            Spacer()
            if !detailed && !writing {
              Button(passages[index] == nil ? "Edit suggestion" : "Edit again") {
                buffer = passages[index] ?? plan.suggestion(section, kept: kept, edits: edits)
                writing = true
              }.foregroundStyle(look.accent)
            }
          }.frame(maxWidth: .infinity)
        }.font(.headline).foregroundStyle(look.subtle)
        ScrollView {
          if detailed {
            LazyVStack(spacing: 8) {
              ForEach(section.changes, id: \.self) { i in comparison(plan.rows[i], i) }
            }.padding(2)
          } else {
            HStack(alignment: .top, spacing: 12) {
              passage(plan, section, original: true)
              if writing {
                TextField("Your version", text: $buffer, axis: .vertical)
                  .textFieldStyle(.plain).font(.system(size: 16)).lineSpacing(5).lineLimit(10...40)
                  .focused($editingText).onAppear { editingText = true }
                  .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                  .background(look.rail, in: RoundedRectangle(cornerRadius: 12))
                  .overlay(RoundedRectangle(cornerRadius: 12).stroke(look.accent))
              } else if let custom = passages[index] {
                Text(verbatim: custom).font(.system(size: 16)).lineSpacing(5).textSelection(.enabled)
                  .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                  .background(look.selection, in: RoundedRectangle(cornerRadius: 12))
              } else {
                passage(plan, section, original: false)
              }
            }
          }
        }.id("\(index)-\(detailed)").frame(maxHeight: .infinity)
        if writing {
          HStack {
            Spacer()
            Button("Cancel edit") { writing = false }
            Button("Save & accept") {
              passages[index] = buffer
              selected.formUnion(section.changes)
              kept.subtract(section.changes)
              writing = false
            }.buttonStyle(.foldPrimary).disabled(buffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
        } else {
        HStack {
          if pending.count < section.changes.count {
            let accepted = section.changes.filter(selected.contains).count
            Text(accepted == section.changes.count ? "Accepted" :
                  kept.isSuperset(of: section.changes) ? "Original kept" : "Custom selection")
              .foregroundStyle(look.accent)
            Button("Reset section") {
              passages[index] = nil
              selected.subtract(section.changes)
              kept.subtract(section.changes)
            }
          }
          Spacer()
          if !pending.isEmpty {
            let partial = pending.count != section.changes.count
            Button(partial ? "Keep rest" : "Keep original") {
              kept.formUnion(pending)
              advance(plan)
            }
            Button(partial ? "Accept rest" : "Accept section") {
              selected.formUnion(pending)
              advance(plan)
            }.buttonStyle(.foldPrimary)
          }
        }.disabled(editing != nil || writing)
        }
        Divider()
        let result = plan.result(selected, edits: edits, passages: passages)
        let noChange = result == turn.snapshot || result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        HStack {
          Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction).disabled(writing || editing != nil)
          Text("Only accepted edits will change your draft.").foregroundStyle(look.subtle)
          Spacer()
          if m.canApply(turn) {
            Button("Check meaning") {
              var copy = turn
              copy.answer = result
              meaning = copy
            }.disabled(noChange || editing != nil || writing)
            Button("Apply accepted") {
              if m.applyRefresh(turn, body: result) { dismiss() }
            }.buttonStyle(.foldPrimary).disabled(noChange || editing != nil || writing)
          } else { Text("Draft changed. Run the refresh again.") }
        }
      } else { Spacer(); ProgressView("Comparing lines…"); Spacer() }
    }
    .interactiveDismissDisabled(writing || editing != nil)
    .buttonStyle(.foldSecondary).padding(22)
    .frame(width: min(1000, (NSScreen.main?.visibleFrame.width ?? 1100) - 80),
           height: min(720, (NSScreen.main?.visibleFrame.height ?? 840) - 120))
    .background(look.canvas).foregroundStyle(look.text)
    .sheet(item: $meaning) { LocalReviewSheet(m: m, kind: .meaning, rewrite: $0) }
    .task {
      let before = turn.snapshot, after = turn.replacement
      plan = await Task.detached { RefreshPlan(before: before, after: after) }.value
    }
  }

  private func advance(_ plan: RefreshPlan) {
    detailed = false
    let decided = selected.union(kept)
    if let next = ((index + 1)..<plan.sections.count).first(where: { !plan.sections[$0].changes.allSatisfy(decided.contains) }) {
      index = next
    }
  }

  private func passage(_ plan: RefreshPlan, _ section: RefreshPlan.Section, original: Bool) -> some View {
    var content = AttributedString()
    var blanks = 0
    for i in section.range {
      let row = plan.rows[i]
      let line = original ? row.original?.text : edits[i] ?? row.proposed?.text
      guard let line else { continue }
      if line.isEmpty { blanks += 1; continue }
      if !content.characters.isEmpty { content.append(AttributedString(String(repeating: "\n", count: blanks + 1))) }
      blanks = 0
      var phrase = AttributedString(line)
      if line.hasPrefix("#") { phrase.font = .system(size: 17, weight: .semibold) }
      if row.edit != nil {
        let tint = original ? look.tone(0xA3283C, 0xA3283C, 0xFFA09A) : look.tone(0x12613B, 0x12613B, 0x80E3AE)
        phrase.backgroundColor = tint.opacity(0.08)
      }
      content.append(phrase)
    }
    if content.characters.isEmpty {
      content = AttributedString(blanks > 0 ? "Paragraph spacing" : original ? "New passage" : "Remove passage")
    }
    return Text(content).font(.system(size: 16)).lineSpacing(5).textSelection(.enabled)
      .fixedSize(horizontal: false, vertical: true)
      .frame(maxWidth: .infinity, alignment: .leading).padding(16)
      .background(look.rail, in: RoundedRectangle(cornerRadius: 12))
  }

  private func comparison(_ row: RefreshPlan.Row, _ i: Int) -> some View {
    VStack(spacing: 6) {
      HStack(alignment: .top, spacing: 12) {
        cell(row.original, row.edit?.oldTokens, original: true, chosen: kept.contains(i))
        if editing == i {
          TextField("Your wording", text: $buffer, axis: .vertical)
            .textFieldStyle(.plain).font(.system(size: 15)).lineLimit(2...12)
            .focused($editingText).padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(look.rail, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(look.accent))
        } else if let custom = edits[i] {
          Text(verbatim: custom).font(.system(size: 15)).lineSpacing(4).textSelection(.enabled)
            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
            .background(look.selection, in: RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(selected.contains(i) ? look.accent : .clear))
        } else {
          cell(row.proposed, row.edit?.newTokens, original: false, chosen: selected.contains(i))
        }
      }
      if row.edit != nil {
        HStack(spacing: 8) {
          Spacer()
          if editing == i {
            Button("Cancel edit") { editing = nil }
            Button("Save & accept") {
              edits[i] = buffer
              kept.remove(i)
              selected.insert(i)
              editing = nil
            }.buttonStyle(.foldPrimary).disabled(buffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          } else {
            if edits[i] != nil {
              Button("Reset wording") { edits[i] = nil; selected.remove(i) }
            }
            Button("Edit") {
              buffer = edits[i] ?? row.proposed?.text ?? row.original?.text ?? ""
              editing = i
              editingText = true
            }
            Button(kept.contains(i) ? "✓ Kept original" : "Keep original") {
              selected.remove(i)
              if !kept.insert(i).inserted { kept.remove(i) }
            }.buttonStyle(FoldButton(role: .secondary, selected: kept.contains(i)))
            Button(selected.contains(i) ? "✓ Accepted" : "Accept") {
              kept.remove(i)
              if !selected.insert(i).inserted { selected.remove(i) }
            }.buttonStyle(FoldButton(role: .secondary, selected: selected.contains(i)))
          }
        }.disabled(editing != nil && editing != i).padding(.bottom, 8)
      }
    }
  }

  private func cell(_ line: RevisionDiff.Line?, _ tokens: [RevisionDiff.Block.Token]?,
                    original: Bool, chosen: Bool) -> some View {
    let tint = original ? look.tone(0xA3283C, 0xA3283C, 0xFFA09A) : look.tone(0x12613B, 0x12613B, 0x80E3AE)
    var text = AttributedString()
    for token in tokens ?? [] {
      var word = AttributedString(token.text)
      if token.changed {
        word.foregroundColor = tint
        word.backgroundColor = tint.opacity(0.12)
      }
      text.append(word)
    }
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      if let line {
        Text(String((original ? line.old : line.new) ?? 0)).font(.caption.monospacedDigit()).foregroundStyle(look.subtle)
        if line.text.isEmpty { Text("Blank line").italic().foregroundStyle(look.subtle) }
        else { Text(tokens == nil ? AttributedString(line.text) : text).textSelection(.enabled) }
      } else { Text(original ? "New line" : "Remove line").italic().foregroundStyle(look.subtle) }
    }.font(.system(size: 15)).lineSpacing(4).padding(10)
      .frame(maxWidth: .infinity, alignment: .leading)
      .background(chosen ? look.selection : look.rail, in: RoundedRectangle(cornerRadius: 8))
      .overlay(RoundedRectangle(cornerRadius: 8).stroke(chosen ? look.accent : .clear))
  }
}
