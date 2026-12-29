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
  func fetch(_ input: String, _ service: String, client: URL? = nil) {
    guard let folder = audit?.folder, !syncing else { return }
    let property = input.trimmingCharacters(in: .whitespacesAndNewlines)
    syncTask?.cancel()
    syncing = true
    googleStatus = "Connecting to Google…"
    syncTask = Task {
      do {
        if let client { try await GoogleLogin.connect(client, service: service) }
        let value = try await SearchPerformance.read(property: property, service: service)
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
  @State var filter = "Lost clicks"
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Google Search Console").font(.title2.bold())
      if state.prefs.property.isEmpty && !state.syncing {
        Text(
          "Connect a read-only Google login to this site. Fold caches page and query data locally and checks for updates once a day when you open Maintenance."
        )
        TextField("sc-domain:example.com or https://example.com/", text: $property)
        HStack {
          Button("Connect with desktop client JSON…") {
            let panel = NSOpenPanel()
            panel.allowedContentTypes = [.json]
            guard panel.runModal() == .OK, let url = panel.url, let folder = state.audit?.folder
            else { return }
            state.fetch(
              property, SearchPerformance.own + "." + folder.lastPathComponent, client: url)
          }.buttonStyle(.foldPrimary)
          Button("Use editorial OS Keychain login") {
            state.fetch(property, SearchPerformance.editorial)
          }
        }.disabled(property.isEmpty)
        Text(
          "Use a Google desktop OAuth client with the Search Console API enabled, or reuse the read-only login saved by editorial OS on this Mac."
        ).foregroundStyle(look.subtle)
      } else {
        HStack {
          Text(state.prefs.property)
          Spacer()
          if !state.syncing {
            Button("Refresh") { state.fetch(state.prefs.property, state.prefs.service) }
          }
          Button(state.prefs.property.isEmpty ? "Cancel" : "Disconnect") { state.disconnect() }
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
        if pages.isEmpty { Text("No matching pages.") }
        else {
          Button("Ask about results") { state.conversation = AuditContext(report,pages:pages) }
        }
        List(pages, id: \.path) { p in
          VStack(alignment: .leading, spacing: 5) {
            if let i = state.routes[PageFacts.path(p.path)], i >= 0 {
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
