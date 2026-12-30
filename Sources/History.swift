import SwiftUI

struct History: View {
  enum Mode: String, CaseIterable { case words = "Words", git = "Git diff", saved = "Full text" }
  @ObservedObject var m: Model
  @AppStorage("folioLook") private var look = Look.midnight
  @State var mode = Mode.words
  @State private var selection: Int? = 0
  @State private var learn = false
  @State private var rows: [Revision] = []

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: "clock.arrow.circlepath").foregroundStyle(look.accent)
        Text("Revision history").font(.headline)
        Divider().frame(height: 16)
        Text(m.post.title).lineLimit(1).foregroundStyle(look.subtle)
        Spacer()
        Menu {
          Button("Learn from edits…") { learn = true }
          Button("Open Voice.md") {
            NSWorkspace.shared.open(library.appendingPathComponent("Voice.md"))
          }.disabled(m.history.isEmpty)
        } label: { Image(systemName: "ellipsis.circle") }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel("Voice options").help("Voice options")
        Button { m.showingHistory = false } label: {
          Image(systemName: "xmark").frame(width: 24, height: 24).contentShape(Rectangle())
        }.buttonStyle(.plain).keyboardShortcut(.cancelAction).accessibilityLabel("Close history")
      }.padding(.horizontal, 18).frame(height: 54)
      Divider()
      if rows.isEmpty {
        VStack(spacing: 10) {
          Image(systemName: "clock.arrow.circlepath").font(.largeTitle).foregroundStyle(look.accent)
          Text("No saved edits yet").font(.title3.bold())
          Text("Edit this post and press ⌘S to compare versions here.").foregroundStyle(look.subtle)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 0) {
            Text(rows.count == 1 ? "1 saved edit" : "\(rows.count) saved edits")
              .font(.subheadline.weight(.medium)).foregroundStyle(look.subtle)
              .padding(.horizontal, 18).frame(height: 46)
            List(selection: $selection) {
              ForEach(rows.indices, id: \.self) { i in
                let r = rows[i]
                VStack(alignment: .leading, spacing: 6) {
                  Text(r.time.formatted(date: .abbreviated, time: .shortened))
                    .font(.system(size: 12, weight: .semibold)).monospacedDigit()
                  HStack(spacing: 6) {
                    Text(r.author ?? "You").lineLimit(1)
                    if i == 0 { Text("·  Latest").fontWeight(.medium) }
                  }.font(.system(size: 12)).foregroundStyle(look.subtle)
                }.frame(maxWidth: .infinity, alignment: .leading)
                  .padding(.vertical, 7).contentShape(Rectangle()).tag(i)
              }
            }.listStyle(.sidebar).scrollContentBackground(.hidden)
          }.frame(width: 218).background(look.rail)
          Divider()
          let index = selection ?? 0
          RevisionDetail(m: m, revision: rows[index], look: look, mode: $mode).id(index)
        }
      }
    }.frame(width: 878, height: 548)
      .foregroundStyle(look.text).background(look.canvas)
      .preferredColorScheme(look == .midnight ? .dark : .light)
      .onAppear { rows = m.history.filter { $0.site == m.site.name && $0.path == m.post.path } }
      .sheet(isPresented: $learn) { Learning(m: m) }
  }
}

private struct RevisionDetail: View {
  @ObservedObject var m: Model
  let revision: Revision
  let look: Look
  @Binding var mode: History.Mode
  @State private var diff: RevisionDiff?
  @State private var restore = false
  @State private var change = 0
  var green: Color { look.tone(0x176840, 0x176840, 0x80DEB0) }
  var red: Color { look.tone(0xA3283C, 0xA3283C, 0xFFA09A) }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        FoldSegments("Comparison", selection: $mode, values: History.Mode.allCases) { $0.rawValue }.fixedSize()
        Spacer()
        if let diff, mode != .saved {
          let count = mode == .words ? diff.blocks.count : diff.hunks.count
          if count > 1 {
            Text("\(change + 1) of \(count)").monospacedDigit().foregroundStyle(look.subtle)
            Button { change -= 1 } label: { Image(systemName: "chevron.up") }
              .disabled(change == 0).help("Previous change").accessibilityLabel("Previous change")
            Button { change += 1 } label: { Image(systemName: "chevron.down") }
              .disabled(change >= count - 1).help("Next change").accessibilityLabel("Next change")
          }
        }
      }.padding(.horizontal, 20).frame(height: 54)
      Divider()
      if mode == .saved {
        ScrollView {
          Text(verbatim: revision.after).font(.system(size: 15)).lineSpacing(5).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(22)
        }
      } else if let diff {
        RevisionComparison(diff: diff, mode: mode, change: change, look: look)
      } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
      Divider()
      HStack {
        if let diff {
          Text("+\(diff.additions)").foregroundStyle(green)
          Text("−\(diff.deletions)").foregroundStyle(red)
          Text("lines").foregroundStyle(look.subtle)
        }
        Spacer()
        Button("Restore…") { restore = true }
          .help("Choose the version before or after this edit")
      }.monospacedDigit().padding(.horizontal, 20).frame(height: 52)
    }.frame(maxWidth: .infinity, maxHeight: .infinity)
      .onChange(of: mode) { change = 0 }
      .task {
        let record = revision
        let result = await Task.detached(priority: .userInitiated) {
          RevisionDiff(before: record.before, after: record.after)
        }.value
        if !Task.isCancelled { diff = result }
      }
      .confirmationDialog("Replace your local draft?", isPresented: $restore) {
        if revision.after != m.draft.text {
          Button("Restore saved version") { apply(revision.after) }
        }
        if revision.before != m.draft.text {
          Button("Restore version before this edit") { apply(revision.before) }
        }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text("Fold keeps your current draft in revision history. Nothing is pushed to GitHub.")
      }
  }

  private func apply(_ text: String) {
    guard revision.path == m.post.path, revision.site == m.site.name else { return }
    m.replace(with: text)
    m.showingHistory = false
  }

}

