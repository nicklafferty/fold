import Foundation

enum MaintenanceTests {
  @MainActor static func run() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let m = Model()
    m.store = Store(root: root)
    let site = Site.all[0]
    m.site = site
    let folder = AuditDB.folder(m.store, site)
    precondition(folder != AuditDB.folder(m.store, Site.all[1]))
    let p = Post(
      "content/blog/tips.md",
      "---\ntitle: Search marketing guide\nauthor: Lea\ndate: 2020-04-01\n---\nToday 25% use café. [guide](/blog/other/#top) [missing](/not-here/) 🌐\n"
    )
    let q = Post(
      "content/blog/other.md",
      "+++\ntitle = \"Search marketing research\"\npubDate = \"2099-01-01T09:00:00Z\"\n+++\nSee [outside](https://example.com/).\n"
    )
    let a = try SiteAudit([p, q], site: site, folder: folder)
    precondition(a.updates == 2 && a.flags[0].isSuperset(of: [.old, .claims, .broken, .similar]))
    precondition(
      a.flags[1].contains(.scheduled) && a.inbound[1] == [0] && a.missing[0] == ["/not-here/"])
    let cached = try SiteAudit([p, q], site: site, folder: folder)
    precondition(cached.updates == 0 && cached.counts == a.counts)
    let db = try AuditDB(folder)
    let hits = try db.search("cafe")
    precondition(hits == [p.id])
    let f = SavedFilter(name: "Needs review", flag: .old, author: "Lea")
    try MaintenancePrefs(folders: [f]).write(folder)
    precondition(a.matching(MaintenancePrefs.load(folder).folders[0]) == [0])
    let new = try SiteBatch.move(q, to: "2099-02-20")
    precondition(new.text == q.text.replacingOccurrences(of: "2099-01-01", with: "2099-02-20"))
    do {
      _ = try SiteBatch.move(q, to: "2099-02-30")
      preconditionFailure()
    } catch {}
    let matches = try SiteFind(query: "guide", replacement: "$1", scope: .body).run(
      a, rows: [0, 1], replace: true)
    precondition(
      matches.0 == [0] && matches.1[0].text.contains("[$1]") && matches.1[0].text.hasPrefix(p.meta))
    let urls = try SiteFind(
      query: "/blog/(other)", replacement: "/news/$1", mode: .regex, scope: .urls
    ).run(a, rows: [0], replace: true)
    precondition(urls.1[0].text.contains("[guide](/news/other/#top)"))
    let excluded = try SiteFind(query: "Search", excluding: "other", scope: .header).run(
      a, rows: [0, 1], replace: false)
    precondition(excluded.0 == [0])
    m.posts = [p, q]
    try m.applySiteEdits(matches.1, site: site)
    do {
      try m.applySiteEdits([new, matches.1[0]], site: site)
      preconditionFailure()
    } catch {}
    let untouched = try m.store.draft(site, q.id)
    precondition(untouched == nil && m.dirty.contains(p.id))
    let live = try SiteAudit.load(site, m.store, m.posts, dirty: m.dirty)
    precondition(live.posts[0].text.contains("[$1]") && live.updates == 1)
    _ = try SiteAudit([Post(q.id, "replacement")], site: site, folder: folder)
    let gone = try db.search("cafe")
    let revised = try db.search("replacement")
    precondition(gone.isEmpty && revised == [q.id])
    let term = SearchReport.Row(keys: ["one", "search"], clicks: 1, impressions: 101, position: 6)
    let second = SearchReport.Row(
      keys: ["two", "search"], clicks: 4, impressions: 23, position: 13)
    let report = SearchReport.combine(
      property: "sc-domain:example.com", current: [term, second],
      prior: [.init(keys: ["one"], clicks: 15, impressions: 500, position: 4)],
      terms: [term, second], end: "2026-10-01")
    precondition(report.fresh && report.pages[0].loss == 14 && report.pages[0].lowCTR)
    precondition(
      report.pages[1].queries.isEmpty && report.pages.allSatisfy { $0.shared.count == 1 })
    precondition(GoogleLogin.code("GET /?state=test&code=ok HTTP/1.1", state: "other") == nil)
    precondition(GoogleLogin.code("GET /?state=test&code=ok HTTP/1.1", state: "test") == "ok")
    let creds = SearchPerformance.Credentials(
      client_id: "test", client_secret: "mock", refresh_token: "fixture")
    var windows = [String]()
    let response = try await SearchPerformance.query(
      property: "sc-domain:example.com", c: creds, now: Date(timeIntervalSince1970: 1_735_732_800)
    ) { request in
      if request.url?.host == "oauth2.googleapis.com" {
        return try JSONSerialization.data(withJSONObject: [
          "access_token": "fake", "scope": SearchPerformance.scope,
        ])
      }
      precondition(
        request.url?.host == "www.googleapis.com"
          && request.value(forHTTPHeaderField: "Authorization") == "Bearer fake")
      let payload = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String: Any]
      windows.append((payload["startDate"] as! String) + "/" + (payload["endDate"] as! String))
      precondition(
        (payload["dimensions"] as! [String]) == (windows.count == 3 ? ["page", "query"] : ["page"]))
      return Data("{}".utf8)
    }
    precondition(
      response.pages.isEmpty
        && windows == ["2024-10-01/2024-12-29", "2024-07-03/2024-09-30", "2024-10-01/2024-12-29"])
    do {
      _ = try await SearchPerformance.query(
        property: "sc-domain:example.com", c: creds, now: Date()
      ) { request in
        precondition(request.url?.host == "oauth2.googleapis.com")
        return Data(#"{"access_token":"fake","scope":"write"}"#.utf8)
      }
      preconditionFailure()
    } catch {}
    let links = Post("content/blog/links.md", "---\ntitle: Internal links\n---\nSome notes.")
    let tips = Post(
      "content/blog/tips.md", "We added internal links to help readers find related posts.")
    let graph = try SiteAudit([tips, links], site: site, folder: folder)
    let suggestions = try SiteBatch.links(graph, sources: [0, 1], target: 1)
    precondition(
      suggestions.count == 1 && suggestions[0].text.contains("[internal links](/blog/links/)"))
    let state = MaintenanceState()
    let scope = AuditContext(a,rows:[0],dismissed:[],report:nil)
    let chatPrompt = scope.prompt("Where first?",(1...4).map { .init(question:"Question #"+String($0),answer:"reply") })
    precondition(chatPrompt.contains(p.title) && !chatPrompt.contains(q.title) && !chatPrompt.contains("café"))
    precondition(!chatPrompt.contains("Question #1") && chatPrompt.contains("Question #2"))
    let performance = AuditContext(report,pages:[report.pages[0]])
    precondition(performance.prompt("Why?",[]).contains("15 → 1") && performance.count == 1)
    let limited = AuditContext(report,pages:Array(repeating:report.pages[0],count:50))
    precondition(limited.count == 50 && limited.records.count == 40)
    state.audit = a
    state.prefs.dismissed = [MaintenanceState.claimKey(a, 0)]
    state.browse(SavedFilter(flag: .claims))
    await state.searchTask?.value
    precondition(state.shown.isEmpty)
    state.find.query = "Today"
    state.browse(f)
    await state.searchTask?.value
    precondition(state.shown == [0] && state.totals[.claims] == nil)
    state.preview {
      try await Task.sleep(for: .milliseconds(30))
      return [new]
    }
    state.cancel()
    await state.work?.value
    precondition(state.changes.isEmpty && !state.busy)
    let ai = try await SiteBatch.rewrite([p, q], instruction: "Shorten", provider: .codex) {
      provider, input in
      precondition(
        provider == .codex && !input.contains("author: Lea") && input.contains("Shorten"))
      return "Edited."
    }
    precondition(ai.map(\.text) == [p.meta + "Edited.\n", q.meta + "Edited.\n"])
    do {
      _ = try await SiteBatch.rewrite(
        Array(repeating: p, count: 11), instruction: "Shorten", provider: .claude
      ) { _, _ in
        preconditionFailure("Unexpected AI request")
      }
      preconditionFailure()
    } catch {}
    var palette = CommandSearch()
    palette.query = "maintenance"
    precondition(palette.current == .maintenance)
    m.perform(.maintenance)
    precondition(m.maintenance == .health && !m.canSwitchSite)
    print("Maintenance checks passed")
  }
}
