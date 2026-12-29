import SwiftUI

struct ShortcutList: View {
  let look: Look
  let sites: [Site]
  var names: [String:String] = [:]
  @State private var search = ""

  struct Section {
    let name: String
    let rows: [(String, String)]
    init(_ name: String, _ rows: [(String, String)]) {
      self.name = name
      self.rows = rows
    }
  }

  var sections: [Section] {
    var siteRows = [("All sites", "⌘0")]
    for (index, site) in sites.prefix(9).enumerated() {
      siteRows.append((names[site.slug.lowercased()] ?? site.name, "⌘\(index + 1)"))
    }
    if sites.count < 9 { siteRows.append(("Switch sites in picker order", "⌘1–9")) }
    siteRows += [("Add new website", "⇧⌘O"), ("Refresh from GitHub", "⌘R")]
    return [
      Section("Workspace", [
        ("Write", DeskAction.write.shortcut), ("Split with website preview", DeskAction.split.shortcut),
        ("Show or hide the sidebar", DeskAction.library.shortcut),
        ("Search posts for a new tab", "⌘T"),
        ("Open commands or quote a selection in chat", "⌘K"),
        ("Compare models on the selection or current paragraph", "⌘E"),
        ("Open Push to review changes", DeskAction.push.shortcut),
        ("Settings", DeskAction.settings.shortcut)
      ]),
      Section("Sites", siteRows),
      Section("Writing and review", [
        ("New post", DeskAction.newPost.shortcut), ("Save revision", "⌘S"),
        ("Revision history", DeskAction.history.shortcut),
        ("Send chat message", "⌘Return"), ("Undo edit or local review change", "⌘Z"),
        ("Redo edit", "⇧⌘Z"), ("Find in editor", "⌘F"),
        ("Find next match", "⌘G"), ("Find previous match", "⇧⌘G"),
        ("Find across site", "⇧⌘F")
      ]),
      Section("Text editing", [
        ("Move by word", "⌥← / ⌥→"), ("Start or end of line", "⌘← / ⌘→"),
        ("Start or end of document", "⌘↑ / ⌘↓"), ("Move by paragraph", "⌥↑ / ⌥↓"),
        ("Extend a selection", "⇧ + arrows"), ("Delete previous word", "⌥Delete"),
        ("Select all", "⌘A"), ("Cut", "⌘X"), ("Copy", "⌘C"), ("Paste", "⌘V")
      ]),
      Section("Commands and dialogs", [
        ("Move through commands", "↑ / ↓"), ("Run command or confirm", "Return"),
        ("Create pull request in Push", "⌘Return"),
        ("Cancel or close", "Esc"), ("Close window", "⌘W"), ("Quit Fold", "⌘Q")
      ])
    ]
  }

  var body: some View {
    let terms = search.lowercased().split(whereSeparator: \.isWhitespace)
    let groups = sections.map { group in
      Section(group.name, group.rows.filter { action, keys in
        let value = (group.name + " " + action + " " + keys).lowercased()
        return terms.allSatisfy { value.contains($0) }
      })
    }.filter { !$0.rows.isEmpty }
    HStack {
      Image(systemName: "magnifyingglass").foregroundStyle(look.subtle)
      TextField("Search actions or keys", text: $search).textFieldStyle(.plain)
      if !search.isEmpty {
        Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
          .buttonStyle(.plain).accessibilityLabel("Clear search")
      }
    }.padding(9).background(look.rail, in: RoundedRectangle(cornerRadius: 7))
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        if groups.isEmpty { Text("No matching shortcuts").foregroundStyle(look.subtle) }
        ForEach(groups, id: \.name) { group in
          VStack(alignment: .leading, spacing: 3) {
            Text(group.name).font(.callout.bold()).foregroundStyle(look.accent).padding(.bottom, 3)
            ForEach(group.rows.indices, id: \.self) { i in
              HStack {
                Text(group.rows[i].0)
                Spacer()
                Text(group.rows[i].1).font(.system(size: 12, weight: .medium))
                  .padding(.horizontal, 7).frame(minWidth: 40, minHeight: 23)
                  .background(look.rail, in: RoundedRectangle(cornerRadius: 5))
              }.frame(minHeight: 28)
            }
          }
        }
      }.padding(.trailing, 10).frame(maxWidth: .infinity, alignment: .leading)
    }.id(search)
  }
}
