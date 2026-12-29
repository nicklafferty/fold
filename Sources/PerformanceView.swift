import Security
import SwiftUI

extension MaintenanceState {
  func restoreReport() {
    report = nil
    guard let folder = audit?.folder, !prefs.property.isEmpty else { return }
    let property = prefs.property
    let cache = MaintenancePrefs.cache(folder, property)
    let legacy = folder.appendingPathComponent("traffic.json")
    syncTask = Task {
      let cached = await Task.detached(priority: .utility) { () -> SearchReport? in
        if !FileManager.default.fileExists(atPath: cache.path),
          let data = try? Data(contentsOf: legacy),
          let old = try? JSONDecoder().decode(SearchReport.self, from: data),
          old.property == property
        {
          try? FileManager.default.moveItem(at: legacy, to: cache)
          return old
        }
        return try? JSONDecoder().decode(
          SearchReport.self, from: Data(contentsOf: cache))
      }.value
      guard !Task.isCancelled, property == prefs.property else { return }
      if cached?.property == property { report = cached }
      if report?.fresh != true { fetch(property, prefs.service) }
    }
  }
  func switchProperty(_ name: String) {
    guard !syncing, let service = prefs.connections[name] else { return }
    syncTask?.cancel()
    clearLogin()
    googleStatus = ""
    prefs.activate(name, service)
    savePrefs()
    restoreReport()
  }
  func disconnect() {
    guard let folder = audit?.folder, !syncing else { return }
    let service = prefs.service
    let own = SearchPerformance.own + "." + folder.lastPathComponent
    if service == own || service == Self.service(folder, prefs.property) {
      let status = SecItemDelete(SearchPerformance.key(service) as CFDictionary)
      guard status == errSecSuccess || status == errSecItemNotFound else {
        googleStatus = "Couldn’t remove this login from Keychain."
        return
      }
    }
    syncTask?.cancel()
    clearLogin()
    googleStatus = ""
    let cache = MaintenancePrefs.cache(folder, prefs.property)
    if FileManager.default.fileExists(atPath: cache.path) {
      do { try FileManager.default.removeItem(at: cache) } catch {
        googleStatus = "Couldn’t remove the cached report."
      }
    }
    prefs.removeActive()
    savePrefs()
    restoreReport()
  }
  nonisolated static func service(_ folder: URL, _ property: String) -> String {
    SearchPerformance.own + "." + folder.lastPathComponent + "." + AuditDB.key(property)
  }
  func signIn(client: GoogleLogin.Client.Installed? = nil, reuse: String? = nil) {
    guard let folder = audit?.folder, !syncing else { return }
    syncTask?.cancel()
    clearLogin()
    syncing = true
    googleStatus = client == nil ? "Reading saved login…" : "Continue in your browser…"
    syncTask = Task {
      do {
        let credentials: SearchPerformance.Credentials
        if let client {
          credentials = try await GoogleLogin.connect(client) { [weak self] link in
            guard let self, !Task.isCancelled else { return }
            self.signInLink = link
            if let link {
              if !NSWorkspace.shared.open(link) {
                self.googleStatus = "Copy the link and open it in a browser on this Mac."
              }
            } else {
              self.googleStatus = "Finishing sign-in…"
            }
          }
        } else {
          credentials = try await SearchPerformance.credentialsAsync(
            reuse ?? SearchPerformance.editorial)
        }
        try Task.checkCancellation()
        googleStatus = "Finding your Search Console properties…"
        let values = try await SearchPerformance.properties(credentials)
        try Task.checkCancellation()
        pendingGoogle = credentials
        pendingService =
          client == nil && (reuse ?? SearchPerformance.editorial) == SearchPerformance.editorial
          ? SearchPerformance.editorial : SearchPerformance.own + "." + folder.lastPathComponent
        properties = values.filter { prefs.connections[$0] == nil }
        if properties.isEmpty {
          clearLogin()
          googleStatus = "All properties on this account are connected. Try another Google account."
        } else {
          googleStatus = ""
        }
      } catch { if !Task.isCancelled { googleStatus = error.localizedDescription } }
      if !Task.isCancelled {
        signInLink = nil
        syncing = false
      }
    }
  }
  func fetch(_ input: String, _ service: String) {
    guard let folder = audit?.folder, !syncing else { return }
    let property = input.trimmingCharacters(in: .whitespacesAndNewlines)
    syncTask?.cancel()
    syncing = true
    googleStatus = "Connecting to Google…"
    syncTask = Task {
      do {
        var destination = service
        let value: SearchReport
        if let credentials = pendingGoogle {
          guard properties.contains(property), service == pendingService else {
            throw Failure("Choose a property again.")
          }
          value = try await SearchPerformance.query(
            property: property, c: credentials, now: Date(), transport: SearchPerformance.send)
          try Task.checkCancellation()
          if service != SearchPerformance.editorial {
            destination = Self.service(folder, property)
            try SearchPerformance.store(credentials, service: destination)
          }
          clearLogin()
        } else {
          value = try await SearchPerformance.read(property: property, service: service)
        }
        try Task.checkCancellation()
        report = value
        prefs.activate(property, destination)
        savePrefs()
        let data = try await Task.detached { try JSONEncoder().encode(value) }.value
        try Task.checkCancellation()
        try data.write(to: MaintenancePrefs.cache(folder, property), options: .atomic)
        googleStatus = ""
      } catch { if !Task.isCancelled { googleStatus = error.localizedDescription } }
      if !Task.isCancelled { syncing = false }
    }
  }
}

