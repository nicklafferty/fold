import SwiftUI

struct LearnedHistory: View {
  let model: Model
  let look: Look
  @Binding var style: HighlightStyle
  @State private var patterns = [PhraseLearning.Pattern]()
  @State private var loading = true
  @State private var failed = false

  var body: some View {
    LearnedPhrases(look: look, patterns: patterns, loading: loading, failed: failed) { item, add in
      if add { style.setCustom(item.phrase, true) }
      PhraseLearning().dismiss(item.phrase)
      patterns.removeAll { $0.id == item.id }
    }.task {
      do {
        patterns = try await PhraseLearning.scan(store: model.store, sites: model.sites,
          current: model.selected == nil ? nil : model.revision, style: style)
      } catch { failed = true }
      loading = false
    }
  }
}

struct LearnedPhrases: View {
  let look: Look
  let patterns: [PhraseLearning.Pattern]
  var loading = false
  var failed = false
  let resolve: (PhraseLearning.Pattern, Bool) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var notice = ""

  private func row(_ item: PhraseLearning.Pattern) -> some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Text(item.phrase).font(.system(size: 17, weight: .semibold))
        Spacer()
        Button("Dismiss") {
          resolve(item, false)
          notice = "Fold won’t suggest “\(item.phrase)” again."
        }.buttonStyle(.foldSecondary).help("Don’t suggest this again")
        Button("Add to My phrases") {
          resolve(item, true)
          notice = "Added “\(item.phrase)” to My phrases."
        }.buttonStyle(.foldPrimary)
      }
      DisclosureGroup {
        ForEach(Array(item.examples.enumerated()), id: \.offset) { _, example in
          HStack {
            Text(example.site).foregroundStyle(look.subtle)
            Text((example.path as NSString).lastPathComponent).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(example.direct ? "Direct edit" : "Larger cut").foregroundStyle(look.subtle)
          }.font(.callout).help(example.path)
        }
      } label: {
        Text("\(item.count) sessions · \(item.direct) direct \(item.direct == 1 ? "edit" : "edits")")
          .foregroundStyle(look.subtle)
      }
    }.padding(14).background(look.rail, in: RoundedRectangle(cornerRadius: 10))
  }

  @ViewBuilder private func section(_ title: String, _ items: [PhraseLearning.Pattern]) -> some View {
    if !items.isEmpty {
      Text(title).font(.headline).foregroundStyle(look.accent).padding(.top, 6)
      ForEach(items) { row($0) }
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("What Fold has learned").font(.title.bold())
        Spacer()
        Button("Done") { dismiss() }.buttonStyle(.foldSecondary).keyboardShortcut(.cancelAction)
      }
      Text("Words you cut in two or more sessions across connected sites. A direct edit means you removed or replaced just those words. Expand a row to see the posts.")
        .foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      if loading {
        ProgressView("Checking recent edits on this Mac…").frame(maxWidth: .infinity, maxHeight: .infinity)
      } else if patterns.isEmpty {
        Text(failed ? "Couldn’t read your edit history. Reopen this window to try again." : "No repeated cuts to review right now.")
          .foregroundStyle(look.subtle).frame(maxWidth: .infinity, maxHeight: .infinity)
      } else {
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 9) {
            section("Frequent cuts", patterns.filter { $0.count >= 3 && $0.direct > 0 })
            section("Emerging patterns", patterns.filter { $0.count == 2 && $0.direct > 0 })
            section("Only in larger cuts", patterns.filter { $0.direct == 0 })
          }.padding(.trailing, 8)
        }
      }
      Text(notice.isEmpty ? "Adding a phrase flags it on this Mac. Your drafts stay unchanged." : notice)
        .foregroundStyle(look.subtle).lineLimit(2)
    }.padding(22).frame(width: 590, height: 540).background(look.canvas).foregroundStyle(look.text).tint(look.accent)
  }
}
