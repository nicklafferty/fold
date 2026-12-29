import Security
import SwiftUI

extension MaintenanceState {
  func restoreReport() {
    report = nil
    guard let folder = audit?.folder, !prefs.property.isEmpty else { return }
    let property = prefs.property
    syncTask = Task {
      let cached = await Task.detached(priority: .utility) {
        try? JSONDecoder().decode(
          SearchReport.self, from: Data(contentsOf: folder.appendingPathComponent("traffic.json")))
      }.value
      guard !Task.isCancelled, property == prefs.property else { return }
      if cached?.property == property { report = cached }
      if report?.fresh != true { fetch(property, prefs.service) }
    }
  }
  func disconnect() {
    syncTask?.cancel()
    clearLogin()
    syncing = false
    googleStatus = ""
    report = nil
    if let folder = audit?.folder {
      try? FileManager.default.removeItem(at: folder.appendingPathComponent("traffic.json"))
    }
    if let folder = audit?.folder {
      let service = SearchPerformance.own + "." + folder.lastPathComponent
      let status = SecItemDelete(SearchPerformance.key(service) as CFDictionary)
      if status != errSecSuccess && status != errSecItemNotFound {
        googleStatus = "Couldn’t remove the Fold login from Keychain."
      }
    }
    prefs.property = ""
    prefs.service = ""
    savePrefs()
  }
  func signIn(client: GoogleLogin.Client.Installed? = nil) {
    guard let folder = audit?.folder, !syncing else { return }
    syncTask?.cancel()
    clearLogin()
    syncing = true
    googleStatus = client == nil ? "Reading saved login…" : "Continue in your browser…"
    syncTask = Task {
      do {
        let credentials: SearchPerformance.Credentials
        if let client {
          credentials = try await GoogleLogin.connect(client)
        } else {
          credentials = try await SearchPerformance.credentialsAsync(SearchPerformance.editorial)
        }
        try Task.checkCancellation()
        googleStatus = "Finding your Search Console properties…"
        let values = try await SearchPerformance.properties(credentials)
        try Task.checkCancellation()
        pendingGoogle = credentials
        pendingService =
          client == nil
          ? SearchPerformance.editorial : SearchPerformance.own + "." + folder.lastPathComponent
        properties = values
        googleStatus = ""
      } catch { if !Task.isCancelled { googleStatus = error.localizedDescription } }
      if !Task.isCancelled { syncing = false }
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
        let value: SearchReport
        if let credentials = pendingGoogle {
          guard properties.contains(property), service == pendingService else {
            throw Failure("Choose a property again.")
          }
          value = try await SearchPerformance.query(
            property: property, c: credentials, now: Date(), transport: SearchPerformance.send)
          try Task.checkCancellation()
          if service != SearchPerformance.editorial {
            try SearchPerformance.store(credentials, service: service)
          }
          clearLogin()
        } else {
          value = try await SearchPerformance.read(property: property, service: service)
        }
        try Task.checkCancellation()
        report = value
        prefs.property = property
        prefs.service = service
        savePrefs()
        let data = try await Task.detached { try JSONEncoder().encode(value) }.value
        try Task.checkCancellation()
        try data.write(to: folder.appendingPathComponent("traffic.json"), options: .atomic)
        googleStatus = ""
      } catch { if !Task.isCancelled { googleStatus = error.localizedDescription } }
      if !Task.isCancelled { syncing = false }
    }
  }
}

extension SearchReport {
  var fresh: Bool { (0..<86400).contains(-fetched.timeIntervalSinceNow) }
}
struct PerformanceView: View {
  @ObservedObject var state: MaintenanceState
  let look: Look
  let open: (Int) -> Void
  @State var property = ""
  func login(replace: Bool = false) {
    let key = SearchPerformance.own + ".desktop"
    if !replace, let saved = try? SearchPerformance.credentials(key) {
      state.signIn(client: .init(client_id: saved.client_id, client_secret: saved.client_secret))
      return
    }
    let panel = NSOpenPanel()
    panel.title = "Choose your Google Desktop app client JSON"
    panel.allowedContentTypes = [.json]
    guard panel.runModal() == .OK, let url = panel.url else { return }
    guard let data = try? Data(contentsOf: url),
      let client = try? JSONDecoder().decode(GoogleLogin.Client.self, from: data).installed,
      client.client_id.hasSuffix(".apps.googleusercontent.com"), !client.client_secret.isEmpty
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
  @State var filter = "Lost clicks"
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack {
        Text("Google Search Console").font(.title2.bold())
        Spacer()
        Link("Setup guide ↗", destination: FoldHelp.url("search-console"))
      }
      if state.syncing {
        HStack {
          ProgressView().controlSize(.small)
          Button("Cancel") {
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
          "Sign in to pick a property. Fold reads clicks and queries, saves the report on this Mac and checks for updates daily when you open Maintenance."
        )
        HStack {
          Button("Sign in with Google") { login() }.buttonStyle(.foldPrimary)
          Button("Use editorial OS login") { state.signIn() }
        }
        Text(
          "First time? Import a Desktop app client once. Fold remembers the client in Keychain for other sites."
        ).foregroundStyle(look.subtle)
        HStack {
          Button("Import Google client…") { login(replace: true) }
          Link(
            "Google Cloud clients ↗",
            destination: URL(string: "https://console.cloud.google.com/auth/clients")!)
        }
      } else {
        HStack {
          Text(state.prefs.property)
          Spacer()
          Button("Refresh") { state.fetch(state.prefs.property, state.prefs.service) }
          Button("Disconnect") { state.disconnect() }
        }
      }
      if !state.googleStatus.isEmpty { Text(state.googleStatus).foregroundStyle(look.accent) }
      if let report = state.report {
        Text("90 days through \(report.end) vs. previous 90 days · \(report.pages.count) URLs")
        if report.limited { Text("Google returned the row limit. Some results may be missing.") }
        Picker("Show", selection: $filter) {
          ForEach(
            ["Lost clicks", "Low CTR", "Ranks 4 to 10", "Shared searches", "All"], id: \.self
          ) { Text($0) }
        }.pickerStyle(.segmented)
        if filter == "Low CTR" { Text("At least 100 impressions and under 2% click-through.") }
        let pages = report.pages.filter { p in
          switch filter {
          case "Lost clicks": return p.loss > 0
          case "Low CTR": return p.lowCTR
          case "Ranks 4 to 10": return !p.queries.isEmpty
          case "Shared searches": return !p.shared.isEmpty
          default: return true
          }
        }
        if pages.isEmpty {
          Text("No matching pages.")
        } else {
          Button("Ask about results") {
            state.conversation = AuditContext(
              report, pages: pages, audit: state.audit, index: state.routes)
          }
        }
        List(pages, id: \.path) { p in
          VStack(alignment: .leading, spacing: 5) {
            if let i = state.routes[p.path], i >= 0 {
              Button(p.path) { open(i) }.buttonStyle(.plain).foregroundStyle(look.accent)
            } else {
              Text(p.path).textSelection(.enabled)
            }
            Text(
              "\(p.previous) → \(p.clicks) clicks · \(p.impressions) impressions · \(Double(p.clicks)*100/Double(max(1,p.impressions)),specifier:"%.1f")% CTR"
            )
            if filter == "Shared searches" { Text(p.shared.joined(separator: "\n")) }
            if filter == "Ranks 4 to 10" { Text(p.queries.joined(separator: "\n")) }
          }.padding(.vertical, 5)
        }
      }
    }
  }
}
