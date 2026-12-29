import SwiftUI

enum MaintenancePage: String, CaseIterable, Identifiable {
  case health = "Health"
  case search = "Find & edit"
  case map = "Freshness"
  case links = "Links"
  case calendar = "Calendar"
  case google = "Search Console"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .health: "heart.text.square"
    case .search: "magnifyingglass"
    case .map: "square.grid.3x3.fill"
    case .links: "point.3.connected.trianglepath.dotted"
    case .calendar: "calendar"
    case .google: "chart.line.uptrend.xyaxis"
    }
  }
}

struct MaintenancePrefs: Codable {
  var folders = [SavedFilter]()
  var dismissed = Set<String>()
  var property = ""
  var service = ""
  static func load(_ folder: URL) -> Self {
    guard let data = try? Data(contentsOf: folder.appendingPathComponent("settings.json")),
      let value = try? JSONDecoder().decode(Self.self, from: data)
    else { return Self() }
    return value
  }
  func write(_ folder: URL) throws {
    try JSONEncoder().encode(self).write(
      to: folder.appendingPathComponent("settings.json"), options: .atomic)
  }
}

@MainActor final class MaintenanceState: ObservableObject {
  @Published var audit: SiteAudit?
  @Published var prefs = MaintenancePrefs()
  @Published var page = MaintenancePage.health
  @Published var filter = SavedFilter()
  @Published var find = SiteFind()
  @Published var shown = [Int]()
  @Published var checked = Set<Int>()
  @Published var focus: Int?
  @Published var changes = [SiteEdit]()
  @Published var approved = Set<String>()
  @Published var progress = ""
  @Published var message = ""
  @Published var conversation: AuditContext?
  @Published var report: SearchReport? {
    didSet {
      metrics = nil
      routes = [:]
      if report != nil || oldValue != nil { updateRows() }
    }
  }
  var reasons = [Int:String]()
  @Published var properties = [String]()
  var pendingGoogle: SearchPerformance.Credentials?
  var pendingService = ""
  func clearLogin() {
    pendingGoogle = nil
    pendingService = ""
    properties = []
  }
  @Published var syncing = false
  @Published var googleStatus = ""
  var syncTask: Task<Void, Never>?
  var work: Task<Void, Never>?
  var searchTask: Task<Void, Never>?
  var busy: Bool { !progress.isEmpty }
  var generation = UUID()
  var topics = [String](), authors = [String](), folders = [String]()
  var totals = [HealthFlag: Int]()
  var priorityRows = [Int]()
  var dateRows = [String: [Int]]()
  var routes = [String: Int]()
  var metrics: [Int: SearchReport.Page]?
  func savePrefs() {
    guard let audit else { return }
    do { try prefs.write(audit.folder) } catch { message = error.localizedDescription }
  }
  func cancel() {
    work?.cancel()
    searchTask?.cancel()
    generation = UUID()
    progress = ""
  }
  func refresh(_ m: Model) {
    syncTask?.cancel()
    clearLogin()
    syncing = false
    cancel()
    let token = generation
    let posts = m.posts
    let site = m.site
    let dirty = m.dirty
    let store = m.store
    progress = "Checking \(posts.count) posts…"
    checked = []
    focus = nil
    changes = []
    audit = nil
    work = Task {
      let task = Task.detached(priority: .utility) {
        try SiteAudit.load(site, store, posts, dirty: dirty)
      }
      do {
        let result = try await withTaskCancellationHandler {
          try await task.value
        } onCancel: {
          task.cancel()
        }
        guard generation == token, site == m.site else { return }
        topics = Set(result.facts.map(\.topic)).sorted()
        authors = Set(result.facts.map(\.author)).subtracting([""]).sorted()
        folders = Set(result.posts.map { ($0.id as NSString).deletingLastPathComponent + "/" })
          .subtracting(["/"]).sorted()
        dateRows = Dictionary(grouping: posts.indices, by: { result.facts[$0].date })
        routes = [:]
        metrics = nil
        prefs = MaintenancePrefs.load(result.folder)
        audit = result
        progress = ""
        updateRows()
        restoreReport()
      } catch {
        if generation == token {
          progress = ""
          message = error.localizedDescription
        }
      }
    }
  }
  func browse(_ f: SavedFilter = SavedFilter(), page: MaintenancePage = .search) {
    filter = f
    find = SiteFind()
    checked = []
    focus = nil
    self.page = page
    updateRows()
  }
  func updateRows() {
    guard let a = audit else { return }
    searchTask?.cancel()
    let f = filter
    let request = find
    let ignored = prefs.dismissed
    let traffic = report
    let existing = routes
    let cachedMetrics = metrics
    shown = []
    totals = [:]
    priorityRows = []
    searchTask = Task {
      do {
        if !request.query.isEmpty || !f.query.isEmpty {
          try await Task.sleep(for: .milliseconds(request.mode == .regex ? 160 : 45))
        }
        let task = Task.detached(priority: .userInitiated) {
          var rows = a.matching(f)
          if f.flag == .claims && !ignored.isEmpty {
            rows = rows.filter { !ignored.contains(Self.claimKey(a, $0)) }
          }
          let matches = try request.run(a, rows: rows, replace: false).0
          var counts = [HealthFlag: Int]()
          var ranked = [(row:Int, impact:SiteAudit.Impact)]()
          let index = cachedMetrics == nil ? a.trafficIndex(traffic) : existing
          var metrics = cachedMetrics ?? [:]
          if cachedMetrics == nil {
            for page in traffic?.pages ?? [] {
              if let i = index[page.path], metrics[i] == nil { metrics[i] = page }
            }
          }
          for i in matches {
            try Task.checkCancellation()
            var flags = a.flags[i]
            if flags.contains(.claims) && !ignored.isEmpty && ignored.contains(Self.claimKey(a, i))
            {
              flags.remove(.claims)
            }
            for flag in flags { counts[flag, default: 0] += 1 }
            let impact = SiteAudit.Impact(flags:flags,incoming:a.inbound[i].count,page:metrics[i])
            if impact.score > 0, ranked.count < 5 || impact.score > ranked[4].impact.score {
              ranked.append((i, impact))
              ranked.sort { $0.impact.score > $1.impact.score }
              if ranked.count > 5 { ranked.removeLast() }
            }
          }
          return (matches, counts, ranked, index, metrics)
        }
        let (result, counts, ranked, index, trafficMetrics) = try await withTaskCancellationHandler {
          try await task.value
        } onCancel: {
          task.cancel()
        }
        try Task.checkCancellation()
        totals = counts
        metrics = trafficMetrics
        routes = index
        priorityRows = ranked.map { $0.row }
        reasons = Dictionary(uniqueKeysWithValues: ranked.map { ($0.row,$0.impact.reason) })
        shown = result
        checked.formIntersection(result)
        if !result.contains(focus ?? -1) { focus = result.first }
      } catch { if !Task.isCancelled { message = error.localizedDescription } }
    }
  }
  nonisolated static func claimKey(_ a: SiteAudit, _ i: Int) -> String {
    AuditDB.key(a.posts[i].id + "\n" + a.facts[i].examples.joined(separator: "\n"))
  }
  func preview(preselect: Bool = true, _ action: @escaping @Sendable () async throws -> [SiteEdit]) {
    guard !busy else { return }
    let token = generation
    progress = "Preparing changes…"
    message = ""
    work = Task {
      let job = Task.detached(priority: .userInitiated) { try await action() }
      do {
        let edits = try await withTaskCancellationHandler {
          try await job.value
        } onCancel: {
          job.cancel()
        }
        guard token == generation else { return }
        changes = edits
        approved = preselect ? Set(edits.map(\.id)) : []
        if edits.isEmpty { message = "No changes found for the selected posts." }
      } catch { if token == generation { message = error.localizedDescription } }
      if token == generation { progress = "" }
    }
  }
}