extension SearchReport {
  var fresh: Bool { (0..<86400).contains(-fetched.timeIntervalSinceNow) }
}
struct RepoConnections: View {
  let model: Model
  let look: Look
  @Environment(\.dismiss) private var dismiss
  @State private var assignments: [Site: MaintenancePrefs] = [:]
  nonisolated static func load(_ sites: [Site], store: Store) -> [Site: MaintenancePrefs] {
    var result = [Site: MaintenancePrefs]()
    for site in sites { result[site] = MaintenancePrefs.load(AuditDB.folder(store, site)) }
    return result
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Repo connections").font(.title2.bold())
        Spacer()
        Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      Text(
        "Each site uses one active property to rank posts. Switch sites in the sidebar to manage another repo."
      ).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          ForEach(model.sites, id: \.self) { site in
            Divider()
            HStack {
              Text(model.displayName(site)).font(.headline)
              if site == model.site { Text("Current site").foregroundStyle(look.accent) }
            }
            Text(site.offline ? "Local drafts" : site.slug + " · " + site.branch).foregroundStyle(
              look.subtle
            ).textSelection(.enabled)
            if let prefs = assignments[site] {
              if prefs.connections.isEmpty {
                Text("No property connected").foregroundStyle(look.subtle)
              }
              ForEach(prefs.connections.keys.sorted(), id: \.self) { name in
                HStack {
                  Text(name).textSelection(.enabled)
                  Spacer()
                  if prefs.property == name {
                    Label("Active", systemImage: "checkmark.circle.fill").foregroundStyle(
                      look.accent)
                  }
                }
              }
            } else {
              ProgressView().controlSize(.small)
            }
          }
        }
      }
    }.padding(24).frame(width: 560, height: 450).background(look.canvas).foregroundStyle(look.text)
      .buttonStyle(.foldSecondary)
      .task {
        let sites = model.sites
        let store = model.store
        assignments = await Task.detached { Self.load(sites, store: store) }.value
      }
  }
}

