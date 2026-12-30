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
    ScrollViewReader { proxy in
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if diff.blocks.isEmpty { Text("No text changes").padding() }
          if mode == .words {
            ForEach(diff.blocks.indices, id: \.self) { i in
              let block = diff.blocks[i]
              VStack(alignment: .leading, spacing: 14) {
                if diff.lines[block.range].contains(where: { $0.old != nil }) {
                  passage(beforeLabel, block.oldTokens, red)
                }
                if diff.lines[block.range].contains(where: { $0.new != nil }) {
                  passage(afterLabel, block.newTokens, green)
                }
              }.padding(.horizontal, 22).padding(.vertical, 16).id("change-\(i)")
              Divider()
            }
          } else {
            ForEach(diff.hunks.indices, id: \.self) { i in
              let range = diff.hunks[i]
              let old = diff.lines[range].compactMap(\.old)
              let new = diff.lines[range].compactMap(\.new)
              Text("@@ -\(old.first ?? 0),\(old.count) +\(new.first ?? 0),\(new.count) @@")
                .foregroundStyle(look.accent).padding(.horizontal, 14).padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading).background(look.accent.opacity(0.08)).id("change-\(i)")
              ForEach(range, id: \.self) { n in gitLine(diff.lines[n]) }
            }.font(.system(size: 12, design: .monospaced))
          }
        }.textSelection(.enabled)
      }.id(mode).onChange(of: change) { proxy.scrollTo("change-\(change)", anchor: .top) }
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
    return VStack(alignment: .leading, spacing: 6) {
      Text(title).font(.system(size: 12, weight: .semibold)).foregroundStyle(color)
      Text(text.characters.isEmpty ? AttributedString("Blank line") : text)
        .font(.system(size: 15)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
    }.frame(maxWidth: .infinity, alignment: .leading)
  }

  private func gitLine(_ line: RevisionDiff.Line) -> some View {
    let tint = line.old == nil ? green : red
    return HStack(alignment: .top, spacing: 8) {
      Text(line.old.map(String.init) ?? "").frame(width: 34, alignment: .trailing).foregroundStyle(look.subtle)
      Text(line.new.map(String.init) ?? "").frame(width: 34, alignment: .trailing).foregroundStyle(look.subtle)
      Text(line.changed ? (line.old == nil ? "+" : "-") : " ").foregroundStyle(tint)
      Text(verbatim: line.text).lineSpacing(3).frame(maxWidth: .infinity, alignment: .leading)
    }.padding(.vertical, 4).padding(.trailing, 12).background(line.changed ? tint.opacity(0.12) : .clear)
  }
}
