import SwiftUI

struct FindingRow: View {
  @ObservedObject var state: MaintenanceState
  let a: SiteAudit
  let i: Int
  let look: Look
  let open: (Int) -> Void
  let ask: () -> Void
  @State private var date = Date()
  var body: some View {
    let post = a.posts[i]
    let f = a.facts[i]
    let key = MaintenanceState.claimKey(a, i)
    let flag = state.filter.flag
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text(state.reasons[i] ?? flag?.rawValue ?? f.date).foregroundStyle(look.accent).font(
          .callout.bold())
        Spacer()
        if state.page == .health {
          Button("Skip") {
            state.skipped.insert(i)
            state.updateRows()
          }.buttonStyle(.plain).foregroundStyle(look.subtle)
        }
      }
      Text(post.title).font(.title3.bold()).lineLimit(2)
      if let page = state.metrics?[i], flag == nil {
        Text("\(page.previous) → \(page.clicks) clicks · \(page.impressions) impressions")
          .monospacedDigit()
        if let query = page.queries.first { Text(query).foregroundStyle(look.subtle) }
      }
      if flag == .scheduled {
        HStack {
          Text("Scheduled " + f.date)
          DatePicker(
            "Move to", selection: $date,
            in: Calendar.current.startOfDay(for: Date()).addingTimeInterval(86400)...,
            displayedComponents: .date
          ).fixedSize()
          Button("Review date") {
            let day = ModifiedDate.today(date)
            guard day > a.today, day != f.date else { return }
            state.preview { [try SiteBatch.move(post, to: day)] }
          }.disabled(ModifiedDate.today(date) <= a.today || ModifiedDate.today(date) == f.date)
        }.onAppear {
          let formatter = DateFormatter()
          formatter.locale = Locale(identifier: "en_US_POSIX")
          formatter.dateFormat = "yyyy-MM-dd"
          date = formatter.date(from: f.date) ?? Date()
        }
      }
      if flag == .old { Text("Last updated " + max(f.modified, f.date)) }
      if flag == nil || flag == .broken {
        ForEach(Array(a.missing[i].prefix(3).enumerated()), id: \.offset) { _, path in
          Button("Find unresolved link · " + path) {
            state.browse()
            state.find = SiteFind(query: path, scope: .urls)
          }.lineLimit(1)
        }
      }
      if flag == nil || flag == .claims, !state.prefs.dismissed.contains(key), !f.examples.isEmpty {
        Text(f.examples.joined(separator: "\n\n")).textSelection(.enabled).foregroundStyle(
          look.subtle)
        Button("Mark claims checked") {
          state.prefs.dismissed.insert(key)
          state.savePrefs()
          state.updateRows()
        }
      }
      HStack {
        Button("Open draft") { open(i) }.buttonStyle(.foldPrimary)
        if flag == .isolated || (flag == nil && a.inbound[i].isEmpty) {
          Button("Suggest links") {
            let sources = a.related[i] + a.posts.indices.filter { !a.related[i].contains($0) }
            state.preview { try SiteBatch.links(a, sources: sources, target: i) }
          }.disabled(state.busy)
        }
        Button("Ask about this post", action: ask)
      }
    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(
      look.rail, in: RoundedRectangle(cornerRadius: 12))
  }
}
