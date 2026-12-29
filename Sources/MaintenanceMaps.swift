import SwiftUI

struct FreshnessGrid: View {
  @ObservedObject var state: MaintenanceState
  let a: SiteAudit
  let look: Look
  let open: (Int) -> Void
  static let labels = [
    "Under 6 months", "6 to 12 months", "1 to 2 years", "2+ years", "Undated", "Future",
  ]
  var body: some View {
    let colors: [Color] = [.green, .mint, .orange, .red, .gray, look.accent]
    ScrollView {
      VStack(alignment: .leading, spacing: 12) {
        Text("Freshness").font(.title2.bold())
        Text("Each square opens a post. Age uses the later of publication and modification dates.")
          .foregroundStyle(look.subtle)
        ForEach(Self.labels.indices, id: \.self) { age in
          let ids = state.shown.filter { a.ages[$0] == age }
          if !ids.isEmpty {
            Button("\(Self.labels[age]) · \(ids.count)") {
              var f = state.filter
              f.age = age
              state.browse(f)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 18), spacing: 4)], spacing: 4) {
              ForEach(ids, id: \.self) { i in
                Button {
                  open(i)
                } label: {
                  RoundedRectangle(cornerRadius: 4).fill(colors[age]).frame(height: 18)
                }
                .buttonStyle(.plain).help(
                  a.posts[i].title + " " + max(a.facts[i].date, a.facts[i].modified)
                )
                .accessibilityLabel(a.posts[i].title + ", " + Self.labels[age])
              }
            }
          }
        }
      }
    }
  }
}

struct LinkNeighborhood: View {
  @ObservedObject var state: MaintenanceState
  let a: SiteAudit
  let look: Look
  let open: (Int) -> Void
  func column(_ label: String, _ rows: [Int]) -> some View {
    VStack {
      Text("\(label) · \(rows.count)").font(.headline)
      List(rows, id: \.self) { i in
        Button {
          state.focus = i
        } label: {
          Text(a.posts[i].title).lineLimit(3).padding(6)
            .frame(maxWidth: .infinity, alignment: .leading).background(
              state.focus == i ? look.selection : .clear)
        }.buttonStyle(.plain)
      }
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      if let i = state.focus {
        Button(a.posts[i].title) { open(i) }.font(.headline)
        HStack {
          column("Links in", a.inbound[i].sorted())
          Image(systemName: "arrow.right")
          column("Choose a post", state.shown)
          Image(systemName: "arrow.right")
          column("Links out", a.outbound[i].sorted())
        }
        Text(
          "Find passages in the filtered posts that could link to this destination. Review each suggestion before saving."
        ).foregroundStyle(look.subtle)
        Button("Suggest links to this post") {
          let rows = state.shown
          state.preview { try SiteBatch.links(a, sources: rows, target: i) }
        }.disabled(state.busy)
      } else {
        Text("No matching posts")
      }
    }
  }
}

struct EditorialCalendar: View {
  @ObservedObject var state: MaintenanceState
  let a: SiteAudit
  let look: Look
  let open: (Int) -> Void
  @State private var month = Date()
  private let cal = Calendar(identifier: .gregorian)
  var body: some View {
    let start = cal.dateInterval(of: .month, for: month)!.start
    let offset = cal.component(.weekday, from: start) - 1
    let days = cal.range(of: .day, in: .month, for: start)!.count
    let selection = Set(state.shown)
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Button("Previous") { month = cal.date(byAdding: .month, value: -1, to: start)! }
        Text(start.formatted(.dateTime.month(.wide).year())).font(.headline)
        Button("Next") { month = cal.date(byAdding: .month, value: 1, to: start)! }
        Button("Today") { month = Date() }
      }
      Text(
        "Drag a future post to another future date to preview a header change. Your site handles publishing."
      ).foregroundStyle(look.subtle)
      ScrollView {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7)) {
          ForEach(cal.shortWeekdaySymbols, id: \.self) { Text($0) }
          ForEach((1 - offset)...days, id: \.self) { day in
            if day < 1 {
              Color.clear
            } else {
              let key = String(
                format: "%04d-%02d-%02d", cal.component(.year, from: start),
                cal.component(.month, from: start), day)
              cell(day, key, (state.dateRows[key] ?? []).filter(selection.contains))
            }
          }
        }
      }
    }
  }
  func cell(_ day: Int, _ key: String, _ ids: [Int]) -> some View {
    VStack(alignment: .leading) {
      Text(String(day)).foregroundStyle(key == a.today ? look.accent : look.subtle)
      ForEach(ids, id: \.self) { i in
        let item = Button(a.posts[i].title) { open(i) }.buttonStyle(.plain).lineLimit(2).help(
          a.posts[i].title)
        if key > a.today { item.draggable(a.posts[i].id) } else { item }
      }
    }.frame(maxWidth: .infinity, minHeight: 56, alignment: .topLeading).padding(5)
      .background(look.rail, in: RoundedRectangle(cornerRadius: 6))
      .dropDestination(for: String.self) { values, _ in
        guard key > a.today, let path = values.first,
          let i = state.shown.first(where: { a.posts[$0].id == path }),
          a.facts[i].date > a.today, a.facts[i].date != key
        else { return false }
        state.preview { [try SiteBatch.move(a.posts[i], to: key)] }
        return true
      }
  }
}