struct PerformanceView: View {
  let model: Model
  @State private var connections = false
  @ObservedObject var state: MaintenanceState
  let look: Look
  let open: (Int) -> Void
  @State var property = ""
  @State private var advanced = false
  func login(replace: Bool = false) {
    property = ""
    if !replace, let client = GoogleLogin.Client.bundled {
      state.signIn(client: client)
      return
    }
    let key = SearchPerformance.own + ".desktop"
    if !replace, let saved = try? SearchPerformance.credentials(key) {
      state.signIn(client: .init(client_id: saved.client_id, client_secret: saved.client_secret))
      return
    }
    guard replace else {
      advanced = true
      state.googleStatus = "This build needs a Google Desktop client. Import one below to continue."
      return
    }
    let panel = NSOpenPanel()
    panel.title = "Choose your Google Desktop app client JSON"
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let data = try? Data(contentsOf: url),
      let client = GoogleLogin.Client.desktop(data)
    else {
      state.googleStatus =
        "Choose the JSON for a Google Desktop app, not a web client or service account."
      return
    }
    do {
      try SearchPerformance.store(
        .init(client_id: client.client_id, client_secret: client.client_secret, refresh_token: ""),
        service: key)
      state.signIn(client: client)
    } catch { state.googleStatus = error.localizedDescription }
  }
  @State private var removing = false
  var host: String? {
    guard let a = state.audit, let p = a.posts.first else { return nil }
    return PostTitle.address(p, site: a.site)?.host
  }
  static func suggested(_ list: [String], host: String?) -> String {
    guard let host else { return list.count == 1 ? list[0] : "" }
    return ["sc-domain:" + host, "https://" + host + "/", "http://" + host + "/"]
      .first(where: list.contains) ?? ""
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Search Console").font(.title.bold())
        if !model.site.offline {
          Label(model.site.slug, systemImage: "arrow.triangle.branch").foregroundStyle(look.subtle)
            .lineLimit(1).truncationMode(.middle).help(model.site.slug)
        }
        Spacer()
        Button("Repo connections") { connections = true }
          .sheet(isPresented: $connections) { RepoConnections(model: model, look: look) }
        if state.prefs.property.isEmpty {
          Link("Setup guide ↗", destination: FoldHelp.url("search-console"))
        }
      }
      if state.syncing {
        HStack {
          ProgressView().controlSize(.small)
          if let link = state.signInLink {
            Button("Copy sign-in link") {
              NSPasteboard.general.clearContents()
              if NSPasteboard.general.setString(link.absoluteString, forType: .string) {
                state.googleStatus =
                  "Link copied. Open it on this Mac within 3 minutes of starting sign-in."
              }
            }
          }
          Button("Cancel") {
            state.signInLink = nil
            state.syncTask?.cancel()
            state.syncing = false
            state.googleStatus = ""
          }
        }
      } else if !state.properties.isEmpty {
        Text(
          "Choose the property for this site. Fold reads web search data for the last two 90-day periods."
        )
        Picker("Property", selection: $property) {
          Text("Choose a property").tag("")
          ForEach(state.properties, id: \.self) { Text($0).tag($0) }
        }
        .onAppear { property = Self.suggested(state.properties, host: host) }
        HStack {
          Button("Load report") { state.fetch(property, state.pendingService) }
            .buttonStyle(.foldPrimary).disabled(!state.properties.contains(property))
          Button("Back") {
            state.clearLogin()
            property = ""
            state.googleStatus = ""
          }
        }
      } else if state.prefs.property.isEmpty {
        Text(
          "See which pages lost clicks and which searches brought readers to your site. Fold requests read-only access."
        )
        Button("Sign in with Google") { login() }.buttonStyle(.foldPrimary)
        DisclosureGroup("Other sign-in options", isExpanded: $advanced) {
          HStack {
            Button("Import Google client…") { login(replace: true) }
            Button("Use editorial OS login") { state.signIn() }
          }
        }
      } else {
        HStack {
          Menu {
            ForEach(state.prefs.connections.keys.sorted(), id: \.self) { name in
              Button {
                state.switchProperty(name)
              } label: {
                if name == state.prefs.property {
                  Label(name, systemImage: "checkmark")
                } else {
                  Text(name)
                }
              }
            }
          } label: {
            Text(state.prefs.property)
          }.foldMenu()
          Button("Add property") { state.signIn(reuse: state.prefs.service) }
          Spacer()
          Menu {
            Button("Add another Google account") { login() }
            Button("Refresh report") { state.fetch(state.prefs.property, state.prefs.service) }
            Button("Disconnect this property…", role: .destructive) { removing = true }
          } label: {
            Image(systemName: "ellipsis.circle")
          }.foldMenu().accessibilityLabel("Manage properties")
        }.confirmationDialog(
          "Disconnect " + state.prefs.property + "?", isPresented: $removing,
          titleVisibility: .visible
        ) {
          Button("Disconnect property", role: .destructive) { state.disconnect() }
        }
      }
      if !state.googleStatus.isEmpty { Text(state.googleStatus).foregroundStyle(look.accent) }
      if let report = state.report, state.properties.isEmpty, !state.syncing {
        if report.pages.isEmpty {
          ContentUnavailableView {
            Label("No search data for this property", systemImage: "chart.line.downtrend.xyaxis")
          } description: {
            Text(
              report.property.hasPrefix("http://")
                ? "This property covers HTTP only. Add the HTTPS or domain property to see traffic to secure pages."
                : "Google returned no pages for either 90-day period. Check the property and date coverage in Search Console."
            )
          }
        } else {
          TrafficResults(state: state, report: report, look: look, open: open).id(report.property)
        }
      }
    }
  }
}

