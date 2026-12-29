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
    let tabs = Model()
    tabs.store = Store(root: root.appendingPathComponent("tabs"))
    tabs.posts = [p,q]
    tabs.open(p)
    tabs.draft.text += "Unsaved words"
    tabs.status = "Editing"
    var tabSearch = CommandSearch()
    tabSearch.postsOnly = true
    tabSearch.articles = [ArticleHit(q,site:site)]
    precondition(tabSearch.current == nil && tabSearch.article?.path == q.path)
    tabSearch.query = "/blog/other/"
    guard let match = tabSearch.article else { preconditionFailure("Missing tab result") }
    tabs.jump(to: match, inNewTab: true)
    tabSearch.query = "model scorecard"
    precondition(tabSearch.rows.isEmpty)
    tabs.open(p, inNewTab: true)
    precondition(tabs.tabPaths == [p.path,q.path] && tabs.draft.text.hasSuffix("Unsaved words"))
    tabs.closeTab(p.path)
    precondition(tabs.selected?.path == q.path && tabs.tabPaths == [q.path])
    tabs.open(p)
    precondition(tabs.tabPaths == [p.path])
    tabs.site = Site.all[1]
    precondition(tabs.tabPaths.isEmpty)
    let suite = UUID().uuidString
    let defaults = UserDefaults(suiteName: suite)!
    defer { defaults.removePersistentDomain(forName: suite) }
    let connections = RepositoryList(defaults: defaults)
    try connections.save([site, .notebook])
    let storage = Store(root: root.appendingPathComponent("restore"))
    try storage.save(["pins": ["A.md"], "recent": ["A.md"]], Shelf.file(.notebook))
    for file in ["A.md", "B.md", "C.md"] {
      try storage.save(Draft(base: "", text: file, isNew: true), Site.notebook.folder + "/" + file + ".json")
    }
    @MainActor func launch() async throws -> Model {
      let app = Model()
      app.connections = connections
      app.store = storage
      app.start()
      while app.busy { try await Task.sleep(for: .milliseconds(5)) }
      precondition(app.error == nil && app.site == .notebook && app.shelf.pins == ["A.md"])
      return app
    }
    defaults.set(Site.notebook.folder, forKey: "fold.lastSite")
    let first = try await launch()
    precondition(first.tabPaths == ["A.md"])
    for file in ["C.md", "B.md", "C.md"] {
      first.open(first.posts.first { $0.path == file }!, inNewTab: true)
    }
    let reopened = try await launch()
    precondition(reopened.tabPaths == ["A.md", "C.md", "B.md"] && reopened.selected?.path == "C.md")
    reopened.closeTab("A.md")
    let third = try await launch()
    precondition(third.tabPaths == ["C.md", "B.md"])
    try FileManager.default.removeItem(at: storage.root.appendingPathComponent(Site.notebook.folder + "/C.md.json"))
    let last = try await launch()
    precondition(last.tabPaths == ["B.md"] && last.selected?.path == "B.md")
    let a = try SiteAudit([p, q], site: site, folder: folder)
    precondition(a.updates == 2 && a.flags[0].isSuperset(of: [.old, .claims, .broken]))
    precondition(
      a.flags[1].contains(.scheduled) && a.inbound[1] == [0] && a.missing[0] == ["/not-here/"])
    let checkout = root.appendingPathComponent("routes")
    for file in [
      "src/pages/events/index.astro", "src/pages/newsletter/[slug].astro",
      "app/(marketing)/signup/page.tsx", "pages/contact.tsx", "content/about.md", "config.toml",
    ] {
      let url = checkout.appendingPathComponent(file)
      try FileManager.default.createDirectory(
        at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try Data().write(to: url)
    }
    try "/former /next 301\n/next /blog/other/ 302\n/loop /back 301\n/back /loop 301\n".write(
      to: checkout.appendingPathComponent("_redirects"), atomically: true, encoding: .utf8)
    let catalog = SiteRoutes.discover(checkout)
    let linked = Post(
      p.id,
      "[a](/events/?x=1) [b](/newsletter/issue/) [c](/signup) [d](/contact) [e](/former/) [f](/loop) [g](/bad) [h](/about/)"
    )
    let routed = try SiteAudit(
      [linked, q], site: site, folder: root.appendingPathComponent("route-test"), routes: catalog)
    precondition(routed.missing[0] == ["/loop", "/bad"] && routed.inbound[1] == [0])
    let sample = PageFacts(
      Post(
        p.id,
        "Save 20% for later.\nIn 2020 we paid $15/month.\n37% of respondents picked A.\nThe plan costs $23.\nGet it for a discounted rate of $59.\n[My site](https://example.org/latest/)"
      ), site)
    precondition(sample.examples.count == 2 && sample.examples[0].contains("$23"))
    let cached = try SiteAudit([p, q], site: site, folder: folder)
    precondition(cached.updates == 0 && cached.counts == a.counts)
    let db = try AuditDB(folder)
    let hits = try db.search("cafe")
    precondition(hits == [p.id])
    let f = SavedFilter(name: "Needs review", flag: .old, author: "Lea")
    try MaintenancePrefs(folders: [f]).write(folder)
    precondition(a.matching(MaintenancePrefs.load(folder).folders[0]) == [0])
    var prefs = MaintenancePrefs(property:"http://example.com/",service:"legacy")
    prefs.activate("sc-domain:example.com","second")
    try prefs.write(folder)
    var restored = MaintenancePrefs.load(folder)
    precondition(restored.connections.count == 2 && restored.service == "second")
    restored.removeActive()
    precondition(restored.property == "http://example.com/" && restored.service == "legacy")
    precondition(MaintenanceState.service(folder,"a") != MaintenanceState.service(folder,"b"))
    precondition(MaintenancePrefs.cache(folder,"a") != MaintenancePrefs.cache(folder,"b"))
    precondition(PerformanceView.suggested(Array(prefs.connections.keys),host:"example.com") == "sc-domain:example.com")
    let assignments = RepoConnections.load(Site.all,store:m.store)
    precondition(assignments[site]?.connections == prefs.connections)
    precondition(assignments[Site.all[1]]?.connections.isEmpty == true)
    let hitsWithContext = try SiteFind(query:"café").run(a,rows:[0,1],replace:false)
    precondition(hitsWithContext.2[0]?.match == "café" && hitsWithContext.2[0]?.count == 1)
    precondition(SiteAudit.Impact(flags:[.old,.short,.image],incoming:3,page:nil).score == 0)
    for removed in [DeskAction.topics,.voice,.reviewLead,.reviewVoice,.reviewSkip,.reviewTitle,.reviewCard] {
      precondition(!EmbedCatalog().supports(removed))
    }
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
    let inverse = try m.applySiteEdits(matches.1, site: site)
    do {
      try m.applySiteEdits([new, matches.1[0]], site: site)
      preconditionFailure()
    } catch {}
    let untouched = try m.store.draft(site, q.id)
    precondition(untouched == nil && m.dirty.contains(p.id))
    let live = try SiteAudit.load(site, m.store, m.posts, dirty: m.dirty)
    precondition(live.posts[0].text.contains("[$1]") && live.updates == 1)
    try m.applySiteEdits(inverse, site: site, restoring: true)
    let original = try m.linkDraft(p.id)
    precondition(original.text == p.text)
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
    var lowSample = report
    lowSample.pages.append(.init(path:"opportunity",clicks:44,previous:44,impressions:157039))
    precondition(TrafficCheck.low.rows(lowSample).first?.path == "opportunity")
    precondition(TrafficCheck.lost.rows(lowSample).first?.path == "one")
    precondition(report.fresh && report.pages[0].loss == 14 && report.pages[0].lowCTR)
    precondition(
      report.pages[1].queries.isEmpty && report.pages.allSatisfy { $0.shared.count == 1 })
    let desktop = #"{"installed":{"client_id":"test.apps.googleusercontent.com","client_secret":"example"}}"#
    precondition(GoogleLogin.Client.desktop(Data(desktop.utf8)) != nil)
    precondition(GoogleLogin.Client.desktop(Data(desktop.replacingOccurrences(of: "installed", with: "web").utf8)) == nil)
    let signIn = GoogleLogin.authorizationURL(clientID: "test", redirect: "http://127.0.0.1:54321/",
      state: "fresh", challenge: "challenge")
    let fields = Dictionary(uniqueKeysWithValues: URLComponents(url: signIn, resolvingAgainstBaseURL: false)!
      .queryItems!.map { ($0.name, $0.value ?? "") })
    precondition(signIn.scheme == "https" && signIn.host == "accounts.google.com")
    precondition(fields["scope"] == "https://www.googleapis.com/auth/webmasters.readonly")
    precondition(fields["redirect_uri"] == "http://127.0.0.1:54321/" && fields["state"] == "fresh")
    precondition(fields["code_challenge_method"] == "S256" && fields["code_challenge"] == "challenge")
    precondition(fields["client_secret"] == nil && fields["code_verifier"] == nil)
    precondition(GoogleLogin.code("GET /?state=test&code=ok HTTP/1.1", state: "other") == nil)
    precondition(GoogleLogin.code("GET /?state=test&code=ok HTTP/1.1", state: "test") == "ok")
    let creds = SearchPerformance.Credentials(
      client_id: "test", client_secret: "mock", refresh_token: "fixture")
    let properties = try await SearchPerformance.properties(creds) { req in
      if req.url?.host == "oauth2.googleapis.com" {
        return try JSONSerialization.data(withJSONObject: [
          "access_token": "test", "scope": SearchPerformance.scope,
        ])
      }
      precondition(
        req.url?.path == "/webmasters/v3/sites"
          && req.value(forHTTPHeaderField: "Authorization") == "Bearer test")
      return Data(
        #"{"siteEntry":[{"siteUrl":"sc-domain:test.org","permissionLevel":"siteOwner"},{"siteUrl":"https://test.org/","permissionLevel":"siteRestrictedUser"},{"siteUrl":"https://bad.org/","permissionLevel":"siteUnverifiedUser"}]}"#
          .utf8)
    }
    precondition(properties == ["https://test.org/", "sc-domain:test.org"])
    let problem = SearchPerformance.problem(
      SearchPerformance.tokenRequest([:]), status: 400,
      data: Data(#"{"error":"invalid_grant","error_description":"private"}"#.utf8))
    precondition(
      problem.localizedDescription.contains("expired")
        && !problem.localizedDescription.contains("private"))
    precondition(GoogleLogin.denied("GET /?state=a&error=access_denied HTTP/1.1", state: "a"))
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
    let scope = AuditContext(a, rows: [0], dismissed: [], report: nil)
    let chatPrompt = scope.prompt(
      "Where first?", (1...4).map { .init(question: "Question #" + String($0), answer: "reply") })
    precondition(
      chatPrompt.contains(p.title) && !chatPrompt.contains(q.title) && !chatPrompt.contains("café"))
    precondition(!chatPrompt.contains("Question #1") && chatPrompt.contains("Question #2"))
    let performance = AuditContext(report, pages: [report.pages[0]])
    precondition(performance.prompt("Why?", []).contains("15 → 1") && performance.count == 1)
    let limited = AuditContext(report, pages: Array(repeating: report.pages[0], count: 50))
    precondition(limited.count == 50 && limited.records.count == 40)
    state.audit = a
    let remoteFolder = AuditDB.folder(m.store, Site.all[1])
    let bytes = try JSONEncoder().encode(report)
    var savedKey = ""
    let linkedPrefs = try MaintenanceState.assign(report, data: bytes, folder: remoteFolder, editorial: false) {
      savedKey = $0
    }
    let multiple = RepoConnections.load(Site.all, store: m.store)
    precondition(PerformanceView.reusableLogin(Site.all, multiple) == savedKey)
    precondition(savedKey == MaintenanceState.service(remoteFolder, report.property))
    precondition(linkedPrefs.property == report.property && MaintenancePrefs.load(folder).connections == prefs.connections)
    let cachedReportData = try Data(contentsOf: MaintenancePrefs.cache(remoteFolder, report.property))
    precondition(cachedReportData == bytes)
    do {
      _ = try MaintenanceState.assign(report, data: bytes, folder: remoteFolder, editorial: false) { _ in
        preconditionFailure("Duplicate connection overwrote login")
      }
      preconditionFailure("Duplicate assignment accepted")
    } catch is Failure {}
    var traffic = report
    traffic.pages = [
      .init(path: "https://nicklafferty.com/blog/tips/", previous: 110),
      .init(path: "https://other.org/blog/tips/"),
    ]
    let index = a.trafficIndex(traffic)
    precondition(index.count == 1 && index[traffic.pages[0].path] == 0)
    let editScope = AuditContext(traffic, pages: traffic.pages, audit: a, index: index)
    precondition(
      editScope.candidates.map(\.id) == [p.id] && !editScope.prompt("Which?", []).contains("café"))
    let other = SearchReport(property:"https://example.com/",fetched:Date(),end:traffic.end,pages:[],limited:false)
    state.prefs.activate(other.property,"other")
    state.prefs.activate(traffic.property,"traffic")
    try JSONEncoder().encode(other).write(to:MaintenancePrefs.cache(a.folder,other.property))
    try JSONEncoder().encode(traffic).write(to:MaintenancePrefs.cache(a.folder,traffic.property))
    state.switchProperty(other.property)
    await state.syncTask?.value
    precondition(state.report?.property == other.property && state.report?.pages.isEmpty == true)
    state.switchProperty(traffic.property)
    await state.syncTask?.value
    precondition(state.report?.property == traffic.property && state.report?.pages.count == 2)
    state.report = traffic
    await state.searchTask?.value
    precondition(state.priorityRows.first == 0 && state.reasons[0]?.contains("110 fewer") == true)
    state.report = nil
    await state.searchTask?.value
    precondition(state.reasons[0]?.contains("fewer") == false)
    state.preview(preselect: false) { [new] }
    await state.work?.value
    precondition(state.changes.count == 1 && state.approved.isEmpty)
    state.changes = []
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
