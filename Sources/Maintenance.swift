import SwiftUI

enum MaintenancePage: String, CaseIterable, Identifiable {
  case health = "What to fix"
  case search = "Find & replace"
  case google = "Search Console"
  var id: String { rawValue }
  var icon: String {
    switch self {
    case .health: "heart.text.square"
    case .search: "magnifyingglass"
    case .google: "chart.line.uptrend.xyaxis"
    }
  }
}

struct MaintenancePrefs: Codable {
  var folders = [SavedFilter]()
  var dismissed = Set<String>()
  var property = ""
  var service = ""
  // Older preferences hold one active connection and no directory.
  var saved: [String: String]?
  var connections: [String: String] {
    var result = saved ?? [:]
    if !property.isEmpty { result[property] = service }
    return result
  }
  mutating func activate(_ name: String, _ key: String) {
    var all = connections
    all[name] = key
    saved = all
    property = name
    service = key
  }
  mutating func removeActive() {
    var all = connections
    all.removeValue(forKey: property)
    saved = all
    property = all.keys.sorted().first ?? ""
    service = all[property] ?? ""
  }
  static func cache(_ folder: URL, _ name: String) -> URL {
    folder.appendingPathComponent("traffic-" + AuditDB.key(name) + ".json")
  }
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
  var undoBatch: (site: Site, edits: [SiteEdit])?
  @Published var conversation: AuditContext?
  @Published var report: SearchReport? {
    didSet {
      metrics = nil
      routes = [:]
      if report != nil || oldValue != nil { updateRows() }
    }
  }
  var snippets = [Int: SiteFind.Hit]()
  @Published var skipped = Set<Int>()
  var reasons = [Int: String]()
  @Published var properties = [String]()
  var pendingGoogle: SearchPerformance.Credentials?
  var pendingService = ""
  @Published var signInLink: URL?
  func clearLogin() {
    signInLink = nil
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
    find = f.search ?? SiteFind()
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
    let skippedRows = skipped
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
          if f.flag == .scheduled { rows.sort { a.facts[$0].date < a.facts[$1].date } }
          let (matches, _, hits) = try request.run(a, rows: rows, replace: false)
          var counts = [HealthFlag: Int]()
          var ranked = [(row: Int, impact: SiteAudit.Impact)]()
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
            if skippedRows.contains(i) { continue }
            if a.related[i].isEmpty { flags.remove(.isolated) }
            let impact = SiteAudit.Impact(
              flags: flags, incoming: a.inbound[i].count, page: metrics[i])
            if impact.score > 0, ranked.count < 5 || impact.score > ranked[4].impact.score {
              ranked.append((i, impact))
              ranked.sort { $0.impact.score > $1.impact.score }
              if ranked.count > 5 { ranked.removeLast() }
            }
          }
          return (matches, counts, ranked, index, metrics, hits)
        }
        let (result, counts, ranked, index, trafficMetrics, hits) =
          try await withTaskCancellationHandler {
            try await task.value
          } onCancel: {
            task.cancel()
          }
        try Task.checkCancellation()
        snippets = hits
        totals = counts
        metrics = trafficMetrics
        routes = index
        priorityRows = ranked.map { $0.row }
        reasons = Dictionary(uniqueKeysWithValues: ranked.map { ($0.row, $0.impact.reason) })
        shown = result
        checked.formIntersection(result)
        if !result.contains(focus ?? -1) { focus = result.first }
      } catch { if !Task.isCancelled { message = error.localizedDescription } }
    }
  }
  nonisolated static func claimKey(_ a: SiteAudit, _ i: Int) -> String {
    AuditDB.key(a.posts[i].id + "\n" + a.facts[i].examples.joined(separator: "\n"))
  }
  func preview(preselect: Bool = true, _ action: @escaping @Sendable () async throws -> [SiteEdit])
  {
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
  @State private var options = false
  @State private var saving = false
  @FocusState private var searching: Bool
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
          Button {
            state.refresh(m)
          } label: {
            Image(systemName: "arrow.clockwise")
          }
          .help("Refresh library").accessibilityLabel("Refresh library").disabled(state.syncing)
        }
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }.padding(18)
      Divider()
      if let a = state.audit {
        if !state.changes.isEmpty {
          review(a)
        } else {
          VStack(alignment: .leading, spacing: 18) {
            HStack {
              ForEach(MaintenancePage.allCases) { page in
                Button {
                  if page == .google { state.page = page }
                  else { state.browse(page: page) }
                  options = false
                  searching = page == .search
                } label: {
                  Label(page.rawValue, systemImage: page.icon)
                }.buttonStyle(FoldButton(role: .secondary, selected: state.page == page))
                  .accessibilityAddTraits(state.page == page ? .isSelected : [])
              }
              Spacer()
            }
            switch state.page {
            case .health: health(a)
            case .search: editor(a)
            case .google: PerformanceView(model:m,state: state, look: look, open: open)
            }
          }.padding(22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
      } else {
        Spacer()
      }
      if !state.message.isEmpty {
        Divider()
        HStack {
          Text(state.message).textSelection(.enabled)
          Spacer()
          if let batch = state.undoBatch, batch.site == m.site, state.changes.isEmpty {
            Button("Undo last batch") {
              do {
                try m.applySiteEdits(batch.edits, site: batch.site, restoring: true)
                state.undoBatch = nil
                state.message = "Restored the previous drafts."
                state.refresh(m)
              } catch { state.message = error.localizedDescription }
            }.disabled(state.busy)
          }
          Button("Dismiss") {
            state.message = ""
            state.undoBatch = nil
          }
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
      MaintenanceChat(
        context: context, provider: provider, look: look,
        prepare: { posts, instructions, engine in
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
    .onChange(of: state.filter) {
      state.checked = []
      state.updateRows()
    }
    .onChange(of: state.find) { old, new in
      var previous = old
      previous.replacement = new.replacement
      if previous != new {
        state.checked = []
        state.updateRows()
      }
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
    guard state.page == .search, let hit = state.snippets[i], m.selected?.path == p.path,
      m.draft.text == a.posts[i].text
    else { return }
    let source = state.find.scope == .header || state.find.scope == .all
    m.navigate(source ? .source : .write)
    let session = m.session
    let expected = source ? m.draft.text : m.post.body
    Task { @MainActor in
      for _ in 0..<16 {
        try? await Task.sleep(for: .milliseconds(25))
        guard session == m.session else { return }
        if let view = m.editor, view.window != nil, view.string.utf8.elementsEqual(expected.utf8) {
          view.setSelectedRange(hit.range)
          view.scrollRangeToVisible(hit.range)
          return
        }
      }
    }
  }
  func menu(_ label: String, _ values: [String], _ selection: Binding<String>) -> some View {
    Menu {
      Button("All") { selection.wrappedValue = "" }
      ForEach(values, id: \.self) { value in Button(value) { selection.wrappedValue = value } }
    } label: {
      Text(selection.wrappedValue.isEmpty ? label : String(selection.wrappedValue.prefix(16)))
    }.foldMenu()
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
            ).toggleStyle(FoldToggle(iconOnly: true))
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
            let inverse = try m.applySiteEdits(
              state.changes.filter { state.approved.contains($0.id) }, site: a.site)
            state.undoBatch = (a.site, inverse)
            state.message = "Updated \(state.approved.count) local drafts."
            state.refresh(m)
          } catch { state.message = error.localizedDescription }
        }.buttonStyle(.foldPrimary).disabled(state.approved.isEmpty || state.approved.count > 100)
      }
    }.padding()
  }
}

