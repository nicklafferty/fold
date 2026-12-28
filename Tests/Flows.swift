import AppKit
import Foundation

// Run native interactions against isolated drafts. Each check names the state it protects.
@MainActor enum Flows {
  static func run() async throws {
    let started = Date()
    var steps = 0
    func check(_ name: String, _ condition: Bool) throws {
      guard condition else { throw Failure("Flow failed at " + name) }
      steps += 1
      print("  ✓", name)
    }
    let library = Model()
    library.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: library.store.root) }
    let site = Site.all[0], other = Site.all[1]
    let sample = ["2025-12-31", "2026-01-02", "2026-01-09", ""].enumerated().map { i, date in
      LibraryItem(Post("content/blog/file-\(i).md",
        "---\ntitle: Post \(i)\ncategory: Group \(i % 2)\ndate: \(date)\n---\n"), site, topics: true)
    }
    let pin = sample[1].path, draft = sample[2].path
    library.updateShelf(Shelf().opening(sample[0].path).opening(pin).opening(draft).toggling(pin))
    let stored = try Shelf.read(library.store, site)
    let separate = try Shelf.read(library.store, other)
    try check("Pins and recents persist per site", stored == library.shelf && separate == Shelf())
    let groups = LibraryGroup.make(.working, sample, stored, [draft, pin])
    try check("Working set shows each post once", groups.map { $0.rows.map(\.path) }
      == [[draft], [pin], [sample[0].path], [sample[3].path]])
    try check("Unpin restores draft", LibraryGroup.make(.working, sample, stored.toggling(pin),
      [draft, pin]).first?.rows.count == 2)
    try check("Topic folders use the topic map", LibraryGroup.make(.topics, sample, stored, [])
      .map { $0.rows.count } == [2,2])
    try check("Newest month and day first, undated last", LibraryGroup.make(.dates, sample, stored, [])
      .flatMap { $0.rows.map(\.path) } == [draft,pin,sample[0].path,sample[3].path])
    try check("Search matches across title and path", sample.filter { $0.matches(["POST", "file-1"]) }.count == 1)
    let destination = try Git(other).posts()[1]
    library.query = "cross site"
    library.load(other, path: destination.path)
    while library.busy { try await Task.sleep(for: .milliseconds(10)) }
    try check("Cross-site result opens exact post and clears search", library.site == other
      && library.selected?.path == destination.path && library.query.isEmpty && library.shelf.pins.isEmpty)
    let old = "+++\r\ndate = \"2020-01-01\"\r\nlastmod = \"2021-02-02\" # keep\r\n+++\r\nBody"
    let article = Post(site.root + "blog/dates.md", old)
    let dates = Model()
    dates.store = library.store
    dates.open(article)
    try check("Opening and saving leaves lastmod alone", dates.save(true) && !dates.changed)
    dates.edit(old + "!")
    try await Task.sleep(for: .milliseconds(650))
    let stamped = old.replacingOccurrences(of: "2021-02-02", with: ModifiedDate.today()) + "!"
    let savedDate = try dates.store.draft(site, article.path)
    try check("Autosave stamps Hugo and preserves comments, CRLF and body", savedDate?.text == stamped
      && dates.prefix == dates.post.meta && dates.post.body == "Body!")
    dates.edit(dates.prefix + article.body)
    try check("Undo restores exact repository date", dates.save(true) && !dates.changed)
    let missing = "+++\ndate = 2020-01-01\n[cover]\nimage = \"cover.jpg\"\n+++\nHello"
    try check("Insert missing lastmod before TOML tables", ModifiedDate.stamp(missing + "!", base: missing,
      site: site, path: article.path, day: "2025-03-04").contains("lastmod = \"2025-03-04\"\n[cover]"))
    let astro = "---\npublishDate: 2020-01-01\nupdatedDate: 2021-02-02\n---\nupdatedDate: body"
    dates.site = other
    dates.open(Post(other.root + "blog/dates.md", astro))
    dates.edit(astro + "!")
    try check("Growth Circuit keeps publishDate and body intact", dates.save(true)
      && dates.draft.text == astro.replacingOccurrences(of: "2021-02-02", with: ModifiedDate.today()) + "!")
    try check("No automatic dates outside blogs", ModifiedDate.stamp(astro, base: "",
      site: other, path: other.root + "pages/a.md") == astro)
    let compare = URL(string: site.remote + "/compare/master...folio/abc123?expand=1")!
    let pr = PullRequest(site: site, compare: compare, title: "C++ & Swift", body: "A long title stays in its field.\n\n## Notes")
    let result = try pr.create(retry: false) { endpoint, fields in
      precondition(endpoint == "repos/" + site.slug + "/pulls")
      precondition(fields == ["base": "master", "head": "folio/abc123", "title": pr.title, "body": pr.body])
      return Data(#"{"number":42}"#.utf8)
    }
    try check("Create one PR with separate title and body", result.absoluteString == site.remote + "/pull/42")
    let prior = try pr.create(retry: true) { endpoint, fields in
      precondition(fields == nil && endpoint.contains("head=nicklafferty:folio/abc123"))
      return Data(#"[{"number":42}]"#.utf8)
    }
    try check("Resume checks for an existing PR", prior == result)
    try check("Browser fallback preserves punctuation", pr.web.absoluteString.contains("C%2B%2B"))
    let batchModel = Model()
    batchModel.store = library.store
    batchModel.posts = Array(try Git(site).posts().filter { site.isArticle($0.path) }.prefix(2))
    let firstPost = batchModel.posts[0]
    for file in batchModel.posts {
      batchModel.dirty.insert(file.path)
      try library.store.save(Draft(base: file.text, text: file.text + "!"), site.folder + "/" + file.path + ".json")
    }
    let localChanges = try batchModel.store.libraryChanges(site, batchModel.posts)
    batchModel.unpushed[site] = localChanges.unpushed
    try check("Picker counts unsent posts per site", batchModel.changeCount(site) == 2 && batchModel.changeCount(other) == 0)
    let batch = try batchModel.pushItems()
    try batchModel.remember(batch, compare, title: pr.title, body: pr.body)
    let pushed = try batchModel.store.libraryChanges(site, batchModel.posts)
    try check("Pushed drafts leave the count but keep their review history",
      batchModel.changeCount(site) == 0 && pushed.unpushed.isEmpty && pushed.dirty.count == 2)
    let pending = try batchModel.pushItems()
    try check("Save the review branch and PR details on both drafts", pending.count == 2 &&
      pending.allSatisfy { $0.sent && $0.draft.review == compare.absoluteString && $0.draft.reviewBody == pr.body })
    try batchModel.remember(batch, result, title: pr.title, body: pr.body)
    let submitted = try batchModel.pushItems()
    try check("Both drafts keep the same PR", submitted.allSatisfy { $0.draft.review == result.absoluteString })
    batchModel.open(firstPost)
    batchModel.edit(batchModel.draft.text + " New edit")
    try check("Count the active edit before autosave", batchModel.changeCount(site) == 1)
    batchModel.sites = [site, other]
    batchModel.sidebar = false
    batchModel.switchLibrary(to: nil)
    try check("All sites keeps the current article", batchModel.allSites && batchModel.sidebar &&
      batchModel.selected?.path == firstPost.path)
    batchModel.load(other, path: destination.path)
    while batchModel.busy { try await Task.sleep(for: .milliseconds(10)) }
    let storedEdit = try batchModel.store.draft(site, firstPost.path)
    try check("Opening another site's article preserves the combined library and saves the draft",
      batchModel.allSites && batchModel.site == other && storedEdit?.text.hasSuffix(" New edit") == true)
    batchModel.confirm = true
    batchModel.switchLibrary(to: site)
    try check("Site shortcuts respect the PR sheet", !batchModel.busy && batchModel.site == other)
    batchModel.confirm = false
    batchModel.switchLibrary(to: site)
    while batchModel.busy { try await Task.sleep(for: .milliseconds(10)) }
    try check("Switching to one site restores its active draft",
      !batchModel.allSites && batchModel.site == site && batchModel.changeCount(site) == 1
        && batchModel.selected?.path == firstPost.path && batchModel.draft.text == storedEdit?.text)
    let model = Model()
    model.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: model.store.root) }
    let post = Post(
      "content/blog/flow.md",
      "---\ntitle: Flow\n---\nOne 🐈 paragraph.\n\n![Diagram](/chart.png)\n\nOne")
    model.commandK()
    try check("No document • ignore command", !model.palette)
    model.open(post)
    model.commandK()
    try check("No selection • show palette", model.palette && !model.assistant)
    model.commandK()
    try check("Dismiss palette • no draft change", !model.palette && !model.changed)
    var search = CommandSearch()
    search.step(-1)
    try check("Up • wrap to last item", search.current == .settings)
    search.step(1)
    try check("Down • wrap to AI chat", search.current == .chat)
    search.query = "sPLit"
    try check("Filter by alias • reset cursor", search.current == .split && search.index == 0)
    search.query = "og:image"
    try check("OG image command", search.current == .social)
    search.query = "cover"
    try check("Hero image command", search.current == .hero)
    search.query = "absent command"
    search.step(1)
    try check("No result • no default action", search.current == nil)
    try check("Primary tabs • Write and Split only", Mode.primary == [.write, .split])
    try check(
      "More views • all other modes available",
      Mode.secondary == [.source, .preview, .topics, .changes])
    for item in Mode.secondary {
      model.navigate(item)
      try check("More views • open " + item.rawValue, model.mode == item)
    }
    model.perform(.split)
    try check("Enter split • hide library", model.mode == .split && !model.sidebar)
    let scroll = WritingView.scrollableTextView()
    let editor = scroll.documentView as! WritingView
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 540, height: 350), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.contentView = scroll
    model.editor = editor
    editor.string = post.body
    window.makeFirstResponder(editor)
    func pick(_ text: String) {
      editor.setSelectedRange((editor.string as NSString).range(of: text))
      model.commandK()
    }
    pick("🐈 paragraph")
    try check(
      "Unicode selection • quote without sending",
      model.chat.quotes.first?.text == "🐈 paragraph" && model.assistant && model.chat.turns.isEmpty
        && model.chat.active == nil && !model.palette)
    pick("🐈 paragraph")
    try check("Same selection • deduplicate", model.chat.quotes.count == 1)
    pick("![Diagram](/chart.png)")
    try check(
      "Image Markdown • append context",
      model.chat.quotes.last?.text == "![Diagram](/chart.png)" && model.chat.quotes.count == 2)
    model.perform(.source)
    editor.string = post.text
    pick("title: Flow")
    try check(
      "Source front matter • block context", model.chat.quotes.count == 2 && model.error != nil)
    model.error = nil
    pick("One")
    try check("Source word • translate to body range", model.chat.quotes.last?.range.location == 0)
    let ambiguous = Quote.rendered("One", body: post.body)!
    try check("Duplicate preview text • context only", !ambiguous.matches(post.body))
    let q = model.chat.quotes[0]
    model.perform(.split)
    var proposal = Turn(
      provider: .codex, choice: EngineChoice(), request: "Rewrite", quotes: [q], sources: [],
      target: q, snapshot: post.body, answer: "cat", complete: false)
    model.accept(proposal)
    try check("Mock streaming • partial edits cannot apply", !model.changed)
    proposal.complete = true
    model.accept(proposal)
    try check(
      "Mock rewrite • stay in split",
      model.post.body.hasPrefix("One cat.") && model.mode == .split && model.post.meta == post.meta)
    model.open(Post("content/blog/other.md", "Second article"))
    try check("Switch post • isolate context", model.chat.quotes.isEmpty && model.mode == .split)
    model.perform(.write)
    try check(
      "Exit split • keep draft", model.mode == .write && model.post.body == "Second article")
    let queue = PreviewQueue<String>()
    for i in 0..<15 { queue.schedule(delay: .milliseconds(15)) { String(i) } }
    await queue.settle()
    try check("Rapid typing • latest revision wins", queue.value == "14" && !queue.building)
    queue.schedule(delay: .zero) { throw Failure("Malformed Markdown") }
    await queue.settle()
    try check(
      "Build error • keep last good page",
      queue.value == "14" && queue.issue == "Malformed Markdown")
    queue.schedule(delay: .zero) {
      Thread.sleep(forTimeInterval: 0.06)
      return "obsolete"
    }
    try await Task.sleep(for: .milliseconds(10))
    queue.schedule(delay: .zero) { "fixed" }
    await queue.settle()
    try check(
      "Superseded build • clear error and reject stale result",
      queue.value == "fixed" && queue.issue.isEmpty)
    queue.schedule(delay: .milliseconds(80)) { "late" }
    queue.stop(clear: true)
    await queue.settle()
    try check("Leave preview • ignore late work", queue.value == nil && !queue.building)
    print("Verified", steps, "states in", Int(Date().timeIntervalSince(started) * 1000), "ms")
  }
}
