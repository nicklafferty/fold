import CoreText
import SwiftUI
import WebKit

@main @MainActor struct Capture {
  static let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
  static let tour = CommandLine.arguments.contains("--tour")
  static let retina = CommandLine.arguments.contains("--retina")
  static let galleryLook: Look = retina ? Look(rawValue: ProcessInfo.processInfo.environment["FOLD_TOUR_THEME"] ?? "") ?? .midnight : .midnight
  static let output = root.appendingPathComponent(retina ? ".build/retina/" + galleryLook.rawValue.lowercased() : tour ? ".build/tour" : ".build/visual/actual")
  static var entries = [[String: String]]()
  static let date = Date(timeIntervalSince1970: 1_781_956_800)
  static let profile =
    "Lead with a first-hand observation. Keep the numbers next to the claim. Use short paragraphs and concrete examples."
  static let body = """
    I spent Friday looking for a post I wrote two years ago. I had to Google my own website to find it.

    That was a pretty good sign I had a problem.

    ## What I found

    I checked the internal links across 48 posts. Eleven had no incoming links. Three of those were still getting search traffic every single week.

    The first version was built quickly. I basically sorted every page by traffic and then I manually worked through the list one article at a time until I had reviewed every single recommendation.

    ## The first fix

    I started with one sentence. The best place for the link was already there, right in the middle of the second paragraph.

    **The hardest part was knowing where to look.**

    ## What changed

    I added six links and wrote down what happened. The next week, I checked the same pages again.
    """
  static func posts(_ site: Site) -> [Post] {
    let names = [
      "The posts I couldn’t find", "A field guide to internal links",
      "What changed after six edits", "Building a writing habit", "What I learned from 48 posts",
      "The case for smaller experiments", "Finding a better baseline", "The second draft",
      "How I measure search traffic", "Where readers go next", "What a citation is worth",
      "Three questions for a new reader", "My first month writing online", "The tools I kept",
      "How I review a model", "When a test goes sideways", "What we learned at demo night",
      "The workshop I wanted to attend", "Every week for a year",
      "A better question for the survey", "The other half of the experiment",
      "Notes from the field", "The version I almost shipped", "A small win for the archive",
    ]
    return names.enumerated().map { i, title in
      let slug = i == 0 ? "finding-posts" : i == 1 ? "internal-links" : "article-\(i)"
      let group = ["Writing", "AI search", "Marketing", "AI evals", "Tools", "Community"][i / 4]
      let head =
        site.personal
        ? "+++\ntitle = \"\(title)\"\ndescription = \"A field test of internal links.\"\ndate = \"2026-06-18\"\ntags = [\"\(["writing","seo","marketing","evals","tools","work"][i/4])\"]\n+++\n"
        : "---\ntitle: \"\(title)\"\ndescription: \"A field test of internal links.\"\npublishDate: 2026-06-18\nupdatedDate: 2026-06-18\nauthors: [nick]\nfeatured: false\ncategory: \(group)\n---\n"
      let link = i > 2 && i % 3 != 0 ? "\n\n[More notes](/blog/article-\(i-1)/)" : ""
      return Post(
        site.root + "blog/" + slug + ".md",
        head + (i == 0 ? "" : "On day \(i), I wrote about \(title.lowercased()).\n\n") + body + link
      )
    }
  }
  static func render<V: View>(
    _ key: String, _ title: String, _ view: V, _ w: Int, _ h: Int, look: Look = .midnight,
    engine: String = "Chat", web: Model? = nil, alert: (() -> Void)? = nil
  ) async throws {
    if retina && !["focus-write","focus-diff","evals","chat-eval-named","chat-eval-all-named","chat-images","live-astro","write-highlights","chat-quote","voice-results","site-picker","library-working","git-confirm","git-history","git-edits"].contains(key) { return }
    let look = retina ? galleryLook : look
    let scale = retina ? (w >= 1000 || w < 400 ? 2 : 3) : 1
    guard !entries.contains(where: { $0["id"] == key }) else { throw Failure("Duplicate " + key) }
    let domain = "FolioVisual." + UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.set(key == "library-topics" ? LibraryMode.topics.rawValue :
      key == "library-dates" ? LibraryMode.dates.rawValue : LibraryMode.working.rawValue,
      forKey: "fold.library.mode")
    defaults.set(276.0, forKey: "fold.library.width")
    defaults.set(look.rawValue, forKey: "folioLook")
    defaults.set(engine, forKey: "folio.link.engine")
    defaults.set(Provider.codex.rawValue, forKey: "provider")
    let content = AnyView(
      view.foldControls(look).defaultAppStorage(defaults).environment(
        \.colorScheme, look == .midnight ? .dark : .light
      ).frame(width: CGFloat(w), height: CGFloat(h)).background(look.canvas))
    let host = NSHostingView(rootView: content)
    let window = NSWindow(
      contentRect: NSMakeRect(0, 0, CGFloat(w), CGFloat(h)), styleMask: [.borderless],
      backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: look == .midnight ? .darkAqua : .aqua)
    window.contentView = host
    window.setFrameOrigin(NSPoint(x: -5000, y: 30))
    window.alphaValue = 0
    window.orderBack(nil)
    defer {
      window.orderOut(nil)
      window.contentView = nil
    }
    // Allow native focus and text field layout to settle before sampling the sheet.
    let focusSheet = ["chat-", "commands-", "new-", "art-"].contains { key.hasPrefix($0) }
    try await Task.sleep(for: .milliseconds(["setup-start","setup-address","setup-invalid","setup-ready"].contains(key) ? 1850 : key.hasPrefix("new-") ? 850 : focusSheet ? 450 : 170))
    // Exercise the same key equivalents as a first-time user in the hosted window.
    if ["setup-search-posts", "setup-editing", "setup-evals-demo"].contains(key) {
      let search = key != "setup-evals-demo"
      let letter = search ? "k" : "e"
      guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: .command,
        timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: letter,
        charactersIgnoringModifiers: letter, isARepeat: false, keyCode: search ? 40 : 14),
        window.performKeyEquivalent(with: event) else { throw Failure("Shortcut failed for " + key) }
      try await Task.sleep(for: .milliseconds(600))
    }
    if key == "setup-search-posts" {
      // Down twice then up must leave Remove AI writing highlighted while search has focus.
      for code: UInt16 in [125, 125, 126] {
        let arrow = code == 125 ? "\u{F701}" : "\u{F700}"
        guard let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [.function, .numericPad],
          timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: arrow,
          charactersIgnoringModifiers: arrow, isARepeat: false, keyCode: code) else { throw Failure("Missing arrow event") }
        window.sendEvent(event)
        try await Task.sleep(for: .milliseconds(80))
      }
    }
    if tour, key == "write-highlights" {
      func editor(_ view: NSView) -> NSTextView? {
        if let text = view as? WritingView { return text }
        for child in view.subviews { if let text = editor(child) { return text } }
        return nil
      }
      if let text = editor(host), let layout = text.layoutManager {
        let start = (text.string as NSString).range(of: "Taste and judgement").location
        guard start != NSNotFound else { throw Failure("Missing writing sample") }
        let glyph = layout.glyphIndexForCharacter(at: start)
        let y = layout.lineFragmentRect(forGlyphAt: glyph, effectiveRange: nil).minY
        text.scroll(NSPoint(x: 0, y: y))
        try await Task.sleep(for: .milliseconds(160))
      }
    }
    if let alert {
      alert()
      try await Task.sleep(for: .milliseconds(420))
    }
    var target: NSView = host
    if alert != nil {
      guard let sheet = window.attachedSheet, let v = sheet.contentView else {
        throw Failure("Missing sheet " + key)
      }
      target = v
    }
    var layer: (NSImage, NSRect)?
    if let web {
      for _ in 0..<300 {
        // Offscreen windows do not get the regular AppKit display loop.
        host.layoutSubtreeIfNeeded()
        if let page = web.previewWeb, !page.isLoading, page.bounds.width > 100,
          let text = try? await page.evaluateJavaScript("document.body.innerText") as? String,
          text.contains(tour ? "80% use AI" : "Friday")
        {
          break
        }
        try await Task.sleep(for: .milliseconds(100))
      }
      guard let page = web.previewWeb, !page.isLoading else {
        throw Failure("Preview unavailable " + key + " (web view " + (web.previewWeb == nil ? "missing" : "loading") + ", built " + String(web.prepared.queue.value != nil) + ") " + web.prepared.queue.issue)
      }
      try await Task.sleep(for: .milliseconds(300))
      if key.hasPrefix("live-") && page.url?.scheme != "folio-site" {
        throw Failure("Expected template " + web.prepared.queue.issue)
      }
      let config = WKSnapshotConfiguration()
      if retina { config.snapshotWidth = NSNumber(value:Double(page.bounds.width)*Double(scale)/Double(window.backingScaleFactor)) }
      layer = (
        try await page.takeSnapshot(configuration: config), host.convert(page.bounds, from: page)
      )
    }
    let width = Int(target.bounds.width.rounded())
    let height = Int(target.bounds.height.rounded())
    let bitmap = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width * scale, pixelsHigh: height * scale, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = target.bounds.size
    target.cacheDisplay(in: target.bounds, to: bitmap)
    if let (img, r) = layer {
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
      NSGraphicsContext.current?.cgContext.scaleBy(x:CGFloat(scale),y:CGFloat(scale))
      let rect = NSRect(
        x: r.minX, y: target.isFlipped ? CGFloat(height) - r.maxY : r.minY, width: r.width,
        height: r.height)
      img.draw(in: rect)
      NSGraphicsContext.restoreGraphicsState()
    }
    try bitmap.representation(using: .png, properties: [:])!.write(
      to: output.appendingPathComponent(key + ".png"))
    if let sheet = window.attachedSheet { window.endSheet(sheet, returnCode: .cancel) }
    entries.append(["id": key, "title": title, "flow": flow])
    print(entries.count, key, width, height)
  }
  static var flow = ""
  static func main() async throws {
    setbuf(stdout, nil)
    NSApplication.shared.setActivationPolicy(.prohibited)
    CTFontManagerRegisterFontsForURL(
      root.appendingPathComponent("Resources/InterVariable.ttf") as CFURL, .process, nil)
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    let m = Model()
    m.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: m.store.root) }
    m.syncScroll = true
    m.settings = PromptSettings()
    m.settings.enabled = []
    m.settings.voice = false
    if tour { m.site = Site.all[1] }
    let site = m.site
    let list = posts(site)
    let p = list[0]
    let samples = Set(list.prefix(7).map(\.path))
    m.posts = list
    if CommandLine.arguments.contains("--maintenance") {
      let audit = try SiteAudit(list,site:site,folder:AuditDB.folder(m.store,site))
      let context = AuditContext(audit,rows:[0,1],dismissed:[],report:nil)
      try await render("maintenance-chat","Ask about results",MaintenanceChat(context:context,provider:.codex,look:.midnight),660,480)
      for page in MaintenancePage.allCases {
        m.maintenance = page
        try await render("maintenance-" + page.id, page.rawValue, MaintenanceView(m:m,look:.midnight),1060,700)
      }
      m.sites = Site.all
      m.open(list[0])
      m.open(list[1], inNewTab: true)
      try await render("maintenance-tabs","Open drafts",EditorTabs(m:m,look:.midnight),800,44)
      let demo = MaintenanceState()
      demo.audit = audit
      let property = "sc-domain:nicklafferty.com"
      demo.prefs.activate("https://nicklafferty.com/","fixture")
      demo.prefs.activate(property,"fixture2")
      try demo.prefs.write(AuditDB.folder(m.store, site))
      try await render("maintenance-repos","Repo connections",RepoConnections(model:m,look:.midnight),560,450)
      var traffic = [SearchReport.Page]()
      for (offset,item) in list.prefix(7).enumerated() {
        let url = PostTitle.address(item,site:site)?.absoluteString ?? "https://nicklafferty.com/blog/sample-\(offset)/"
        traffic.append(.init(path:url,clicks:89+offset,previous:406-offset*35,impressions:5805+offset*852,queries:["writing online · #6"]))
      }
      demo.report = SearchReport(property:property,fetched:Date(),end:"2026-12-26",pages:traffic,limited:true)
      await demo.searchTask?.value
      try await render("maintenance-traffic","Search Console",PerformanceView(model:m,state:demo,look:.paper,open:{_ in}).padding(22).frame(width:1060,height:700,alignment:.topLeading).background(Look.paper.canvas).foregroundStyle(Look.paper.text).tint(Look.paper.accent).buttonStyle(.foldSecondary).preferredColorScheme(.light),1060,700,look:.paper)
      return
    }
    m.open(p)
    m.settings.update(site) {
      $0.voiceSamples = samples.sorted()
      $0.voiceProfile = profile
      $0.learned = "Replace vague claims with a number."
      $0.useProfile = true
    }
    let history = list.prefix(4).enumerated().map { i, post in
      Revision(
        time: date.addingTimeInterval(Double(-i) * 86400), site: site.name, path: post.path,
        before: "I basically took a look at the \(i+3) pages.", after: "I checked \(i+3) pages.")
    }
    m.history = history
    let progress = VoiceProgress(
      posts: list, site: site, history: history, version: VoiceVersion(m.settings.rules(site)))
    func desk(
      _ id: String, _ title: String, _ look: Look = .midnight, _ width: Int = 1260,
      _ height: Int = 790, _ web: Bool = false
    ) async throws {
      try await render(id, title, Desk(m: m), width, height, look: look, web: web ? m : nil)
    }
    func sampleTrials() throws -> [VoiceTrial] {
      var trials = [VoiceTrial]()
      for n in 1...3 {
        let rounds = progress.passages.prefix(3).enumerated().map { i, passage in
          TrialRound(
            original: passage, brief: "Keep the evidence.", baseline: "I reviewed my site.",
            current: "I checked 48 posts.",
            votes: i < n ? ["Current", "Current"] : ["Baseline", "Current"])
        }
        let version = VoiceVersion(text: "Version \(n). " + profile, sources: samples)
        trials.insert(
          VoiceTrial(
            date: date.addingTimeInterval(Double(n) * 86400), current: version,
            baseline: trials.first?.current ?? .plain, engine: "Sample model", rounds: rounds), at: 0)
      }
      try m.store.save(trials, VoiceTrial.file(site))
      return trials
    }
    if tour {
      if let folder = ProcessInfo.processInfo.environment["FOLD_IMAGE_TOUR"] {
        let dir = URL(fileURLWithPath: folder)
        let md = "![Quarterly data](/example.png)"
        let graph = Post("src/content/blog/chart.md", "---\ntitle: Reports\n---\n" + md)
        m.open(graph)
        let photo = ChatImage(id: "public/example.png",
          data: try Data(contentsOf: dir.appendingPathComponent("before.png")), markdownPath: "/example.png")
        let target = try ImageEdit(photo, quotes: [Quote.rendered(md, body: graph.body)!], model: m)
        let edited = try Data(contentsOf: dir.appendingPathComponent("after.jpg"))
        try await render("chat-images", "Review a Codex image edit",
          ImageEditPanel.preview(m: m, target: target, edited: edited), 840, 540)
      }
      let path = site.root + "blog/how-ai-pilled-marketers-use-ai.md"
      let article = Post(path, try String(contentsOf: root.appendingPathComponent(".build/article.md"), encoding: .utf8))
      m.posts = [article] + list
      m.open(article)
      m.highlights = true
      m.sidebar = false
      m.mode = .split
      try await desk("live-astro", "Growth Circuit", .midnight, 1260, 790, true)
      m.mode = .write
      try await desk("write-highlights", "Readability")
      m.assistant = true
      let text = "They run agents in the background while they do something else."
      let range = (article.body as NSString).range(of: text)
      guard range.location != NSNotFound else { throw Failure("Missing quote") }
      let selection = Quote(text: text, range: range)
      m.chat.turns = [Turn(provider: .codex, choice: EngineChoice(),
        request: "Make this shorter. Keep the focus on what marketers do.",
        quotes: [selection], sources: [], target: selection, snapshot: article.body,
        answer: "They run agents while they work on other tasks.", complete: true)]
      if retina {
        try await render("focus-diff","Review a shorter sentence",galleryDiff(m.chat.turns[0],look:galleryLook),680,206)
        let sample = Model()
        let excerpt = "The first draft was written very quickly. I sorted every page by traffic and then I manually worked through the list one article at a time until I had reviewed every single recommendation."
        sample.stats = Analysis(excerpt)
        let writing = VStack(spacing:8) {
          Manuscript(text:.constant(excerpt),source:false,model:sample,chat:sample.chat,look:galleryLook,
                     highlight:true,style:sample.highlightStyle,stats:sample.stats,analyzed:excerpt)
          Divider()
          Desk(m:sample).markKey(true, countColor: galleryLook.text).font(.system(size:13)).foregroundStyle(galleryLook.subtle)
        }.padding(.horizontal,22).padding(.top,14).padding(.bottom,22)
        try await render("focus-write","See the highlighted phrases",writing,680,184)
      }
      m.refine(m.chat.turns[0])
      try await desk("chat-quote", "Refine a suggestion")
      m.chat.cancelRefinement()
      m.assistant = false
      m.mode = .changes
      m.draft.text = article.text.replacingOccurrences(of: text, with: "60% of the marketers I surveyed run agents on a schedule.")
      try await desk("git-diff", "Review a sample revision")
      _ = try sampleTrials()
      try await render("voice-results", "Sample scores", VoiceStudio(m: m, page: 2), 850, 606)
      return
    }
    flow = "Personal voice"
    try await render("personal-voice", "Your voice profile", PersonalVoice(model: m, look: .midnight,
      session: VoiceSession(token: m.session, body: p.body, quote: nil, testing: false)), 710, 560)
    flow = "Connect a repository"
    let options = FolderOption.detect(
      list.map(\.path) + ["docs/setup.md", "content/reviews/desk.md"])
    for (key, title, step) in [
      ("start", "Welcome to Fold", 0), ("example", "Choose a repository or start writing locally", 0), ("address", "Enter the repository URL", 0),
      ("plain-folder", "Recover from choosing a regular folder", 0), ("parent-folder", "Choose a nested repository", 0),
      ("invalid", "Handle an unavailable repository", 0), ("folders", "Review detected folders", 1),
      ("practice", "Practice Command K", 1), ("search-posts", "Explore the command palette", 1),
      ("edit-shortcut", "Practice Command K on a selection", 1), ("editing", "Try an inline edit in Split", 1),
      ("eval-shortcut", "Practice Command E", 1), ("evals-demo", "Compare three named models", 1),
      ("archive", "Pick your own writing", 1), ("try-voice", "Test your voice", 1),
      ("providers", "See connected providers", 1), ("tools", "Optional tools", 1), ("ready", "Confirm before opening the editor", 1),
      ("suggested", "Open the suggested folder", 1), ("none", "Deselect all folders", 1), ("samples", "Choose writing samples", 2),
      ("filter", "Filter sample posts", 2), ("profile", "Review a local voice profile", 3),
      ("milestones", "See the next milestones", 4),
    ] {
      let view = Onboarding(
        m: m, step: step, address: ["start","example","parent-folder","plain-folder"].contains(key) ? "" : site.remote, site: site, options: options,
        folders: key == "none" ? [] : ["content/blog/"], posts: list, samples: key == "archive" ? [] : samples,
        search: key == "filter" ? "reader" : "", summary: key == "archive" ? "" : profile, use: true, audience: .personal,
        problem: key == "invalid"
          ? "Repository unavailable. Check the address and your GitHub access." : key == "plain-folder" ? "This folder isn’t a Git project. Choose a folder you cloned from GitHub or paste its GitHub URL." : "",
        goals: progress, projects: key == "parent-folder" ? [site.repo] : [], started: key != "start", showFolders: key != "suggested",
        stage: ["edit-shortcut": .editing, "eval-shortcut": .evals, "practice": .practice, "search-posts": .practice, "editing": .editing, "evals-demo": .evals, "archive": .archive, "try-voice": .tryVoice, "providers": .providers, "tools": .tools, "ready": .ready][key] ?? .folders,
        index: list.map { ArticleHit($0, site: site) }, framework: "Hugo", counts: list.map { $0.body.split(whereSeparator: \.isWhitespace).count })
      try await render("setup-" + key, title, view, step < 2 ? 1080 : 812, step < 2 ? 650 : 572)
    }
    if retina {
      let chooser = Model()
      chooser.sites = Site.all
      chooser.unpushed = [Site.all[0]:["a","b","c","d"],Site.all[1]:["e"]]
      try await render("site-picker","Choose a site", VStack { SiteChoices(m:chooser) { _ in } }.padding(10),318,168)
    }
    m.firstPostTip = true
    try await desk("setup-editor", "Try the command shortcut on the first post")
    m.firstPostTip = false
    flow = "Find a post"
    try await desk("library-all", "Browse the blog")
    m.dirty = [list[1].path]
    m.unpushed[m.site] = m.dirty
    m.updateShelf(m.shelf.toggling(list[2].path))
    try await desk("library-working", "Keep drafts and pinned posts nearby")
    m.unpushed[m.site] = []
    try await desk("library-topics", "Browse by topic")
    try await desk("library-dates", "Browse by month")
    m.dirty = []
    m.updateShelf(m.shelf.toggling(list[2].path))
    m.query = "reader"
    try await desk("library-search", "Find posts by title")
    m.query = "No matching result"
    try await desk("library-empty", "Handle an empty search")
    m.query = ""
    m.blogs = false
    m.posts.append(Post("content/reviews/desk.md", "---\ntitle: My desk setup\n---\n"))
    m.posts.insert(m.posts.removeLast(), at: 0)
    try await desk("library-pages", "Include non-blog pages")
    m.posts = list
    m.blogs = true
    m.site = Site.all[1]
    m.posts = posts(m.site)
    m.open(m.posts[0])
    try await desk("library-growth", "Switch to Growth Circuit")
    m.site = site
    m.posts = list
    m.open(p)
    flow = "Create a post"
    for (key, title, kind, start) in [
      ("empty", "Open a new post", FormatKind.essay, 1),
      ("blank", "Choose a blank page", .essay, 0), ("essay", "Outline a personal essay", .essay, 1),
      ("guide", "Build a how-to outline", .guide, 1),
      ("study", "Structure a research study", .study, 1), ("review", "Plan a review", .review, 1),
      ("recap", "Plan an event recap", .recap, 1),
      ("collision", "Catch a duplicate filename", .essay, 1),
      ("ai", "Prepare a first-draft prompt", .study, 2),
      ("byline", "Set the Growth Circuit byline", .recap, 1),
      ("year", "Flag a year in the slug", .recap, 1),
    ] {
      m.site = ["byline", "year"].contains(key) ? Site.all[1] : site
      let seed =
        key == "empty"
        ? PostSeed()
        : PostSeed(
          title: "What I learned from 48 posts",
          summary: "I checked which articles had no incoming links.",
          slug: key == "year"
            ? "recap-2026" : key == "collision" ? "finding-posts" : "my-first-audit", kind: kind)
      try await render("new-" + key, title, NewPost.fixture(m, seed, start), 570, 590)
    }
    m.site = site
    // Direct site changes above bypass Model.load and its per-site shelf restoration.
    m.shelf = try Shelf.read(m.store, site)
    m.sidebar = false
    flow = "Write and revise"
    m.highlights = false
    for look in [Look.paper, .studio, .midnight] {
      try await desk(
        "write-" + look.rawValue.lowercased(), look.rawValue + " writing surface", look)
    }
    m.highlights = true
    try await desk("write-highlights", "Inspect sentence highlights")
    let generic = """
      It’s worth noting that I checked 48 posts in order to find broken links.

      In conclusion, we can leverage the power of search data to decide where to start.

      Experts agree this is a game changer.
      """
    let sampleEditor = Model()
    sampleEditor.store = m.store
    let voiceExample = Post(site.root + "blog/cleanup.md", "---\ntitle: Finding broken links\n---\n" + generic)
    sampleEditor.posts = [voiceExample]
    sampleEditor.open(voiceExample)
    sampleEditor.sidebar = false
    try await render("voice-highlights", "Spot AI tells", Desk(m: sampleEditor), 1050, 620, look: .paper)
    sampleEditor.site = site
    sampleEditor.posts = [voiceExample, Post(site.root + "blog/audit.md", "---\ntitle: Our first site audit\n---\nWe utilize tools in order to write."), p]
    try await render("library-tells", "Find posts with AI tells", LibraryList(m: sampleEditor, look: .paper), 276, 410, look: .paper)
    let cleanup = VoiceCleanup(session: m.session, body: generic, hits: VoiceCleanup.scan(generic))
    try await render("voice-cleanup", "Review AI tells", VoiceCleanupSheet(m: m, look: .midnight, plan: cleanup), 720, 620)
    try await render("voice-keep", "Suggest keeping a frequently skipped phrase",
      TellSuggestions(phrases: ["in order to"], look: .paper, accept: { _ in }, close: {}), 480, 260, look: .paper)
    let clean = VoiceCleanup(session: m.session, body: "I checked the links.", hits: [])
    try await render("voice-clean", "No AI tells", VoiceCleanupSheet(m: m, look: .paper, plan: clean), 480, 340, look: .paper)
    m.highlightStyle.colors = HighlightPalette.snow.colors
    m.highlightStyle.hidden.insert(Mark.passive.rawValue)
    try await desk("write-timber", "Hide passive voice and use Snowy Timber")
    m.highlightStyle = HighlightStyle()
    m.sidebar = true
    DeciderIndicator.fixture = DeciderStatus(bytes: 1_422_000_000, active: false, remaining: .seconds(49))
    try await desk("decider-countdown", "Track Decider memory and idle quit", .midnight, 1260, 790)
    try await desk("decider-narrow", "Check Decider in a narrow window", .midnight, 1000, 620)
    DeciderIndicator.fixture = nil
    m.sidebar = false
    try await desk("write-compact", "Write in a smaller window", .midnight, 1000, 620)
    m.mode = .source
    try await desk("write-source", "Edit front matter and Markdown")
    m.mode = .write
    for (key, title, query) in [
      ("open", "Open the command palette", ""), ("filtered", "Search for a split view", "split"),
      ("articles", "Find posts by title or slug", "internal links"),
      ("none", "Handle an unknown command", "zzyy"),
    ] {
      var state = CommandSearch()
      if key == "articles" { state.articles = list.map { ArticleHit($0,site:site) } }
      state.query = query
      try await render(
        "commands-" + key, title, CommandPalette(look: .midnight, choose: { _ in }, search: state),
        514, 426)
    }
    try await render(
      "commands-theme", "Choose an editor theme", CommandPalette(look: .midnight, choose: { _ in }, themeIndex: 1), 514, 236)
    try await render(
      "more-open", "Find secondary views",
      MoreViews(current: .write, look: .midnight, choose: { _ in }, artwork: {}), 184, 188)
    try await render(
      "more-selected", "Identify the active view",
      MoreViews(current: .source, look: .midnight, choose: { _ in }, artwork: {}), 184, 188)
    flow = "Post images"
    try await render("art-hero", "Choose hero art direction", ArtworkPanel(m: m, initial: .hero), 560, 680)
    let sample = try Data(contentsOf: output.appendingPathComponent("write-highlights.png"))
    try await render("art-social", "Review the social crop", ArtworkPanel.review(m, image: try ArtKind.social.crop(sample)), 560, 460)
    flow = "Preview the website"
    m.mode = .preview
    try await desk(
      "preview-markdown", "Read the lightweight Markdown preview", .midnight, 1260, 790, true)
    for s in Site.all {
      m.site = s
      m.posts = posts(s)
      m.open(m.posts[0])
      m.mode = .split
      let id = s.personal ? "hugo" : "astro"
      m.syncScroll = true
      try await desk("live-" + id, "Write alongside " + s.name, .midnight, 1260, 790, true)
      m.syncScroll = false
      try await desk(
        "live-" + id + "-independent", "Scroll the panes independently", .midnight, 1120, 710, true)
      m.mode = .preview
      try await render(
        "live-" + id + "-desktop", "Check the full website",
        WebsitePreview.fixture(m, mobile: false, site: true), 1260, 790, web: m)
      try await render(
        "live-" + id + "-phone", "Review the phone layout",
        WebsitePreview.fixture(m, mobile: true, site: true), 900, 790, web: m)
      m.mode = .write
    }
    m.site = site
    m.posts = list
    m.open(p)
    m.syncScroll = true
    flow = "Ask AI"
    let chat = m.chat
    m.assistant = true
    try await desk("chat-empty", "Start a conversation")
    let sampleModels = ["GPT-6.3-Astra","GPT-6.2-Astra","GPT-6.2-Sol","GPT-6.1 Terra","GPT-6.1-Sol"].enumerated().map {
      EngineInfo(id: $0.element, title: $0.element, efforts: [], isDefault: $0.offset == 0)
    }
    for providers in [true, false] {
      let menu = ModelMenu(look: .paper, provider: .codex, engines: sampleModels,
        choice: EngineChoice(), providers: providers, selectProvider: { _ in }, selectModel: { _ in }, more: {})
      try await render(providers ? "chat-providers" : "chat-models", providers ? "Switch provider" : "Choose a model",
                       menu, providers ? 224 : 260, providers ? 244 : 300, look: .paper)
    }
    let effortEngine = EngineInfo(id:"demo",title:"Sample model",efforts:["low","medium","high","xhigh","max","ultra","persistent"])
    try await render("chat-effort","Choose model effort",EffortMenu(look:.midnight,provider:.codex,
      engine:effortEngine,choice:effortEngine.choice("high"),choose:{ _ in }),260,330)
    try await render("chat-guidance","Understand writing guidance",GuidancePicker(look:.midnight,chat:chat),312,456)
    let passage = "That was a pretty good sign I had a problem."
    let q = Quote(text: passage, range: (p.body as NSString).range(of: passage))
    chat.select(q, in: p.body)
    chat.request = "Can you tighten this sentence?"
    try await desk("chat-quote", "Quote a passage without sending")
    let candidates = [EvalModel(provider:.codex,choice:EngineChoice(model:"gpt",title:"GPT-6.3-Astra")),
                      EvalModel(provider:.claude,choice:EngineChoice(model:"opus",title:"Opus 5.6")),
                      EvalModel(provider:.agy,choice:EngineChoice(title:"Automatic"))]
    let catalog = ProviderCatalog(entries: Dictionary(uniqueKeysWithValues: candidates.map { item in
      (item.provider, ProviderCatalog.Entry(state:.ready,models:[
        EngineInfo(id:item.choice.model.isEmpty ? "demo" : item.choice.model,title:item.choice.title,efforts:[],isDefault:!item.choice.model.isEmpty)
      ]))
    }))
    chat.evalsEnabled = true
    let evalPassage = p.body.components(separatedBy:"\n\n").prefix(3).joined(separator:"\n\n")
    chat.quotes = [Quote.rendered(evalPassage,body:p.body)!]
    chat.rewrite = false
    chat.request = ""
    try await render("chat-eval-start","Compare three paragraphs with default instructions",
      EvalSetup(m:m, chat:chat, look:.paper,images:[],catalog:catalog),470,540,look:.paper)
    try await desk("chat-eval-enabled","See that comparisons are enabled",.paper)
    chat.quotes = [q]
    chat.rewrite = true
    chat.request = "Can you tighten this sentence?"
    for blind in [true,false] {
      var round = EditEval(blind:blind,total:3,request:chat.request)
      round.finished = 3
      round.entries = candidates.enumerated().map { i,c in
        Turn(provider:c.provider,choice:c.choice,request:chat.request,quotes:[q],sources:[],target:q,snapshot:p.body,
             answer:["That’s when I knew I had a problem.","I knew I had a problem.","That was my first clue."][i],complete:true,threadID:chat.id)
      }
      chat.evaluation = round
      try await desk(blind ? "chat-eval-blind" : "chat-eval-named","Compare rewrites inline")
      try await desk(blind ? "chat-eval-blind-compact" : "chat-eval-named-compact",
                     "Compare with chat open at minimum width",.midnight,1000,640)
      chat.evaluation?.showAll = true
      try await desk(blind ? "chat-eval-all-blind" : "chat-eval-all-named","Read all versions together",.paper,1420,820)
      if blind, let middle = Quote.rendered("The first version was built quickly.", body: p.body) {
        var centered = EditEval(blind:true,total:3,request:chat.request)
        centered.finished = 3
        centered.entries = candidates.enumerated().map { i,c in
          Turn(provider:c.provider,choice:c.choice,request:chat.request,quotes:[middle],sources:[],target:middle,
               snapshot:p.body,answer:["I built it in an afternoon.","I wrote the first version in a hurry.","I started small."][i],
               complete:true,threadID:chat.id)
        }
        chat.quotes = [middle]
        chat.evaluation = centered
        try await desk("chat-eval-centered","Center a comparison midway through a post",.paper,1100,640)
        var long = EditEval(blind:true,total:3,request:chat.request)
        long.entries = centered.entries
        long.finished = 3
        long.entries[0].answer = "I started with the archive.\n\n" + body + "\n\n" + body
        chat.evaluation = long
        try await desk("chat-eval-tall","Keep the first line of a long comparison visible",.midnight,1100,640)
        chat.quotes = [q]
      }
      chat.evaluation = nil
    }
    if retina {
      let intro = p.body.components(separatedBy:"\n\n").prefix(2).joined(separator:"\n\n")
      let target = Quote.rendered(intro,body:p.body)!
      let versions = [
        "On Friday I had to Google my own website to find a post I wrote two years ago.\n\nSo I checked my internal links.",
        "I wrote the post. I knew it was on my site.\n\nTwo years later, I still needed Google to find it.",
        "On Friday I Googled my own site to find a post from two years ago.\n\nHow was anyone else supposed to find it?"
      ]
      var demo = EditEval(blind:false,total:3,request:"Rewrite the opening.")
      demo.finished = 3
      demo.showAll = true
      demo.entries = candidates.enumerated().map { i,c in
        let choice = c.provider == .agy ? EngineChoice(model:"gemini-neon",title:"Gemini Neon") : c.choice
        return Turn(provider:c.provider,choice:choice,request:demo.request,quotes:[target],sources:[],target:target,
                    snapshot:p.body,answer:versions[i],complete:true,threadID:chat.id)
      }
      chat.evaluation = demo
      precondition(demo.current.map(m.canApply) == true && demo.entries.allSatisfy { $0.hasChange })
      try await render("evals","Compare three named rewrites",galleryVersions(m,demo,look:galleryLook),1080,290)
      chat.evaluation = nil
    }
    chat.evalsEnabled = false
    chat.add(Quote.rendered("![Traffic chart](/images/chart.png)", body: p.body)!)
    try await desk("chat-image", "Include an image reference")
    let refs = list.dropFirst().prefix(6).map { Reference(site: site, post: $0) }
    chat.refs = [refs[0]]
    try await render(
      "chat-references", "Attach a reference post", ContextPicker(m: m, chat: chat, refs: refs),
      330, 390)
    chat.rewrite = true
    try await desk("chat-rewrite", "Choose the rewrite target")
    var turn = Turn(
      provider: .codex, choice: EngineChoice(), request: chat.request, quotes: [q],
      sources: ["Article title", "Quoted passage"], target: q, snapshot: p.body, answer: "I had",
      complete: false)
    chat.quotes = []
    chat.refs = []
    chat.request = ""
    chat.rewrite = false
    let imageQuote = Quote(text: """
      ![The chart compares the median time to process five screenshots in one request with the time to process text alone, one slide at a time, and two screenshots together.](/images/request-times.png)

      The results look similar across all four runs.
      """, range: NSRange(location: NSNotFound, length: 0))
    let question = Turn(provider: .codex, choice: EngineChoice(),
      request: "Are these differences meaningful?", quotes: [imageQuote], sources: ["Voice.md"],
      target: nil, snapshot: "", answer: "What was the range for each run?", complete: true)
    chat.turns = [question]
    try await desk("chat-message-compact", "Read a shortened image quote", .paper)
    chat.expandedMessages.insert(question.id)
    try await desk("chat-message-full", "Inspect the full sent Markdown", .paper)
    chat.expandedMessages.removeAll()
    chat.turns = [turn]
    try await desk("chat-stream", "Read a partial response")
    turn.answer = "I had a problem."
    turn.complete = true
    chat.turns = [turn]
    try await desk("chat-response", "Review a completed response")
    m.refine(turn)
    try await desk("chat-refine", "Refine a suggestion without applying it")
    chat.cancelRefinement()
    m.assistant = false
    var longEdit = turn
    longEdit.answer = """
      I knew I had a problem when Google could find my post faster than I could. How would someone reading my newest article ever find the older one?

      I pulled up a list of every post on the site and checked which ones had links pointing to them. A few were still getting search traffic every week, even though you couldn’t reach them from another article.
      """
    chat.turns = [longEdit]
    try await desk("chat-inline-long", "Review a long suggestion with chat closed", .paper, 1060, 620)
    chat.turns = [turn]
    m.assistant = true
    chat.decide(turn, .declined)
    try await desk("chat-declined", "Keep the original selection")
    var stopped = turn
    stopped.complete = false
    stopped.note = "Stopped"
    chat.turns = [stopped]
    try await desk("chat-stopped", "Reuse an interrupted prompt")
    chat.turns = [turn]
    let panel = AssistantPanel(m: m, chat: chat, look: .midnight)
    try await render(
      "chat-compare", "Compare the proposed wording", panel.rewriteReview(turn), 650, 480)
    m.draft.text += "\nMore notes."
    try await render(
      "chat-stale", "Block an outdated suggestion", panel.rewriteReview(turn), 650, 480)
    m.draft.text = p.text
    chat.notice = "The passage changed. Select it again."
    try await desk("chat-error", "Resolve a changed selection")
    chat.notice = ""
    m.accept(turn)
    try await desk("chat-approved", "Approve a targeted edit")
    m.assistant = false
    // Freeze the automatically generated date so tomorrow's captures still match.
    m.draft.text = ModifiedDate.stamp(m.draft.text, base: p.text, site: site, path: p.path,
      day: "2026-12-28")
    try await desk("chat-apply", "Apply the accepted sentence")
    flow = "Review and publish"
    m.mode = .changes
    try await desk("git-diff", "Inspect changes before pushing")
    m.draft.base = "Different upstream version"
    try await desk("git-conflict", "Resolve a GitHub conflict")
    m.draft.base = p.text
    m.draft.sent = m.draft.text
    m.draft.review = "https://github.com/example/website/compare/main...demo"
    m.status = "Pushed to review branch"
    try await desk("git-review", "Return to the pull request form")
    m.history = (0..<8).map { i in
      Revision(time: date.addingTimeInterval(-Double(i)*12340), site: m.site.name, path: m.post.path,
        before: "## The first pass\n\nI basically took a look at the 48 pages on my website.\n\nThree pages had no links.\n\nI added a couple of links.",
        after: "## The first pass\n\nI checked all 48 pages on my website.\n\nThree pages had no incoming links.\n\nI linked to each one from a related post.",
        author: i == 1 ? "AI" : nil)
    }
    try await render("git-history", "Compare local revisions", History(m: m), 878, 548)
    try await render("history-diff", "Review unified diff", History(m: m, mode: .git), 878, 548)
    try await render("history-saved", "Read a saved draft", History(m: m, mode: .saved), 878, 548)
    m.history = []
    try await render("git-empty", "Open history before the first edit", History(m: m), 878, 548)
    m.history = history
    flow = "Explore internal links"
    m.mode = .topics
    try await desk("map-skyline", "See topic clusters and isolated posts")
    try await desk("map-compact", "Check the compact skyline", .midnight, 1000, 620)
    m.linkTarget = list[1].path
    try await desk("map-paths", "Find potential source articles")
    try await desk("map-paths-compact", "Review link paths at minimum width", .midnight, 1000, 620)
    let plan = LinkPlan(site: site, source: p, target: list[1])
    let match = try plan.match(
      plan.lines.first { $0.text.contains("internal links") }!.id, "internal links")
    for engine in ["Chat", "Local", "Jev"] {
      try await render(
        "links-" + engine.lowercased(), "Choose " + engine + " for link suggestions",
        LinkReview(m: m, plan: plan, look: .midnight, applied: { _ in }, path: plan.route), 660,
        502, engine: engine)
    }
    try await render(
      "links-error", "Catch an invalid destination",
      LinkReview(
        m: m, plan: plan, look: .midnight, applied: { _ in }, path: "missing",
        problem: "Enter the published path starting with a slash."), 660, 502)
    try await render(
      "links-anchor", "Review the suggested anchor in context",
      LinkReview(
        m: m, plan: plan, look: .midnight, applied: { _ in }, path: plan.route, suggestion: match),
      660, 502)
    m.mode = .changes
    m.draft.text = try plan.updated(match, plan.route)
    m.status = "Saved locally"
    try await desk("links-applied", "Inspect the new Markdown link")
    m.mode = .topics
    m.posts = []
    m.linkTarget = nil
    try await desk("map-empty", "Handle an empty topic map")
    m.posts = list
    m.mode = .write
    flow = "Learn from edits"
    m.history = []
    try await render("learn-empty", "Start collecting edits", Learning(m: m), 812, 572)
    m.history = history
    try await render(
      "learn-examples", "Review saved edits and a held-out example",
      Learning(m: m, chosen: [1, 2]), 812, 572)
    let answer =
      "Cut filler before a specific action. (1, 2)\nKeep the number close to the claim. (2, 3)"
    try await render(
      "learn-review", "Approve writing rules",
      Learning(m: m, chosen: [1, 2], answer: answer, review: true), 812, 572)
    flow = "Test the voice profile"
    try await render("voice-progress", "Track writing milestones", VoiceStudio(m: m), 850, 606)
    try await render(
      "voice-first", "Compare with plain instructions", VoiceStudio(m: m, page: 1), 850, 606)
    try await render(
      "voice-none", "Check for previous scores", VoiceStudio(m: m, page: 2), 850, 606)
    try await render(
      "voice-running", "Follow a blind comparison",
      VoiceStudio(
        m: m, page: 1, running: true, status: "Comparing passages in reverse order", completed: 9),
      850, 606)
    let trials = try sampleTrials()
    try await render(
      "voice-previous", "Compare against the last tested profile", VoiceStudio(m: m, page: 1), 850,
      606)
    try await render(
      "voice-results", "Track scores across three versions", VoiceStudio(m: m, page: 2), 850, 606)
    try await render(
      "voice-detail", "Inspect passage-level outcomes",
      VoiceStudio(m: m, page: 2, opened: trials[0].id), 850, 606)
    try await render(
      "voice-inputs", "Inspect comparison inputs",
      VoiceStudio(
        m: m, trials: trials, progress: progress, chosen: Set(progress.passages.prefix(3).map(\.id))
      ).inputs, 660, 500)
    try await render(
      "voice-error", "Recover from a failed comparison",
      VoiceStudio(
        m: m, page: 1, problem: "The comparison stopped. Check your model connection and try again."
      ), 850, 606)
    flow = "Local review"
    try await render("local-setup","First local review",LocalReviewSheet(m:m,kind:.cut),440,168)
    let example = "That was a pretty good sign I had a problem."
    let quote = Quote(text:example,range:(m.post.body as NSString).range(of:example))
    let finding = ReviewFinding(reason:"This sentence may add no new information.",quote:quote,
      example:"- I basically took a look at three pages.\n+ I checked three pages.",
      proposed:m.post.body.replacingOccurrences(of:example,with:""))
    m.reviewMarks = [finding]
    m.lastCheck = .cut
    m.revisit = finding
    try await render("local-cut","Review a possible cut",LocalReviewSheet(m:m,kind:.cut),600,264)
    m.reviewMarks = []
    m.revisit = nil
    var voting = trials[0]
    voting.picks = voting.rounds.map { _ in BlindPick(currentFirst:true,prediction:"Current") }
    try await render("local-blind","Choose between anonymous drafts",BlindReview(m:m,trial:voting),750,575)
    voting.picks = voting.rounds.map { _ in BlindPick(currentFirst:true,prediction:"Current",human:"Current") }
    try await render("local-agreement","Compare predictions with author votes",BlindReview(m:m,trial:voting),750,575)
    flow = "Configure writing"
    chat.request = "Review this introduction."
    for tab in WritingTab.allCases {
      try await render(
        "settings-" + String(describing: tab), tab.rawValue, WritingSettings.fixture(m, tab, ""),
        812, 572)

    }
    for theme in Look.allCases {
      try await render("voice-controls-" + theme.rawValue.lowercased(), "Voice settings in " + theme.rawValue,
        WritingSettings.fixture(m, .site, ""), 812, 572, look: theme)
    }
    try await render("settings-tells", "Manage AI tells", TellPreferences(style: .constant(HighlightStyle()), look: .paper, current: ["research shows", "utilize"]), 510, 490, look: .paper)
    let directExample = PhraseLearning.Example(site: "Field notes", path: "notes.md", direct: true)
    let broader = PhraseLearning.Example(site: "Field notes", path: "report.md", direct: false)
    try await render("settings-phrase-history", "What Fold has learned", LearnedPhrases(look: .paper, patterns: [
      .init(phrase: "actually", examples: [directExample, directExample, broader]),
      .init(phrase: "by my reckoning", examples: [directExample, directExample]),
      .init(phrase: "end up", examples: [broader, broader]),
    ], resolve: { _, _ in }), 590, 540, look: .paper)
    m.highlightStyle.colors = HighlightPalette.beach.colors
    try await render("settings-beach", "Beach Umbrella", WritingSettings.fixture(m,.highlights,""),812,572)
    m.highlightStyle.hidden.insert(Mark.filler.rawValue)
    m.highlightStyle.set(HighlightStyle.paint(0x314561),for:.adverb)
    try await render("settings-custom", "Customize colors and visibility", WritingSettings.fixture(m,.highlights,""),812,572)
    m.highlightStyle = HighlightStyle()
    try await render(
      "settings-invalid", "Catch an incomplete prompt",
      WritingSettings.fixture(m, .prompt, "invalid"), 812, 572)
    flow = "Review and publish"
    m.mode = .changes
    let reviewModel = Model()
    reviewModel.store = m.store
    reviewModel.site = site
    reviewModel.posts = Array(list.prefix(3))
    for file in reviewModel.posts {
      reviewModel.dirty.insert(file.path)
      try m.store.save(Draft(base: file.text, text: file.text + "New paragraph."),
        site.folder + "/" + file.path + ".json")
    }
    let newArticle = Post("content/blog/search-traffic.md",
      "---\ntitle: Search traffic\n---\nIt's worth noting that clicks fell by 15%.\n\nI checked the internal links on all 48 pages.")
    let previous = Post("content/blog/internal-links.md",
      "---\ntitle: Internal links\n---\nThe pages with the fewest clicks still get search traffic.")
    let edits = try await Preflight(site: Site.all[0], selected: [newArticle], older: [previous],
      enabled: Set(PublishCheck.allCases), port: nil).run()
    guard edits.count == 3 else { throw Failure("Missing publish review examples") }
    for theme in Look.allCases {
      let actions = HStack(spacing:12) {
        Menu { Button("Local rules") {} } label: { Text("Decider on this Mac") }.foldMenu()
        Button("Close") {}
        Button("Apply") {}.buttonStyle(.foldPrimary)
        Button("Apply") {}.buttonStyle(.foldPrimary).disabled(true)
      }
      try await render("buttons-" + theme.rawValue.lowercased(),"Review controls " + theme.rawValue,actions,520,78,look:theme)
    }
    let polishModel = Model()
    polishModel.store = m.store
    polishModel.site = Site.all[0]
    polishModel.posts = [newArticle, previous]
    polishModel.open(newArticle)
    try await render("git-edits", "Review wording and internal links",
      PolishSheet(m: polishModel, look: galleryLook), 570, 552)
    try await render("git-confirm", "Review posts and create a pull request",
      PushSheet(m: reviewModel, look: galleryLook), 560, 530)
    for theme in Look.allCases {
      try await render("pin-" + theme.rawValue.lowercased(), "Pin a post in " + theme.rawValue,
        PinAction(look: theme, pinned: theme == .studio, toggle: {}), 152, 48, look: theme)
      try await render("git-ready-" + theme.rawValue.lowercased(), "Open pull request in " + theme.rawValue,
        PushSheet(m: reviewModel, look: theme, previewCompleted: true), 560, 240, look: theme)
    }
    try await render(
      "git-restore", "Confirm restoring the repository copy", Desk(m: m), 1260, 790,
      alert: { m.discard = true })
    try await render(
      "git-error", "Recover from a failed refresh", Desk(m: m), 1260, 790,
      alert: { m.error = "Could not refresh. Check your network and try again." })
    m.selected = Post.placeholder(p.path, Draft(base: "", text: p.text, isNew: true))
    try await render(
      "git-delete", "Confirm deleting a local draft", Desk(m: m), 1260, 790,
      alert: { m.discard = true })
    try JSONSerialization.data(withJSONObject: entries, options: [.prettyPrinted, .sortedKeys])
      .write(to: output.appendingPathComponent("states.json"))
  }
}