extension MaintenanceView {
  func ask(_ a: SiteAudit, _ rows: [Int]) {
    state.conversation = AuditContext(
      a, rows: rows, dismissed: state.prefs.dismissed, report: state.report, metrics: state.metrics)
  }
  func health(_ a: SiteAudit) -> some View {
    HStack(alignment: .top, spacing: 24) {
      VStack(alignment: .leading, spacing: 14) {
        HStack {
          Text("Start here").font(.title.bold())
          Spacer()
          if !state.skipped.isEmpty {
            Button("Show skipped") {
              state.skipped = []
              state.updateRows()
            }
          }
          if !state.priorityRows.isEmpty {
            Button("Ask about these posts") { ask(a, state.priorityRows) }
          }
        }
        if state.priorityRows.isEmpty {
          ContentUnavailableView(
            "Nothing urgent", systemImage: "checkmark.circle",
            description: Text(
              "Choose a check or connect Search Console to look for more opportunities."))
        } else {
          ScrollView {
            LazyVStack(spacing: 10) {
              ForEach(state.priorityRows, id: \.self) { i in
                FindingRow(state: state, a: a, i: i, look: look, open: open, ask: { ask(a, [i]) })
                  .id(a.posts[i].id)
              }
            }
          }
        }
      }.frame(maxWidth: .infinity)
      VStack(alignment: .leading, spacing: 14) {
        Text("Review by issue").font(.headline)
        ForEach([HealthFlag.broken, .claims, .isolated, .scheduled, .old], id: \.self) { flag in
          let count = state.totals[flag, default: 0]
          Button {
            state.browse(SavedFilter(flag: flag))
            options = true
          } label: {
            HStack {
              Text(flag.rawValue)
              Spacer()
              Text(count.formatted()).monospacedDigit().foregroundStyle(look.accent)
              Image(systemName: "chevron.right").font(.caption).foregroundStyle(look.subtle)
            }.contentShape(Rectangle())
          }.buttonStyle(.plain).disabled(count == 0)
        }
        Divider()
        Text("\(a.posts.count) posts checked").font(.headline)
        if let report = state.report {
          Text(report.property).lineLimit(2)
          Text("Search data through " + report.end).foregroundStyle(look.subtle)
        } else {
          Text("Connect Search Console to prioritize posts that lost traffic.").foregroundStyle(
            look.subtle)
        }
      }.padding(18).frame(width: 248, alignment: .leading).background(
        look.rail, in: RoundedRectangle(cornerRadius: 14))
    }
  }