struct DraftComparison: View {
  let before, after: String
  let look: Look
  var beforeLabel = "GitHub"
  @State private var diff: RevisionDiff?

  var body: some View {
    Group {
      if let diff {
        RevisionComparison(diff: diff, mode: .words, change: 0, look: look,
          beforeLabel: beforeLabel, afterLabel: "Your draft")
      } else {
        ProgressView("Comparing versions…").frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }.task(id: [before, after]) {
      diff = nil
      let result = await Task.detached(priority: .userInitiated) { [before, after] in
        RevisionDiff(before: before, after: after)
      }.value
      if !Task.isCancelled { diff = result }
    }
  }
}

struct RevisionComparison: View {
  let diff: RevisionDiff
  let mode: History.Mode
  let change: Int
  let look: Look
  var beforeLabel = "Before"
  var afterLabel = "After"
  private var green: Color { look.tone(0x176840, 0x176840, 0x80DEB0) }
  private var red: Color { look.tone(0xA3283C, 0xA3283C, 0xFFA09A) }

  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 0) {
        Text(beforeLabel).foregroundStyle(red).padding(.leading, 14)
          .frame(maxWidth: .infinity, alignment: .leading)
        Text(afterLabel).foregroundStyle(green).padding(.leading, 14)
          .frame(maxWidth: .infinity, alignment: .leading)
      }.font(.system(size: 12, weight: .semibold)).frame(height: 34)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(spacing: 0) {
            if diff.blocks.isEmpty { Text("No text changes").foregroundStyle(look.subtle).padding() }
            if mode == .words {
              ForEach(diff.blocks.indices, id: \.self) { i in
                let block = diff.blocks[i]
                let lines = diff.lines[block.range]
                HStack(alignment: .top, spacing: 0) {
                  passage(beforeLabel, lines.contains { $0.old != nil } ? block.oldTokens : [], red)
                  passage(afterLabel, lines.contains { $0.new != nil } ? block.newTokens : [], green)
                }.id("change-\(i)")
                Divider()
              }
            } else {
              ForEach(diff.hunks.indices, id: \.self) { i in
                let pairs = diff.pairs(in: diff.hunks[i])
                Color.clear.frame(height: 1).id("change-\(i)")
                ForEach(pairs.indices, id: \.self) { n in
                  HStack(alignment: .top, spacing: 0) {
                    gitLine(pairs[n].left, left: true)
                    gitLine(pairs[n].right, left: false)
                  }
                }
                Divider().padding(.vertical, 8)
              }.font(.system(size: 12, design: .monospaced))
            }
          }.textSelection(.enabled)
        }.id(mode).onChange(of: change) { proxy.scrollTo("change-\(change)", anchor: .top) }
      }
    }.overlay {
      if !diff.blocks.isEmpty { Rectangle().fill(look.subtle.opacity(0.2)).frame(width: 1).allowsHitTesting(false) }
    }
  }

  private func passage(_ title: String, _ tokens: [RevisionDiff.Block.Token], _ color: Color) -> some View {
    var text = AttributedString()
    for token in tokens {
      var part = AttributedString(token.text)
      if token.changed {
        part.backgroundColor = color.opacity(0.16)
        part.foregroundColor = color
      }
      text.append(part)
    }
    let empty = tokens.isEmpty ? "No text" : "Blank line"
    let content = text.characters.isEmpty ? AttributedString(empty) : text
    return Text(content)
      .font(.system(size: 15)).lineSpacing(5).foregroundStyle(text.characters.isEmpty ? look.subtle : look.text)
      .fixedSize(horizontal: false, vertical: true).padding(14)
      .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
      .accessibilityLabel(Text("\(title), \(content)"))
  }

  private func gitLine(_ line: RevisionDiff.Line?, left: Bool) -> some View {
    let tint = left ? red : green
    let number = left ? line?.old : line?.new
    let changed = line?.changed == true
    return HStack(alignment: .top, spacing: 6) {
      Text(number.map(String.init) ?? "").frame(width: 38, alignment: .trailing).foregroundStyle(look.subtle)
      Text(changed ? (left ? "−" : "+") : " ").foregroundStyle(tint)
      Text(verbatim: line?.text ?? "").lineSpacing(3).fixedSize(horizontal: false, vertical: true)
    }.padding(.vertical, 4).padding(.trailing, 8)
      .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
      .background(changed ? tint.opacity(0.12) : .clear)
  }
}
