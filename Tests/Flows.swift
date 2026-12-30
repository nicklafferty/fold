import AppKit
import Foundation
import SwiftUI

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
    do {
      let sample = String(repeating: "We interviewed forty marketers. How many build tools? Thirty seven people build tools. ", count: 6)
      let post = Post("story.md", sample)
      let hidden = Post("private.md", "---\ndraft: true\n---\n" + sample)
      let archive = VoiceNotes.candidates([post, hidden, Post("draft/story.md", sample)])
      try check("Profile excludes marked drafts", archive.map(\.path) == ["story.md"])
      let guide = try VoiceNotes.profile(archive)
      try check("Profile measures recurring words without attaching the article", guide.contains("marketers") && !guide.contains(sample))
      let ranked = VoiceNotes.relevant("Be brief.\n\nExample:\nMoon\n\nExample:\nRecipes\n\nExample:\nMarketing", for: "Marketing recipes")
      try check("Choose two relevant approved examples", ranked.contains("Marketing") && ranked.contains("Recipes") && ranked.contains("Be brief.") && !ranked.contains("Moon"))
      let a = VoiceNotes.request("Hello", guide: guide)
      let b = VoiceNotes.request("Hello", guide: "")
      try check("Blind comparison isolates the guide", a.message == b.message && a.system.hasPrefix(b.system) && a.system.contains(guide) && !b.system.contains(guide))
      var palette = CommandSearch()
      palette.query = "blind voice test"
      try check("Find the voice test", palette.current == .writeLikeMe)
      palette.query = "voice profile"
      try check("Find the voice profile", palette.current == .personalVoice)
    }
    let original = "Title\nI like cats.\nEnd"
    let edited = "Title\nI like dogs.\nEnd\nNew"
    let comparison = RevisionDiff(before: original, after: edited)
    try check("History • word emphasis preserves punctuation",
      comparison.blocks.first?.oldTokens.filter(\.changed).map(\.text) == ["cats"] &&
      comparison.blocks.first?.newTokens.filter(\.changed).map(\.text) == ["dogs"])
    try check("History • adjacent changes share Git context",
      comparison.hunks.count == 1 && comparison.blocks.count == 2 &&
      comparison.additions == 2 && comparison.deletions == 1)
    let uneven = RevisionDiff(before: "One\nTwo\nSame\nThree", after: "A\nSame\nB\nC")
    let paired = uneven.pairs(in: uneven.lines.indices)
    try check("Split diff realigns after unequal replacements",
      paired.count == 5 && paired[1].right == nil && paired[2].left?.text == "Same" &&
      paired[2].right?.text == "Same" && paired[4].left == nil)
    let gap = String(repeating: "\nunchanged", count: 9)
    let apart = RevisionDiff(before: "A"+gap+"\nB", after: "C"+gap+"\nD")
    try check("History • split distant hunks", apart.hunks.count == 2)
    for (a,b) in [("","First"), ("Last",""), ("🍎\n\nx\nx","🍏\nx\n"), (original,edited), ("a","a")] {
      let split = RevisionDiff(before: a, after: b)
      let rows = split.lines
      let pairs = split.pairs(in: rows.indices)
      try check("Split diff preserves both columns",
        pairs.compactMap { $0.left?.text } == rows.filter { $0.old != nil }.map(\.text) &&
        pairs.compactMap { $0.right?.text } == rows.filter { $0.new != nil }.map(\.text))
      try check("History • reconstruct both snapshots",
        rows.filter { $0.old != nil }.map(\.text).joined(separator:"\n") == a &&
        rows.filter { $0.new != nil }.map(\.text).joined(separator:"\n") == b)
    }

    do {
      let publishModel = Model()
      publishModel.store = Store(root: PreviewWorkspace.temporary())
      defer { try? FileManager.default.removeItem(at: publishModel.store.root) }
      let fresh = Post("content/blog/orchards.md", """
        ---
        title: Apple orchards
        ---
        It's worth noting that fruit production increased by 15%.

        I used the winter pruning guide to protect the trees.

        ```
        In conclusion, this is an example inside code.
        ```
        """)
      let old = Post("content/blog/pruning.md", """
        ---
        title: Winter pruning guide
        ---
        Local apple orchards benefit from a hard frost in January.
        """)
      let newDraft = Draft(base: "", text: fresh.text, isNew: true)
      let storagePath = publishModel.site.folder + "/" + fresh.path + ".json"
      try publishModel.store.save(newDraft, storagePath)
      publishModel.posts = [Post.placeholder(fresh.path, newDraft), old]
      publishModel.dirty.insert(fresh.id)
      let scan = Preflight(site: publishModel.site, selected: [fresh], older: [old],
        enabled: Set(PublishCheck.allCases), port: nil)
      let proposals = try await scan.run()
      for edit in proposals where edit.target != nil {
        let preview = edit.displayPreview(.midnight)
        try check("Render anchor in \(edit.kind.rawValue)", String(preview.characters) == edit.line.text
          && preview.runs.contains { $0.underlineStyle != nil } && edit.replacement.contains("]("))
      }
      try check("Pre-publish • filler and both link directions", proposals.map(\.kind) == [.prose,.outgoing,.incoming])
      let copy = Post("content/blog/check.md", """
        Experts agree that prices will fall next year.

        This marks a pivotal moment for the local market.

        It’s not a demo. It’s a whole new product.

        We sold five boxes, showcasing the power of local farming.

        Our cutting-edge technology is available today.

        Imagine a world where apples grow in winter.

        I walked in order to reach the market.

        > Studies show that apples grow on trees.

        She said "I walked in order to reach the market."

        I spent $42 in order to test [this tool](/blog/test/).
        """)
      let findings = try await scan.prose(copy)
      try check("Polish • six manual flags and one editable phrase", findings.count == 7 &&
        findings.filter { $0.advice != nil }.count == 6 && findings.last?.preview == "I walked to reach the market.")
      var refused = false
      do { try publishModel.applyPreflight(findings, for: scan.site) } catch { refused = true }
      try check("Polish • manual flags cannot be applied", refused)
      var action = CommandSearch()
      action.query = "review polish"
      try check("Polish • separate command", action.current == .polish)
      action.query = "push"
      try check("Push • separate command", action.current == .push)
      publishModel.open(publishModel.posts[0])
      publishModel.perform(.polish)
      try check("Polish • no GitHub dialog", publishModel.polishing && !publishModel.confirm)
      publishModel.polishing = false
      publishModel.perform(.push)
      try check("Push • bypass polish", !publishModel.polishing && publishModel.confirm)
      publishModel.confirm = false
      publishModel.selected = nil
      for fragment in ["on top", "just as", "on 13", "one of", "in 2027", "AI is", "building a"] {
        try check("Polish • reject \(fragment)",LinkPlan.anchorScore(fragment,title:fragment,line:fragment) == nil)
      }
      func intent(_ phrase: String, _ text: String, _ title: String) throws -> Bool {
        let target = Post("content/blog/guide.md", "---\ntitle: \(title)\n---\n")
        let plan = LinkPlan(site: scan.site, source: Post(fresh.path, text), target: target)
        return LinkPlan.matchesIntent(try plan.match(1, phrase), target: target)
      }
      try check("Polish • skip hiring links on author credentials",
        try !intent("product designer", "I work as a product designer for a small software company.", "How to hire a product designer"))
      try check("Polish • match action and role",
        try intent("product designer", "We are recruiting a product designer for our new team.", "How to hire a product designer"))
      try check("Polish • avoid truncating product versions",
        try !intent("Nimbus Studio", "We purchased Nimbus Studio 5 for the entire team.", "Nimbus Studio"))
      try check("Polish • distinguish a category roundup from transaction evidence",
        try !intent("editing tools", "The company acquired four editing tools last quarter.", "Best editing tools"))
      try check("Polish • ignore edition dates in a guide",
        try intent("building garden sheds", "I started building garden sheds in my spare time last summer.", "Building garden sheds [Updated August 2026]"))
      let specific = Post(fresh.id, "That's not a joke, it's me trying to write before sunrise.\n\nI made a point of writing every morning during the course of the trial.")
      let tight = try await scan.prose(specific)
      try check("Polish • preserve the personal aside and trim a wordy phrase",
        tight.count == 1 && tight[0].preview.hasSuffix("during the trial."))
      let duplicate = "These eight words introduce the same paragraph for everyone."
      let more = Post(fresh.id, duplicate + "\n\n" + duplicate +
        "\n\nBefore we begin, consider this example of a broad opening.\n\nThere is no one-size-fits-all solution to this problem.\n\nI pack and ship boxes on a weekly basis.")
      let extra = try await scan.prose(more)
      try check("Polish • repetition, setup, generic claims and frequency",
        extra.compactMap(\.advice).count == 3 && extra.last?.preview == "I pack and ship boxes weekly.")
      var learned = PolishHistory()
      let acceptedID = proposals[1].id
      for _ in 0..<3 { learned.record(proposals,accepted:[acceptedID]) }
      try publishModel.store.save(learned,PolishHistory.path(scan.site))
      var adapted = scan
      adapted.history = PolishHistory.read(publishModel.store,scan.site)
      try check("Polish • remember explicit feedback",try await adapted.run().map(\.kind) == [.outgoing])
      try check("Polish • site boundary",PolishHistory.read(publishModel.store,Site.all[1]).votes.isEmpty)
      try check("Polish • positive weight",adapted.history.weight(proposals[1]) == 3)
      for _ in 0..<5 { learned.record(findings,accepted:[]) }
      try check("Polish • advisory notes do not vote",learned.votes.count == 4)
      try check("Polish • reviewer totals survive reload",
        adapted.history.totals?["Local rules"]?.yes == 3 &&
        adapted.history.totals?["Local rules"]?.no == 3 * (proposals.count - 1))
      learned.record(proposals, accepted: [], reviewer: "Decider on this Mac")
      try check("Polish • separate rejection counts",
        learned.totals?["Decider on this Mac"]?.no == proposals.count)
      let off = Preflight(site: scan.site, selected: [fresh], older: [old], enabled: [], port: nil)
      try check("Pre-publish • disable checks", try await off.run().isEmpty)
      let skip = Preflight(site: scan.site, selected: [fresh], older: [old], enabled: Set(PublishCheck.allCases),
        port: 8080, client: Decider(transport: { _, data in
          let message = String(decoding: data, as: UTF8.self)
          let choice = message.contains("\"keep\"") ? "keep" : "none"
          let other = choice == "keep" ? "cut" : "option_1"
          return try JSONSerialization.data(withJSONObject: ["answers":["review":["choice":choice,
            "probabilities":[choice:0.98,other:0.02]]]])
        }))
      try check("Pre-publish • respect Decider abstentions", try await skip.run().isEmpty)
      try check("Polish • spacing scales with RAM", Decider.spacing(16) > Decider.spacing(24)
        && Decider.spacing(24) > Decider.spacing(32))
      try check("Polish • keep Decider verdicts", try await !skip.review(automatic: true).fallback)
      var busy = skip
      for gb in [8, 24] {
        busy.client = Decider(memoryGB: gb, pressureSample: { gb == 24 ? .critical : .normal }, transport: { _, _ in
          fatalError("Unsafe request")
        })
        let result = try await busy.review(automatic: true)
        try check("Polish • low memory fallback", result.fallback && result.edits.map(\.kind) == proposals.map(\.kind))
        try check("Polish • explicit Decider reports errors", (try? await busy.review(automatic: false)) == nil)
      }
      if ProcessInfo.processInfo.environment["FOLD_TEST_DECIDER"] == "1" {
        let live = Preflight(site: scan.site, selected: [fresh], older: [old], enabled: scan.enabled, port: 8080)
        print("Decider pre-publish fixture", try await live.run().map(\.kind))
      }
      var changedDraft = newDraft
      changedDraft.text += "Another edit"
      try publishModel.store.save(changedDraft, storagePath)
      var stale = false
      do { try publishModel.applyPreflight(proposals, for: scan.site) } catch { stale = true }
      try check("Pre-publish • reject stale batch", stale && publishModel.dirty.count == 1)
      try publishModel.store.save(newDraft, storagePath)
      try publishModel.applyPreflight(proposals, for: scan.site)
      let ready = try publishModel.pushItems()
      try check("Pre-publish • new and old in one PR", ready.count == 2 &&
        ready[0].post.text.contains("Fruit production increased by 15%.") &&
        ready[0].post.text.contains("In conclusion, this is an example inside code.") &&
        ready[0].post.text.contains("[winter pruning guide](/blog/pruning/)") &&
        ready[1].post.text.contains("[apple orchards](/blog/orchards/)"))
      try check("Pre-publish • no duplicate links", try await Preflight(site: scan.site, selected: [ready[0].post],
        older: [ready[1].post], enabled: scan.enabled, port: nil).run().isEmpty)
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
    do {
      let revisions = Model()
      revisions.store = Store(root: PreviewWorkspace.temporary())
      defer { try? FileManager.default.removeItem(at: revisions.store.root) }
      let post = Post(site.root + "blog/restore-test.md", "Original paragraph.")
      revisions.open(post)
      revisions.edit("Saved paragraph.")
      revisions.showHistory()
      try check("History • capture the open draft", revisions.showingHistory &&
        revisions.history.first?.after == "Saved paragraph.")
      revisions.showingHistory = false
      revisions.replace(with: post.text)
      let recovered = try revisions.store.history()
      try check("History • restore leaves the displaced draft recoverable",
        revisions.draft.text == post.text && recovered.contains {
          $0.author == "Restore" && $0.before == "Saved paragraph." && $0.after == post.text
        })
    }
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
    let otherIndex = try await batchModel.commandArticles(for: other)
    guard let match = otherIndex.first(where: { $0.path == destination.path }) else {
      throw Failure("Missing cross-site command result")
    }
    batchModel.jump(to: match)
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
    let session = batchModel.session
    let watch = ReviewRefresh(site: site, reviews: batchModel.pendingReviews[site] ?? [:])
    var checks = 0
    let openReview = try watch.check(git: Git(site)) { endpoint, _ in
      checks += 1
      precondition(endpoint.hasSuffix("/pulls/42"))
      return Data(#"{"state":"open","merged_at":null}"#.utf8)
    }
    try check("One check per batch, no fetch for open PR", checks == 1 && openReview.posts.isEmpty)
    let closedReview = try watch.check(git: Git(site)) { _, _ in
      Data(#"{"state":"closed","merged_at":null}"#.utf8)
    }
    try check("Closed unmerged PR keeps drafts", !closedReview.closed.isEmpty && closedReview.posts.isEmpty)
    var merged = watch
    merged.posts = batch.map(\.post)
    batchModel.edit(batchModel.draft.text + " while checking")
    try batchModel.applyMerged(merged)
    try check("Merge clears matching posts and keeps later typing without reopening editor",
      batchModel.dirty == [firstPost.path] && batchModel.session == session &&
      batchModel.draft.base == batch[0].post.text && batchModel.draft.text.hasSuffix(" while checking")
      && batchModel.draft.sent == nil && !batchModel.conflict && batchModel.changeCount(site) == 1)
    let mergedCopy = try batchModel.store.draft(site, batch[1].id)
    try check("Merged batch reconciles the other saved posts", mergedCopy?.sent == nil &&
      mergedCopy?.text == mergedCopy?.base && batchModel.pendingReviews[site]?.isEmpty == true)
    let river = Post(other.root + "blog/river.md",
      "---\r\ntitle: Test\r\nlayout: river\r\ndescription: \"Original\" # keep\r\n---\r\nBody 🐈")
    try check("Only visible Growth Circuit descriptions become subheadings",
      Subheading(river, site: other)?.text == "Original" && Subheading(river, site: site) == nil
      && Subheading(Post(river.path, river.text.replacingOccurrences(of: "layout: river", with: "")), site: other) == nil)
    dates.open(river)
    let sub = "Holly’s \"notes\": 40% #1"
    dates.editSubheading(sub)
    try check("Subheading round-trip keeps body, quotes, comments and line endings",
      dates.save(true) && Subheading(dates.post, site: other)?.text == sub &&
      dates.post.body == river.body && dates.prefix == dates.post.meta && dates.prefix.contains(" # keep\r\n"))
    var shortcutSearch = CommandSearch()
    shortcutSearch.query = "hotkeys"
    dates.perform(.shortcuts)
    try check("Command palette opens the shortcut reference", shortcutSearch.current == .shortcuts
      && dates.showSettings && dates.settingsTab == .shortcuts)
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
    let guide = Post("content/blog/old-name/index.md","---\ntitle: Café Strategy\nslug: new-slug\n---\nA guide.")
    let otherPost = Post("src/content/blog/new-slug.mdx","---\ntitle: Another guide\n---\nExample.")
    let jumpModel = Model()
    jumpModel.store = model.store
    jumpModel.site = Site.all[0]
    jumpModel.posts = [post,guide]
    jumpModel.open(post)
    let copyBoard = NSPasteboard.withUniqueName()
    defer { copyBoard.releaseGlobally() }
    let address = PostTitle.address(guide, site: Site.all[0])
    try check("Toolbar copies the public Hugo slug", address.map { PostTitle.copy($0, to: copyBoard) } == true
      && copyBoard.string(forType: .string) == "https://nicklafferty.com/blog/new-slug/")
    try check("Toolbar copies Growth Circuit URL", PostTitle.address(otherPost, site: Site.all[1])?.absoluteString == "https://growthcircuit.club/blog/new-slug")
    try check("Local drafts have no public URL", PostTitle.address(guide, site: .notebook) == nil)
    let customPost = Post("docs/post.md", "---\npermalink: https://example.org/guide/\n---\nBody")
    try check("An explicit permalink takes priority", PostTitle.address(customPost, site: Site.all[0])?.absoluteString == "https://example.org/guide/")
    let media = PreviewEmbed.find(#"""
      [Podcast](https://x.com/example/status/2137652617824305626).
      {{< tweet user="example" id="2137652617824305626" >}}
      {{< youtube-clip id="pgFqDXZTml4" start="74" >}}
      {{< youtube "HGxzd-eaLWs" >}}
      https://www.youtube.com/watch?v=HGxzd-eaLWs
      https://x.com.example.org/account/status/123
      `https://x.com/example/status/999`
      """#)
    try check("Only supported embeds, deduplicated in order", media.map(\.id) == ["x:2137652617824305626:0","youtube:pgFqDXZTml4:74","youtube:HGxzd-eaLWs:0"])
    try check("Player receives only normalized media", media[1].html.contains("youtube-nocookie.com/embed/pgFqDXZTml4?start=74") && !media[0].html.contains("example"))
    let formats = EmbedCatalog.detect(paths: ["config.toml", "layouts/shortcodes/youtube-clip.html", "layouts/shortcodes/spotify.html"], posts: [Post("content/a.md", """
      {{< tweet user="example" id="123" >}}
      {{< youtube HGxzd-eaLWs >}}
      """)], folder: "content/")
    var commands = CommandSearch()
    commands.query = "embed"
    try check("No unsupported embed commands", commands.rows.isEmpty)
    commands.catalog = formats
    try check("Three detected embeds", commands.rows.count == 3)
    commands.query = "embed x"
    try check("X alias", commands.current == .embedTweet)
    try check("Named Hugo tweet", formats.markup(.embedTweet, "https://x.com/davidsenra/status/2137652617824305626?s=20") == #"{{< tweet user="davidsenra" id="2137652617824305626" >}}"#)
    try check("YouTube clip", formats.markup(.embedVideo, "https://youtu.be/pgFqDXZTml4?t=74") == #"{{< youtube-clip id="pgFqDXZTml4" start="74" >}}"#)
    try check("Spotify", formats.markup(.embedPodcast, "https://open.spotify.com/episode/2aB2swgyXqbFA06AxPlFmr") == #"{{< spotify "2aB2swgyXqbFA06AxPlFmr" >}}"#)
    try check("Reject invalid handle", formats.markup(.embedTweet, "https://x.com/%22/status/123") == nil)
    try check("Separate paragraphs", EmbedCatalog.block("test", in: "😊\n\nend", at: 4) == "test\n\n")
    let activeHits = try await jumpModel.commandArticles(for:jumpModel.site)
    var finder = CommandSearch()
    finder.articles = activeHits + [ArticleHit(otherPost,site:Site.all[1])]
    try check("Palette hides posts until typing",finder.rows.count == DeskAction.allCases.filter(EmbedCatalog().supports).count)
    finder.query = "cafe strat"
    try check("Palette • partial title ignoring accents",finder.article?.path == guide.path)
    finder.articles.append(ArticleHit(Post("content/blog/internal-links.md", "A guide"),site:site))
    finder.query = "internal links"
    try check("Palette • article outranks a command alias",finder.article?.path == "content/blog/internal-links.md")
    finder.query = "new-slug"
    try check("Palette • custom slug and duplicate sites",finder.rows.count == 2 && finder.article?.path == guide.path)
    finder.step(1)
    try check("Palette • keyboard moves between posts",finder.article?.path == otherPost.path)
    finder.query = "https://growthcircuit.club/blog/new-slug/?source=test#intro"
    try check("Palette • URL selects the matching site",finder.rows.count == 1 && finder.article?.site == Site.all[1])
    finder.query = "/blog/new-slug/"
    jumpModel.edit(post.text + " Saved.")
    if let hit = finder.article { jumpModel.jump(to:hit) }
    let savedJump = try model.store.draft(jumpModel.site,post.path)
    try check("Palette • save before opening another post",jumpModel.selected?.path == guide.path && savedJump?.text.hasSuffix(" Saved.") == true)
    try model.store.save(Draft(base:post.text,text:post.text),jumpModel.site.folder + "/" + post.path + ".json")
    var search = CommandSearch()
    let firstActions = [DeskAction.chat, .cleanup, .learnedPhrases, .polish, .reviewCut, .distribute].map(CommandSearch.Result.command)
    try check("Writing commands lead the palette", search.rows.starts(with: firstActions))
    for (query, action) in [("remove ai writing", DeskAction.cleanup), ("review and polish", .polish), ("model", .scorecard), ("console search", .searchConsole), ("docs", .docs), ("update", .checkUpdates), ("fold version", .checkUpdates)] {
      search.query = query
      try check("Filter palette by words " + query, search.rows == [.command(action)])
    }
    model.perform(.checkUpdates)
    try check("Update command opens the checker", model.showingUpdateCheck)
    model.showingUpdateCheck = false
    search.query = ""
    try check("Clearing search restores writing commands", search.rows.starts(with: firstActions))
    let host = NSHostingView(rootView: CommandPalette(look: .midnight) { result in
      search.query = result?.rawValue ?? "dismissed"
    })
    let paletteWindow = NSWindow(contentRect: NSRect(x:0,y:0,width:514,height:426),styleMask:[.titled],backing:.buffered,defer:false)
    paletteWindow.contentView = host
    host.layoutSubtreeIfNeeded()
    guard let input = paletteWindow.firstResponder as? NSTextView else { throw Failure("Missing palette focus") }
    for letter in "model" { input.insertText(String(letter),replacementRange:input.selectedRange()) }
    try await Task.sleep(for:.milliseconds(40))
    input.doCommand(by:#selector(NSResponder.insertNewline(_:)))
    try check("Fast typing and Return select filtered command", search.query == DeskAction.scorecard.rawValue)
    paletteWindow.contentView = nil
    for term in ["learned", "learning", "my phrases", "habits", "patterns", "what fold has learned"] {
      search.query = term
      try check("Find learned phrases • " + term, search.current == .learnedPhrases)
    }
    let originalDraft = model.draft.text
    let learnedHost = NSHostingView(rootView: CommandPalette(look: .midnight) { result in
      if let result { model.perform(result) }
    })
    paletteWindow.contentView = learnedHost
    learnedHost.layoutSubtreeIfNeeded()
    guard let learnedInput = paletteWindow.firstResponder as? NSTextView else { throw Failure("Missing learned search focus") }
    learnedInput.insertText("learned", replacementRange: learnedInput.selectedRange())
    try await Task.sleep(for: .milliseconds(40))
    learnedInput.doCommand(by: #selector(NSResponder.insertNewline(_:)))
    try check("Open learned phrases directly without settings or draft changes",
      model.showingLearnedPhrases && !model.showSettings && !model.canSwitchSite && model.draft.text == originalDraft)
    model.showingLearnedPhrases = false
    paletteWindow.contentView = nil
    let handoff = PaletteHandoff()
    let field = NSTextField()
    paletteWindow.contentView = field
    handoff.begin(in: paletteWindow)
    try check("Palette owns keystrokes before layout", paletteWindow.firstResponder === handoff)
    for (letter, code) in [("m",46),("o",31),("d",2)] {
      let key = NSEvent.keyEvent(with:.keyDown, location:.zero, modifierFlags:[], timestamp:0,
        windowNumber:paletteWindow.windowNumber,context:nil,characters:letter,charactersIgnoringModifiers:letter,
        isARepeat:false,keyCode:UInt16(code))!
      paletteWindow.firstResponder?.keyDown(with:key)
    }
    paletteWindow.makeFirstResponder(field)
    handoff.deliver(to:field)
    try check("Letters before the first frame stay in order", field.currentEditor()?.string == "mod")
    paletteWindow.contentView = nil
    search = CommandSearch()
    search.step(-1)
    try check("Up • wrap to last item", search.current == .settings)
    search.step(1)
    try check("Down • wrap to AI chat", search.current == .chat)
    search.query = "sPLit"
    try check("Filter by alias • reset cursor", search.current == .split && search.index == 0)
    for (query, mode) in [("open split", DeskAction.split), ("open write", .write), ("write", .write)] {
      search.query = query
      try check("Command palette • " + query, search.current == mode && !mode.shortcut.isEmpty)
    }
    for term in ["model scorecard", "evals", "scoreboard"] {
      search.query = term
      try check("Scorecard search • " + term, search.current == .scorecard)
    }
    for term in ["theme", "appearance", "paper", "studio", "midnight"] {
      search.query = term
      try check("Theme command • " + term, search.current == .theme)
    }
    model.perform(.scorecard)
    try check("Open scores without starting an eval", model.assistant && model.chat.requestedEvalSheet == .scorecard
      && !model.chat.evalsEnabled && model.chat.active == nil && model.chat.quotes.isEmpty)
    model.chat.requestedEvalSheet = nil
    model.assistant = false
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
      Mode.secondary == [.source, .preview, .changes])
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
    editor.allowsUndo = true
    do {
      let source = "In conclusion, we utilize tools in order to write."
      let copy = Post(post.path, post.meta + source)
      model.edit(copy.text)
      editor.string = source
      editor.setSelectedRange(NSRange(location: 0, length: 2))
      model.perform(.writeLikeMe)
      guard let voice = model.voiceSession else { throw Failure("Missing personalized edit") }
      model.voiceSession = nil
      try check("Voice uses the selected text", voice.quote?.text == "In")
      model.edit(copy.text + "!")
      try check("Reject a stale voice selection", !voice.apply("At", to: model))
      model.edit(copy.text)
      try check("Apply just the voice selection", voice.apply("At", to: model) && editor.string == "At" + source.dropFirst(2) && model.post.meta == post.meta)
      editor.undoManager?.undo()
      model.edit(copy.text)
      try check("Undo a voice rewrite", editor.string == source)
      search.query = "ai tells"
      try check("AI tells command", search.current == .cleanup)
      model.perform(.cleanup)
      guard let review = model.cleanup else { throw Failure("Missing cleanup") }
      editor.string = source + "!"
      try check("Refuse stale cleanup", !model.applyCleanup(review, edits: [0: "Changed"]))
      editor.string = source
      try check("Clean up in one edit", model.applyCleanup(review, edits: [0: review.lines[0].proposed])
        && editor.string == "We use tools to write." && model.post.meta == post.meta)
      editor.undoManager?.undo()
      try check("Undo all voice edits", editor.string == source)
      model.cleanup = nil
      model.edit(post.text)
      editor.string = post.body
      editor.undoManager?.removeAllActions()
    }
    try check("Headerless Hugo post needs an intro", EmbedCatalog.needsIntro("  ", at: 2, hasHeader: false))
    model.pendingEmbed = (model.session, editor.string, editor.string.utf16.count, "{{< youtube HGxzd-eaLWs >}}")
    model.insertPendingEmbed()
    try check("Embed inserted below original", editor.string.hasPrefix(post.body) && editor.string.hasSuffix("{{< youtube HGxzd-eaLWs >}}"))
    editor.undoManager?.undo()
    try check("Embed undo", editor.string == post.body)
    try check("YouTube minute timestamp", formats.markup(.embedVideo, "https://youtu.be/pgFqDXZTml4?t=1m14s")?.contains("start=\"74\"") == true)
    try check("No commands for an unrelated site", EmbedCatalog.detect(paths: ["astro.config.mjs"], posts: [post], folder: "src/content/") == EmbedCatalog())
    let viewport = NSRect(x:0,y:400,width:500,height:300)
    for (top, height, expected) in [(430,40,400),(0,40,0),(900,40,795),(1490,10,1200),(950,400,950)] {
      let rect = NSRect(x:10,y:top,width:50,height:height)
      try check("Highlight • destination at " + String(top),
        WritingView.focusOffset(rect, viewport:viewport, height:1500) == CGFloat(expected))
    }
    let priorSelectionColor = editor.selectedTextAttributes[.backgroundColor] as? NSColor
    let originalFont = editor.font
    var customStyle = HighlightStyle()
    customStyle.set(.systemTeal, for:.adverb)
    let markSample = NSRange(location:0,length:1)
    for mark in Mark.allCases {
      editor.focusMark(markSample, mark:mark, style:customStyle)
      try check("Highlight • " + mark.name, editor.selectedRange() == markSample &&
        editor.selectedTextAttributes[.backgroundColor] as? NSColor == customStyle.color(mark) &&
        editor.font == originalFont && editor.string == post.body)
    }
    editor.setSelectedRange(NSRange(location:1,length:0))
    editor.selectionMoved()
    try check("Highlight • restore selection color", editor.selectedTextAttributes[.backgroundColor] as? NSColor == priorSelectionColor)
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