  func searchOptions(_ a: SiteAudit) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Picker("Match", selection: $state.find.mode) {
          ForEach(FindMode.allCases, id: \.self) { Text($0.rawValue) }
        }.fixedSize()
        if state.find.mode != .words {
          Picker("In", selection: $state.find.scope) {
            ForEach(FindScope.allCases, id: \.self) { Text($0.rawValue) }
          }.fixedSize()
          Toggle("Match case", isOn: $state.find.exact)
        }
        TextField("Exclude paths containing…", text: $state.find.excluding)
      }
      HStack {
        Menu {
          Button("All posts") { state.filter.flag = nil }
          ForEach([HealthFlag.broken, .claims, .isolated, .scheduled, .old], id: \.self) { flag in
            Button(flag.rawValue) { state.filter.flag = flag }
          }
        } label: {
          Text(state.filter.flag?.rawValue ?? "All posts")
        }.foldMenu()
        if state.topics.count > 1 { menu("Topic", state.topics, $state.filter.topic) }
        if state.authors.count > 1 { menu("Author", state.authors, $state.filter.author) }
        if state.folders.count > 1 { menu("Folder", state.folders, $state.filter.folder) }
        Spacer()
        Button("Reset") { state.browse() }
        Button("Save search") { saving = true }.popover(isPresented: $saving) {
          HStack {
            TextField("Search name", text: $folderName)
            Button("Save") {
              var f = state.filter
              f.name = folderName
              f.id = UUID()
              f.search = state.find
              f.search?.replacement = ""
              state.prefs.folders.append(f)
              state.savePrefs()
              folderName = ""
              saving = false
            }.disabled(folderName.trimmingCharacters(in: .whitespaces).isEmpty)
          }.frame(width: 300).padding()
        }
      }
    }
  }

  func editor(_ a: SiteAudit) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 12) {
        Image(systemName: "magnifyingglass").foregroundStyle(look.accent)
        TextField("Find a phrase or link across \(a.posts.count) posts", text: $state.find.query)
          .textFieldStyle(.plain).font(.title3).focused($searching)
          .onSubmit { if let i = state.focus, state.shown.contains(i) { open(i) } }
          .onKeyPress(.downArrow) { step(1) }
          .onKeyPress(.upArrow) { step(-1) }
        if !state.find.query.isEmpty {
          Button {
            state.find.query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }
          .buttonStyle(.plain).accessibilityLabel("Clear search")
        }
        Button(options ? "Hide options" : "Options") { options.toggle() }
        if !state.prefs.folders.isEmpty {
          Menu("Saved") {
            ForEach(state.prefs.folders) { f in
              Button(f.name) {
                state.browse(f)
                options = true
              }
            }
            Divider()
            Menu("Remove") {
              ForEach(state.prefs.folders) { f in
                Button(f.name) {
                  state.prefs.folders.removeAll { $0.id == f.id }
                  state.savePrefs()
                }
              }
            }
          }.foldMenu()
        }
      }.padding(12).background(look.rail, in: RoundedRectangle(cornerRadius: 12))
      if options { searchOptions(a) }
      if state.find.query.isEmpty && state.filter.flag == nil && state.filter.topic.isEmpty
        && state.filter.author.isEmpty && state.filter.folder.isEmpty && state.filter.query.isEmpty
        && state.filter.age == nil
      {
        ContentUnavailableView(
          "What would you like to change?", systemImage: "text.magnifyingglass",
          description: Text(
            "Find an old product name or a moved URL. Review each change before saving local drafts."
          ))
      } else if state.shown.isEmpty {
        ContentUnavailableView(
          "No matching posts", systemImage: "magnifyingglass",
          description: Text("Try fewer words or reset the search options."))
      } else {
        HStack {
          if !state.snippets.isEmpty {
            Text("\(state.snippets.values.reduce(0) { $0 + $1.count }) matches in").foregroundStyle(
              look.subtle)
          }
          Text("\(state.shown.count) posts").font(.headline)
          Spacer()
          Button(
            state.checked.count == state.shown.count
              ? "Clear selection" : "Select all \(state.shown.count)"
          ) {
            state.checked = state.checked.count == state.shown.count ? [] : Set(state.shown)
          }
          if !state.checked.isEmpty {
            Button("Ask about selection") { ask(a, state.checked.sorted()) }
          }
        }
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 6) {
              ForEach(state.shown, id: \.self) { i in
                HStack(alignment: .top, spacing: 12) {
                  Toggle(
                    "Select " + a.posts[i].title,
                    isOn: Binding(
                      get: { state.checked.contains(i) },
                      set: { yes in
                        if yes { state.checked.insert(i) } else { state.checked.remove(i) }
                      })
                  ).toggleStyle(FoldToggle(iconOnly: true)).padding(.top, 2)
                  if let hit = state.snippets[i] {
                    Button {
                      open(i)
                    } label: {
                      VStack(alignment: .leading, spacing: 7) {
                        Text(a.posts[i].title).font(.headline)
                        Text(hit.before + hit.match + hit.after).lineLimit(3).foregroundStyle(
                          look.subtle)
                        Text("\(hit.count) ×  " + String(hit.match.prefix(72))).foregroundStyle(
                          look.accent
                        ).lineLimit(1)
                      }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                  } else {
                    FindingRow(
                      state: state, a: a, i: i, look: look, open: open, ask: { ask(a, [i]) })
                  }
                }.padding(12).background(
                  state.focus == i ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 10)
                ).id(i)
              }
            }
          }.onChange(of: state.focus) { _, i in if let i { proxy.scrollTo(i) } }
        }
        if !state.checked.isEmpty {
          Divider()
          HStack {
            Text("\(state.checked.count) selected").font(.headline)
            Picker("Action", selection: $bulk) {
              Text("Replace").tag("Replace")
              Text("AI edit").tag("AI edit")
            }.labelsHidden().fixedSize()
            if bulk == "Replace" {
              TextField("Replace with (empty removes matches)", text: $state.find.replacement)
            } else {
              TextField("Instructions for up to 10 posts", text: $instruction)
            }
            Button("Review \(state.checked.count) drafts") {
              let rows = state.checked.sorted()
              let request = state.find
              if bulk == "AI edit" {
                reviewingAI = true
              } else {
                state.preview { try request.run(a, rows: rows, replace: true).1 }
              }
            }.buttonStyle(.foldPrimary).disabled(
              state.busy
                || (bulk == "Replace"
                  ? state.find.mode == .words || state.find.query.isEmpty
                  : instruction.isEmpty || state.checked.count > 10)
            )
          }
        }
      }
    }.onAppear { searching = true }
  }
  func step(_ delta: Int) -> KeyPress.Result {
    guard let j = state.shown.firstIndex(of: state.focus ?? -1) else { return .ignored }
    state.focus = state.shown[min(max(0, j + delta), state.shown.count - 1)]
    return .handled
  }
}