enum TrafficCheck: String, CaseIterable {
  case lost = "Lost clicks"
  case low = "Low CTR"
  case rank = "Ranks 4 to 10"
  case shared = "Shared searches"
  var hint: String {
    switch self {
    case .lost: "Compare the two periods. Check the search intent before rewriting."
    case .low: "At least 100 impressions and under 2% CTR. Review your title and description."
    case .rank: "Queries close to the top three. Check whether your post answers them early."
    case .shared: "Multiple pages appear for the same search. Compare their intent before merging."
    }
  }
  func rows(_ report: SearchReport) -> [SearchReport.Page] {
    switch self {
    case .lost: report.pages.filter { $0.loss > 0 }
    case .low: report.pages.filter(\.lowCTR).sorted { $0.impressions > $1.impressions }
    case .rank:
      report.pages.filter { !$0.queries.isEmpty }.sorted { $0.impressions > $1.impressions }
    case .shared:
      report.pages.filter { !$0.shared.isEmpty }.sorted { $0.shared.count > $1.shared.count }
    }
  }
}

struct TrafficResults: View {
  @ObservedObject var state: MaintenanceState
  let report: SearchReport
  let look: Look
  let open: (Int) -> Void
  @State private var check = TrafficCheck.lost
  @State private var library = false
  @State private var query = ""
  @State private var groups = [TrafficCheck: [SearchReport.Page]]()
  var body: some View {
    let pages = (query.isEmpty ? groups[check] ?? [] : report.pages).filter { p in
      let title = state.routes[p.path].flatMap { state.audit?.posts[$0].title } ?? ""
      return (!library || state.routes[p.path] != nil)
        && (query.isEmpty || p.path.localizedCaseInsensitiveContains(query)
          || title.localizedCaseInsensitiveContains(query))
    }
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("90 days through \(report.end) vs. previous 90 days · \(report.pages.count) URLs")
        Spacer()
        if report.limited {
          Label("Partial data", systemImage: "info.circle").help(
            "Google returned its row limit. Some URLs or queries may be missing.")
        }
        Text("Synced \(Text(report.fetched,style:.relative)) ago")
      }.font(.callout).foregroundStyle(look.subtle)
      HStack(spacing: 10) {
        ForEach(TrafficCheck.allCases, id: \.self) { item in
          Button {
            query = ""
            check = item
          } label: {
            HStack {
              Text(item.rawValue)
              Spacer()
              Text((groups[item]?.count ?? 0).formatted()).font(.headline).monospacedDigit()
            }.padding(.vertical, 9)
          }.buttonStyle(FoldButton(role: .secondary, selected: item == check && query.isEmpty))
            .accessibilityAddTraits(item == check && query.isEmpty ? .isSelected : [])
        }
      }
      Text(
        query.isEmpty
          ? check.hint : "Searching all reported pages. Clear the search to return to this check."
      ).foregroundStyle(look.subtle)
      HStack {
        TextField("Filter by title or URL", text: $query).textFieldStyle(.roundedBorder)
        Toggle("In library", isOn: $library)
        Button("Ask about results") {
          state.conversation = AuditContext(
            report, pages: pages, audit: state.audit, index: state.routes)
        }.disabled(pages.isEmpty)
      }
      HStack {
        Text("Page · \(pages.count)").frame(maxWidth: .infinity, alignment: .leading)
        metric("Clicks", 134)
        metric("Change", 86)
        metric("Impressions", 108)
        metric("CTR", 72)
      }.foregroundStyle(look.subtle).font(.callout.bold()).padding(.horizontal, 12)
      Divider()
      if pages.isEmpty {
        ContentUnavailableView(
          "No matching pages", systemImage: "magnifyingglass",
          description: Text("Choose another check or clear the filters."))
      } else {
        ScrollView {
          LazyVStack(spacing: 0) {
            ForEach(pages, id: \.path) { page in
              row(page)
              Divider()
            }
          }
        }.id(check)
      }
    }.task(id: report.fetched) {
      let snapshot = report
      let next = await Task.detached {
        Dictionary(uniqueKeysWithValues: TrafficCheck.allCases.map { ($0, $0.rows(snapshot)) })
      }.value
      if !Task.isCancelled { groups = next }
    }
  }
  func metric(_ value: String, _ width: CGFloat) -> some View {
    Text(value).monospacedDigit().frame(width: width, alignment: .trailing)
  }
  func row(_ p: SearchReport.Page) -> some View {
    let rate = Double(p.clicks) * 100 / Double(max(1, p.impressions))
    let path = URL(string: p.path)?.path ?? p.path
    return VStack(alignment: .leading, spacing: 6) {
      HStack {
        VStack(alignment: .leading, spacing: 4) {
          if let i = state.routes[p.path], let a = state.audit {
            Button(a.posts[i].title) { open(i) }.font(.headline).buttonStyle(.plain)
              .foregroundStyle(look.accent).lineLimit(1)
            Text(path).font(.caption).foregroundStyle(look.subtle).lineLimit(1)
          } else {
            Text(path.isEmpty ? "/" : path).lineLimit(1).textSelection(.enabled)
            Text("Outside this library").font(.caption).foregroundStyle(look.subtle)
          }
        }.frame(maxWidth: .infinity, alignment: .leading).help(p.path)
        metric(p.previous.formatted() + " → " + p.clicks.formatted(), 134)
        metric((p.loss < 0 ? "+" : "") + (-p.loss).formatted(), 86).foregroundStyle(
          p.loss > 0 ? look.accent : look.text
        ).bold()
        metric(p.impressions.formatted(), 108)
        metric(rate > 0 && rate < 0.1 ? "<0.1%" : String(format: "%.1f%%", rate), 72)
      }
      let terms = check == .shared && query.isEmpty ? p.shared : p.queries
      if terms.count == 1 {
        Text(terms[0]).font(.callout).foregroundStyle(look.subtle).textSelection(.enabled)
      } else if !terms.isEmpty {
        DisclosureGroup(terms[0]) {
          Text(terms.dropFirst().joined(separator: "\n")).textSelection(.enabled).frame(
            maxWidth: .infinity, alignment: .leading)
        }.font(.callout).foregroundStyle(look.subtle)
      }
    }.padding(12)
  }
}