struct MaintenanceView: View {
  @ObservedObject var m: Model
  let look: Look
  @StateObject var state = MaintenanceState()
  @Environment(\.dismiss) var dismiss
  @State private var folderName = ""
  @State private var instruction = ""
  @State private var insert = ""
  @State private var bulk = "Replace"
  @State private var reviewingAI = false
  @State private var reviewIndex = 0
  @AppStorage("provider") var provider = Provider.codex
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Text("Maintenance").font(.title2.bold())
        Text(m.displayName(m.site)).foregroundStyle(look.subtle).lineLimit(1)
        Spacer()
        if state.busy {
          ProgressView().controlSize(.small)
          Text(state.progress)
          Button("Cancel") {
            state.cancel()
            state.updateRows()
          }
        } else if state.changes.isEmpty {
          if let audit = state.audit, state.page != .google {
            let selected = state.page == .search && !state.checked.isEmpty
            Button(selected ? "Ask about selection" : "Ask about results") {
              let rows = selected ? state.shown.filter(state.checked.contains) : state.shown
              let ordered = state.page == .health ? state.priorityRows + rows.filter { !state.priorityRows.contains($0) } : rows
              state.conversation = AuditContext(audit, rows: ordered, dismissed:state.prefs.dismissed,report:state.report, metrics:state.metrics)
            }.disabled(state.shown.isEmpty)
          }
          if state.page != .google {
            Link("Guide ↗", destination: FoldHelp.url("site-maintenance"))
          }
          Button("Refresh") { state.refresh(m) }.disabled(state.syncing)
        }
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(18)
      Divider()
      if let a = state.audit {
        if !state.changes.isEmpty {
          review(a)
        } else {
          HStack(spacing: 0) {
            rail(a).frame(width: 174)
            Divider()
            VStack(alignment: .leading, spacing: 14) {
              if state.page != .google { filters(a) }
              switch state.page {
              case .health: health(a)
              case .search: editor(a)
              case .links: LinkNeighborhood(state: state, a: a, look: look, open: open)
              case .map: FreshnessGrid(state: state, a: a, look: look, open: open)
              case .calendar: EditorialCalendar(state: state, a: a, look: look, open: open)
              case .google: PerformanceView(state: state, look: look, open: open)
              }
            }.padding(18).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
          }
        }
      } else {
        Spacer()
      }
      if !state.message.isEmpty {
        Divider()
        HStack {
          Text(state.message).textSelection(.enabled)
          Spacer()
          Button("Dismiss") { state.message = "" }
        }.padding(12)
      }
    }
    .frame(
      width: min(1060, (NSScreen.main?.visibleFrame.width ?? 1180) - 60),
      height: min(700, (NSScreen.main?.visibleFrame.height ?? 850) - 92)
    )
    .buttonStyle(.foldSecondary).background(look.canvas).foregroundStyle(look.text).tint(
      look.accent
    )
    .preferredColorScheme(look == .midnight ? .dark : .light)
    .sheet(item: $state.conversation) { context in
      MaintenanceChat(context: context, provider: provider, look: look, prepare: { posts, instructions, engine in
        state.preview(preselect: false) {
          try await SiteBatch.rewrite(posts, instruction: instructions, provider: engine)
        }
      })
    }
    .onAppear {
      state.page = m.maintenance ?? .health
      state.refresh(m)
    }
    .onDisappear {
      state.cancel()
      state.syncTask?.cancel()
    }
    .onChange(of: state.filter) { state.updateRows() }
    .onChange(of: state.find) { old, new in
      var previous = old
      previous.replacement = new.replacement
      if previous != new { state.updateRows() }
    }
    .onChange(of: state.changes.first?.id) { reviewIndex = 0 }
    .alert("Send \(state.checked.count) posts to \(provider.rawValue)?", isPresented: $reviewingAI)
    {
      Button("Cancel", role: .cancel) {}
      Button("Send for review") {
        guard let a = state.audit else { return }
        let posts = state.checked.sorted().map { a.posts[$0] }
        let prompt = instruction
        let engine = provider
        state.preview { try await SiteBatch.rewrite(posts, instruction: prompt, provider: engine) }
      }
    } message: {
      Text(
        "One request per post, sent one at a time. Each contains your instruction and the full Markdown body. Review the changes before applying."
      )
    }
  }
  func open(_ i: Int) {
    guard let a = state.audit, m.site == a.site,
      let p = m.posts.first(where: { $0.path == a.posts[i].path })
    else { return }
    dismiss()
    m.open(p)
  }
  func rail(_ a: SiteAudit) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 5) {
        ForEach(MaintenancePage.allCases) { page in
          Button {
            state.page = page
            if page != .search { state.find = SiteFind() }
          } label: {
            Label(page.rawValue, systemImage: page.icon).frame(
              maxWidth: .infinity, alignment: .leading
            )
            .padding(9).background(
              page == state.page ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 7)
            )
            .contentShape(Rectangle())
          }.buttonStyle(.plain).actionPointer()
        }
        Divider().padding(.vertical, 8)
        Text("Smart folders").font(.headline).padding(.horizontal, 8)
        ForEach(state.prefs.folders) { f in
          HStack {
            Button(f.name) { state.browse(f) }.buttonStyle(.plain).lineLimit(2)
            Spacer()
            Button {
              state.prefs.folders.removeAll { $0.id == f.id }
              state.savePrefs()
            } label: {
              Image(systemName: "minus.circle")
            }.buttonStyle(.plain).help("Remove smart folder")
          }.padding(6)
        }
        TextField("Folder name", text: $folderName)
        Button("Save filters") {
          var f = state.filter
          f.name = folderName
          f.id = UUID()
          state.prefs.folders.append(f)
          state.savePrefs()
          folderName = ""
        }.disabled(folderName.trimmingCharacters(in: .whitespaces).isEmpty)
        Text("Saves the top two rows of filters.").font(.caption).foregroundStyle(look.subtle)
      }.padding(10)
    }.background(look.rail)
  }
  func menu(_ label: String, _ values: [String], _ selection: Binding<String>) -> some View {
    Menu {
      Button("All") { selection.wrappedValue = "" }
      ForEach(values, id: \.self) { value in Button(value) { selection.wrappedValue = value } }
    } label: {
      Text(selection.wrappedValue.isEmpty ? label : String(selection.wrappedValue.prefix(16)))
    }.foldMenu()
  }
  func filters(_ a: SiteAudit) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Menu {
          Button("All posts") { state.filter.flag = nil }
          ForEach(HealthFlag.allCases, id: \.self) { flag in
            Button(flag.rawValue) { state.filter.flag = flag }
          }
        } label: {
          Text(state.filter.flag?.rawValue ?? "All posts")
        }.foldMenu()
        menu("Topic", state.topics, $state.filter.topic)
        menu("Author", state.authors, $state.filter.author)
        menu("Folder", state.folders, $state.filter.folder)
        Spacer()
        Button("Reset") { state.browse(page: state.page) }
      }
      HStack {
        TextField("Filter by text in the file", text: $state.filter.query)
        if let age = state.filter.age, FreshnessGrid.labels.indices.contains(age) {
          Text(FreshnessGrid.labels[age])
        }
        Text("\(state.shown.count) of \(a.posts.count)").foregroundStyle(look.subtle)
      }
    }
  }
  func health(_ a: SiteAudit) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 14) {
        Text("What needs attention?").font(.title2.bold())
        Text(
          "Choose a check to review the matching posts. Dates and links come from the folders in this library."
        ).foregroundStyle(look.subtle)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 175))], spacing: 10) {
          ForEach(HealthFlag.allCases, id: \.self) { flag in
            let hits = state.totals[flag, default: 0]
            Button {
              var f = state.filter
              f.flag = flag
              state.browse(f)
            } label: {
              VStack(alignment: .leading, spacing: 6) {
                Text("\(hits)").font(.title.bold()).foregroundStyle(look.accent)
                Text(flag.rawValue)
              }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .background(look.rail, in: RoundedRectangle(cornerRadius: 10))
            }.buttonStyle(.plain).actionPointer()
          }
        }
        if !state.priorityRows.isEmpty { Text("Review first by estimated impact").font(.headline) }
        ForEach(state.priorityRows, id: \.self) { i in
          Button {
            state.focus = i
            state.page = .search
          } label: {
            HStack {
              Text(a.posts[i].title).lineLimit(1)
              Spacer()
              Text(state.reasons[i] ?? "").font(.callout).foregroundStyle(look.subtle)
            }
          }.buttonStyle(.plain).padding(6)
        }
      }
    }
  }
  func editor(_ a: SiteAudit) -> some View {
    VStack(spacing: 10) {
      HStack {
        TextField("Find", text: $state.find.query)
        Picker("Mode", selection: $state.find.mode) {
          ForEach(FindMode.allCases, id: \.self) { Text($0.rawValue) }
        }.labelsHidden().fixedSize()
        if state.find.mode != .words {
          Picker("In", selection: $state.find.scope) {
            ForEach(FindScope.allCases, id: \.self) { Text($0.rawValue) }
          }.fixedSize()
          Toggle("Match case", isOn: $state.find.exact)
        }
      }
      HStack {
        Button("Select results") { state.checked = Set(state.shown) }
        Button("Clear") { state.checked = [] }
        Text("\(state.checked.count) selected")
        TextField("Exclude paths containing…", text: $state.find.excluding)
      }
      HStack(spacing: 12) {
        List(state.shown, id: \.self) { i in
          HStack {
            Toggle(
              "Select \(a.posts[i].title)",
              isOn: Binding(
                get: { state.checked.contains(i) },
                set: { value in
                  if value { state.checked.insert(i) } else { state.checked.remove(i) }
                })
            ).labelsHidden()
            Button {
              state.focus = i
            } label: {
              Text(a.posts[i].title).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }.buttonStyle(.plain)
          }.padding(6).background(
            state.focus == i ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
        }.listStyle(.plain)
        ScrollView {
          if let i = state.focus {
            PostChecks(state: state, a: a, i: i, look: look, open: open).id(i)
          } else {
            Text("No matching posts")
          }
        }.frame(maxWidth: .infinity)
      }
      HStack {
        Picker("Action", selection: $bulk) {
          ForEach(["Replace", "Add intro", "AI edit"], id: \.self) { Text($0) }
        }.labelsHidden().fixedSize()
        if bulk == "Replace" {
          TextField("Replace with", text: $state.find.replacement)
        } else if bulk == "Add intro" {
          TextField("Markdown to insert", text: $insert)
        } else {
          TextField("Instructions for up to 10 posts", text: $instruction)
        }
        Button("Preview") {
          let rows = state.checked.sorted()
          let request = state.find
          let intro = insert
          if bulk == "AI edit" {
            reviewingAI = true
          } else if bulk == "Add intro" {
            state.preview {
              rows.map {
                let p = a.posts[$0]
                return SiteEdit(source: p, text: p.meta + intro + "\n\n" + p.body)
              }
            }
          } else {
            state.preview { try request.run(a, rows: rows, replace: true).1 }
          }
        }.buttonStyle(.foldPrimary).disabled(
          state.checked.isEmpty || state.shown.isEmpty || state.busy
            || (bulk == "Replace" && (state.find.mode == .words || state.find.query.isEmpty))
            || (bulk == "Add intro" && insert.isEmpty)
            || (bulk == "AI edit" && (instruction.isEmpty || state.checked.count > 10)))
      }
    }
  }
  func review(_ a: SiteAudit) -> some View {
    VStack {
      HStack {
        Text("Review drafts").font(.title2.bold())
        Spacer()
        Button("Select all") { state.approved = Set(state.changes.map(\.id)) }
        Button("Clear") { state.approved = [] }
      }
      HStack {
        List(state.changes.indices, id: \.self) { i in
          let edit = state.changes[i]
          HStack {
            Toggle(
              "Include \(edit.id)",
              isOn: Binding(
                get: { state.approved.contains(edit.id) },
                set: { include in
                  if include {
                    state.approved.insert(edit.id)
                  } else {
                    state.approved.remove(edit.id)
                  }
                })
            ).labelsHidden()
            Button(edit.source.title) { reviewIndex = i }.lineLimit(2).buttonStyle(.plain)
          }.padding(5).background(reviewIndex == i ? look.selection : .clear)
        }.frame(width: 260)
        if state.changes.indices.contains(reviewIndex) {
          let item = state.changes[reviewIndex]
          VStack(alignment: .leading) {
            Text(item.id).font(.headline)
            let original = m.posts.first(where: { $0.id == item.id })?.text ?? ""
            let stamped = ModifiedDate.stamp(item.text, base: original, site: a.site, path: item.id)
            DiffView(before: item.source.text, after: stamped).id(item.id)
          }.frame(maxWidth: .infinity)
        }
      }
      HStack {
        Button("Back") { state.changes = [] }
        Spacer()
        Text(
          a.site.offline
            ? "Save to this Mac." : "Fold updates modified dates as usual. Publish with ⌘P."
        ).foregroundStyle(look.subtle)
        if state.approved.count > 100 {
          Text("Select up to 100 posts").foregroundStyle(look.accent)
        }
        Button("Apply \(state.approved.count) to drafts") {
          do {
            try m.applySiteEdits(
              state.changes.filter { state.approved.contains($0.id) }, site: a.site)
            state.message = "Updated \(state.approved.count) local drafts."
            state.refresh(m)
          } catch { state.message = error.localizedDescription }
        }.buttonStyle(.foldPrimary).disabled(state.approved.isEmpty || state.approved.count > 100)
      }
    }.padding()
  }
}

struct PostChecks: View {
  @ObservedObject var state: MaintenanceState
  let a: SiteAudit
  let i: Int
  let look: Look
  let open: (Int) -> Void
  @State private var opinion = ""
  @State private var check = false
  var body: some View {
    let f = a.facts[i]
    let key = MaintenanceState.claimKey(a, i)
    VStack(alignment: .leading, spacing: 10) {
      Text(a.posts[i].title).font(.headline)
      Text(a.posts[i].id).textSelection(.enabled)
      Text("\(f.count) words · \(max(f.date,f.modified))").foregroundStyle(look.subtle)
      Button("Open post") { open(i) }
      Text(
        a.flags[i].filter { $0 != .claims || !state.prefs.dismissed.contains(key) }.map(\.rawValue)
          .sorted().joined(separator: " · ")
      ).foregroundStyle(look.accent)
      if !a.missing[i].isEmpty {
        Text(a.missing[i].joined(separator: "\n")).textSelection(.enabled)
      }
      ForEach(a.related[i], id: \.self) { j in
        Button("Open related post · " + a.posts[j].title) { open(j) }
        Text(Set(f.terms).intersection(a.facts[j].terms).sorted().joined(separator: ", "))
      }
      if !f.examples.isEmpty {
        Text("Claims to verify").font(.headline)
        Text(f.examples.joined(separator: "\n\n")).textSelection(.enabled)
        Button(state.prefs.dismissed.contains(key) ? "Restore flags" : "Mark checked") {
          if !state.prefs.dismissed.insert(key).inserted { state.prefs.dismissed.remove(key) }
          state.savePrefs()
          state.updateRows()
        }
        if let port = Decider.port(a.site) {
          Button("Ask Decider locally") { check = true }.disabled(check)
            .task(id: check) {
              guard check else { return }
              defer { check = false }
              do {
                opinion = try await Decider.shared.reviewChoice(
                  port, f.examples.joined(separator: "\n"),
                  "Which part most needs a freshness check? Do not verify facts.",
                  ["Dates", "Statistics", "Prices", "No obvious issue"]
                ).label
              } catch { opinion = error.localizedDescription }
            }
          Text(opinion)
        }
      }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
