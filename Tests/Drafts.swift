import AppKit
import CryptoKit
import SwiftUI
import Foundation
import Synchronization

@main struct Drafts {
  static func checkLicense() throws {
    let name = UUID().uuidString
    let d = UserDefaults(suiteName: name)!
    defer { d.removePersistentDomain(forName: name) }
    precondition(FoldBilling.orders.absoluteString == "https://app.onelink.com/")
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    let end = start.addingTimeInterval(604800)
    precondition(FoldLicense.access(d) == .eligible)
    precondition(FoldLicense.beginTrial(d, now: start) == .trial(end))
    d.set("added later", forKey: "fold.lastSite")
    precondition(FoldLicense.beginTrial(d, now: end.addingTimeInterval(-1)) == .trial(end))
    precondition(FoldLicense.access(d, now: end) == .expired)
    precondition(!FoldLicense.beginTrial(d, now: end).unlocked)
    precondition(!FoldLicense.access(d, now: start.addingTimeInterval(-1)).unlocked)
    d.removePersistentDomain(forName: name)
    d.set("previous install", forKey: "fold.lastSite")
    precondition(FoldLicense.beginTrial(d) == .permanent)
    let signer = Curve25519.Signing.PrivateKey()
    let message = "FOLD1." + String(repeating: "A", count: 43)
    let sig = try signer.signature(for: Data(message.utf8)).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    let code = message + "." + sig
    precondition(FoldLicense.valid(code, key: signer.publicKey.rawRepresentation))
    precondition(!FoldLicense.valid(code) && !FoldLicense.valid("") && !FoldLicense.valid("FOLD1.bad"))
    print("License verification, first run and existing installs passed")
  }
  @MainActor static func checkHighlights() {
    let sample = "Holly emailed Kelly and Emily. Quickly, Molly read Holly’s reply carefully."
    let adverbs = (Analysis(sample).marks[.adverb] ?? []).map { (sample as NSString).substring(with: $0) }
    precondition(adverbs == ["Quickly", "carefully"])
    let links = "✨ [Quickly](/blog/ai-agent-update-speaking-page-automatically/) (/blog/automatically/) [read](posts/slowly) ../really/ www.example.com/simply https://example.com/happily carefully."
    let prose = Analysis(links).marks[.adverb]!.map { (links as NSString).substring(with: $0) }
    precondition(prose == ["Quickly", "carefully"])
    let domain = "fold-highlight-test-" + UUID().uuidString
    let defaults = UserDefaults(suiteName:domain)!
    defer { defaults.removePersistentDomain(forName:domain) }
    var style = HighlightStyle()
    for mark in Mark.allCases {
      precondition(HighlightSettings.analysis.marks[mark]?.isEmpty == false)
      precondition(style.shows(mark))
    }
    style.hidden.insert(Mark.passive.rawValue)
    for palette in HighlightPalette.allCases {
      style.colors = palette.colors
      precondition(Set(style.colors).count == Mark.allCases.count)
      precondition(!style.shows(.passive) && style.shows(.adverb))
      for mark in Mark.allCases {
        let original = style.colors
        style.set(style.color(mark),for:mark)
        precondition(style.colors == original)
      }
    }
    style.set(.black,for:.adverb)
    precondition(style.ink(.adverb) == .white)
    style.colors = HighlightPalette.fold.colors
    style.save(defaults)
    precondition(HighlightStyle.load(defaults) == style && style.custom?[Mark.adverb.rawValue] == 0)
    style.setCustom("buzz phrase", true)
    style.setKept("research shows", true)
    style.save(defaults)
    precondition(HighlightStyle.load(defaults) == style)
    style.setKept("buzz phrase", true)
    style.setCustom("buzz phrase", false)
    precondition(style.customPhrases == nil && style.keptPhrases == ["research shows"])
    style.setKept("research shows", false)
    precondition(style.keptPhrases == nil)
    style.colors = Array(HighlightPalette.beach.colors.prefix(4))
    style.custom = [1, 2, 3, 4]
    style.save(defaults)
    let migrated = HighlightStyle.load(defaults)
    precondition(migrated.colors == HighlightPalette.beach.colors && migrated.custom?.prefix(4) == [1, 2, 3, 4])
    precondition(!migrated.shows(.passive) && migrated.shows(.tells))
    style.colors = []
    style.save(defaults)
    precondition(HighlightStyle.load(defaults) == HighlightStyle())
    let m = Model()
    m.perform(.highlightSettings)
    precondition(m.showSettings && m.settingsTab == .highlights)
    print("Highlight palettes, visibility, custom colors, persistence and settings shortcut passed")
  }
  static func checkPhraseLearning() throws {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    let learning = PhraseLearning(defaults)
    let site = Site.all[0]
    let store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: store.root) }
    func edit(_ before: String, _ after: String) -> Revision {
      Revision(time: Date(), site: site.name, path: "post.md", before: before, after: after, session: UUID())
    }
    let cut = edit("By my reckoning, we saved time.", "We saved time.")
    let rewrite = edit("By my reckoning we won.", "I think we won.")
    let third = edit("We saved, by my reckoning, hours.", "We saved hours.")
    let phrase = "by my reckoning"
    func suggestion(_ history: [Revision], _ style: HighlightStyle = HighlightStyle()) -> String? {
      learning.patterns(history, sites: [site], style: style).first?.phrase
    }
    var ai = third
    ai.author = "AI"
    precondition(suggestion([cut, cut, ai]) == nil)
    for r in [cut,rewrite,third] { try store.appendRevision(r) }
    let history = try PhraseLearning.recent(store)
    precondition(suggestion(history) == phrase)
    var style = HighlightStyle()
    style.setKept(phrase, true)
    precondition(suggestion(history, style) == nil)
    style.setCustom(phrase, true)
    precondition(suggestion(history, style) == nil)
    precondition(VoiceCleanup.scan(cut.before, custom: VoiceCleanup.customMatcher(style.customPhrases)).count == 1)
    for sample in ["# By my reckoning we won", "We used `by my reckoning` here", "See [by my reckoning](url)", "We work in order to win"] {
      let changed = sample.replacingOccurrences(of: phrase, with: "", options: .caseInsensitive)
        .replacingOccurrences(of: "in order to", with: "")
      precondition(PhraseLearning.cuts(edit(sample, changed)).isEmpty)
    }
    let undo = Revision(time: Date(), site: site.name, path: cut.path, before: cut.after, after: cut.before, session: cut.session)
    precondition(suggestion([undo, cut, rewrite]) == nil)
    precondition(PhraseLearning.cuts(edit("By my reckoning.\nWe won.", "We won."))[phrase] == true)
    precondition(PhraseLearning.cuts(edit("In conclusion, we won.", "We won.")).isEmpty)
    precondition(PhraseLearning.cuts(edit("By my reckoning we won.", "We won by my reckoning.")).isEmpty)
    let first = edit("We actually met Tuesday. I wrote a short note.", "We met Tuesday. I sent a much longer note.")
    let other = Site.all[1]
    let second = Revision(time: Date(), site: other.name, path: "other.md", before: "She actually wrote it.", after: "She wrote it.", session: UUID())
    precondition(suggestion([first,second]) == nil)
    let combined = learning.patterns([first,first,second], sites: [site,other], style: style)
    precondition(combined.first?.phrase == "actually" && combined.first?.count == 2 && combined.first?.direct == 2)
    let broad = edit("We found the little hidden detail before lunch.", "We found it before lunch.")
    let another = edit("His hidden detail took hours to find.", "His note took hours to find.")
    precondition(learning.patterns([broad,another], sites: [site], style: style).first?.phrase == "hidden detail")
    precondition(PhraseLearning.cuts(edit("~~~\nWe actually wrote.\n~~~", "~~~\nWe wrote.\n~~~")).isEmpty)
    learning.dismiss(phrase)
    precondition(PhraseLearning(defaults).patterns(history, sites: [site], style: HighlightStyle()).isEmpty)
  }

  static func checkTellHistory() {
    let name = UUID().uuidString
    let defaults = UserDefaults(suiteName: name)!
    defer { defaults.removePersistentDomain(forName: name) }
    func plan(_ body: String) -> VoiceCleanup {
      VoiceCleanup(session: UUID(), body: body, hits: VoiceCleanup.scan(body))
    }
    let repeated = plan("Utilize tools.\nWe utilize tools.")
    let second = repeated.lines[1].id
    func skip(_ review: VoiceCleanup) -> [String] {
      TellHistory(defaults).finish(review, skipped: Set(review.lines.map(\.id)), applied: [:])
    }
    let history = TellHistory(defaults)
    precondition(skip(repeated).isEmpty)
    // Untouched rows and Decider holds never enter the manual skip set.
    precondition(history.finish(repeated, skipped: [], applied: [:]).isEmpty)
    precondition(skip(repeated).isEmpty)
    precondition(skip(plan("✨ We utilize tools.")) == ["utilize"])
    precondition(skip(repeated).isEmpty) // Not now starts a fresh count.
    precondition(skip(repeated).isEmpty)
    precondition(history.finish(repeated, skipped: [0], applied: [second: "We use tools."]).isEmpty)
    precondition(skip(repeated).isEmpty)
    precondition(skip(repeated).isEmpty)
    history.reset(["utilize"])
    precondition(skip(repeated).isEmpty)
    let advice = plan("Research shows it works.")
    let mixed = plan("Research shows we utilize tools.")
    precondition(skip(advice).isEmpty)
    precondition(skip(mixed).isEmpty)
    precondition(skip(mixed) == ["utilize"])
    precondition(skip(advice).isEmpty)
    precondition(skip(advice) == ["research shows"])
    let pair = plan("We utilize tools in order to publish.")
    precondition(skip(pair).isEmpty && skip(pair).isEmpty)
    precondition(skip(pair) == ["in order to", "utilize"])
    print("AI tell suggestions, per-review counts, manual skips and preference resets passed")
  }

  @MainActor static func checkTellIndex() async throws {
    for (_, example) in VoiceCleanupSheet.examples {
      precondition(!VoiceCleanup.scan(example + " we write.").isEmpty, example)
    }
    let index = TellIndex()
    let samplePost = Post("blog/one.md", "In conclusion, we utilize tools in order to write.")
    let scanStore = Store(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    func matches(_ posts: [Post], kept: Set<String>? = nil, dirty: Set<String> = []) async throws -> TellIndex.Summary? {
      try await index.scan(posts: posts, site: Site.all[0], store: scanStore, dirty: dirty, kept: kept)[samplePost.path]
    }
    let custom = try await index.scan(posts: [samplePost], site: Site.all[0], store: scanStore,
      dirty: [], kept: ["utilize"], custom: ["tools"])
    precondition(custom[samplePost.path]?.count == 3 && custom[samplePost.path]?.help.contains("“tools”") == true)
    let initial = try await matches([samplePost])
    precondition(initial?.help.contains("“tools”") == false)
    let filtered = try await matches([samplePost], kept: ["utilize"])
    let changedPost = try await matches([Post(samplePost.path, "We write.")])
    try scanStore.save(Draft(base: samplePost.text, text: "We utilize tools."), Site.all[0].folder + "/" + samplePost.path + ".json")
    let localCount = try await matches([samplePost], dirty: [samplePost.path])
    try FileManager.default.removeItem(at: scanStore.root)
    precondition(initial?.count == 3 && filtered?.count == 2 && changedPost?.count == 0 && localCount?.count == 1)
    precondition(TellIndex.fill(1) == 0 && TellIndex.fill(2) == 0.25 && TellIndex.fill(10) == 1)
    precondition(initial?.help.contains("“In conclusion,”") == true && filtered?.help.contains("utilize") == false)
    precondition(changedPost?.help == "" && localCount?.help.contains("“utilize”") == true)
    let repeated = try await matches([Post(samplePost.path, "Utilize this. We utilize that.")])
    let revised = try await matches([Post(samplePost.path, "✨ We utilize tools in order to write.")])
    precondition(repeated?.help.contains("“Utilize” ×2") == true)
    precondition(revised?.count == repeated?.count && revised?.help.contains("“in order to”") == true)
    let many = try await matches([Post(samplePost.path, "We utilize a myriad of tools in order to delve into a plethora of ideas at this point in time due to the fact that we make use of each and every one.")])
    precondition(many?.count == 9 && many?.help.contains("+ 1 more phrase") == true)
  }

  @MainActor static func main() async throws {
    let pages = SettingsGroup.allCases.flatMap(\.pages)
    precondition(Set(pages) == Set(WritingTab.allCases) && pages.count == WritingTab.allCases.count)
    for group in SettingsGroup.allCases {
      precondition(!group.pages.isEmpty && group.pages.allSatisfy { $0.group == group })
    }
    checkHighlights()
    checkTellHistory()
    try checkPhraseLearning()
    try await checkTellIndex()
    let sampleVoice = "It’s worth noting that we utilize 42 tools in order to ship. In conclusion, we delve into costs.\r\n\r\n🐈 Experts agree this is a game-changer.\r\n"
    let voiceScan = Analysis(sampleVoice)
    let plan = VoiceCleanup(session: UUID(), body: sampleVoice, hits: voiceScan.tells)
    precondition(voiceScan.marks[.tells]?.count == 7 && plan.lines.count == 2)
    precondition(plan.lines[0].proposed == "We use 42 tools to ship. We explore costs.")
    precondition(plan.lines[1].proposed == plan.lines[1].original)
    precondition(plan.applying([0: plan.lines[0].proposed]) == "We use 42 tools to ship. We explore costs.\r\n\r\n🐈 Experts agree this is a game-changer.\r\n")
    precondition(plan.applying([0: "  "]) == sampleVoice)
    let literal = """
    ## Let’s dive in
    > In conclusion, we utilize tools.
    <!--
    We utilize hidden markup.
    -->
    ~~~swift
    We utilize a game-changer.
    ~~~
    `utilize` [game-changer](https://example.com/utilize) {{< utilize >}}
    “We utilize” and "game-changer" and ‘experts agree’.
    ![game-changer](/utilize.png)
    I found a robust estimate. It's crucial. I paid $29.
    ```
    This is a game changer.
    """
    precondition(VoiceCleanup.scan(literal).isEmpty)
    for line in ["It’s not just hype. It’s a problem.", "Studies show this works.", "Here’s the kicker.",
      "We tried a holistic approach.", "We saved $50, underscoring the importance of planning."] {
      precondition(VoiceCleanup.scan(line).first?.replacement == nil && !VoiceCleanup.scan(line).isEmpty, line)
    }
    for text in ["Profound’s research shows a shift.", "We saw that Profound's research suggests a shift."] {
      precondition(VoiceCleanup.scan(text).isEmpty, text)
    }
    let cues = "Research shows a shift. Recent research suggests another."
    precondition(VoiceCleanup.scan(cues).count == 2)
    let personalText = "✨ Big Win. Big winners. C++ a.b axb. We utilize tools. `big win` [big win](/big-win)"
    var check = Analysis(personalText, custom: ["big win", "c++", "a.b"])
    precondition(check.tells.count == 4 && check.tells.last?.replacement == "use")
    precondition(check.tells.first?.replacement == nil)
    check.filterTells(in: personalText, keeping: ["big win"], custom: ["big win"])
    precondition(check.tells.count == 1)
    check.filterTells(in: personalText, keeping: nil, custom: ["big win"])
    precondition(check.tells.count == 2)
    var personalized = voiceScan
    personalized.filterTells(in: sampleVoice, keeping: ["it's worth noting that", "utilize"])
    precondition(personalized.marks[.tells]?.count == 5)
    personalized.filterTells(in: sampleVoice, keeping: nil)
    precondition(personalized.tells.count == 7)
    let longPost = String(repeating: sampleVoice, count: 150)
    let startScan = ContinuousClock.now
    let totalHits = VoiceCleanup.scan(longPost).count
    precondition(totalHits == 1050)
    print("Voice cleanup passed. \(longPost.utf16.count) UTF-16 units, \(totalHits) hits in \(startScan.duration(to: .now))")
    try await SocialTests.run()
    try checkLicense()
    try checkPushConflict()
    try checkDockIcon()
    await checkProviderCatalog()
    checkComparisonSelection()
    try await LocalReviewTests.run()
    try await MaintenanceTests.run()
    try checkArtwork()
    await checkReleaseNotice()
    try! checkUpdateRestart()
    checkStreamingReply()
    try await checkEditUndo()
    try await checkCaretPaint()
    try await checkProfileCache()
    try checkNewPosts()
    try await checkFirstRun()
    try await Flows.run()
    try checkLinks()
    try checkTrials()
    for site in Site.all {
      let index = TopicIndex(try Git(site).posts(), site)
      for target in index.isolated.prefix(5) {
        for source in index.suggestions(target) {
          let plan = LinkPlan(site: site, source: source, target: target)
          precondition(LinkPlan.valid(plan.route))
          for candidate in plan.candidates() {
            precondition(candidate.line.text.contains(candidate.anchor))
          }
        }
      }
      var total = 0
      for group in index.groups.values {
        let blocks = SkylineBlock.layout(group, index, CGSize(width: 200, height: 123))
        for b in blocks {
          let rect = b.top.boundingRect
          let center = CGPoint(x: rect.midX, y: rect.midY)
          precondition(blocks.last(where: { $0.contains(center) })?.post.id == b.post.id)
          precondition(
            index.queue(b.post, topic: index.topics[b.post.id]).contains { $0.id == b.post.id })
          precondition(b.gap == (index.incoming[b.post.id] == nil))
          total += 1
        }
      }
      precondition(total == index.posts.count)
      print(site.name, total, "skyline hit targets and link queues passed")
    }
    try checkLearning()
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    let m = Model()
    m.store = Store(root: dir)
    let file = Post("content/blog/abc.md", "+++\ntitle = \"Test\"\n+++\n\nHello 🐈 really nice.")
    m.open(file)
    m.edit(file.meta + "\nHello 🐈 nice.")
    try await Task.sleep(for: .milliseconds(650))
    let saved = try m.store.draft(m.site, file.path)
    precondition(saved?.text == m.draft.text)
    precondition(m.save(true))
    let second = Model()
    second.store = m.store
    second.open(file)
    precondition(second.post.body == "\nHello 🐈 nice.")
    second.scope = (second.post.body as NSString).range(of: "nice")
    second.applyAI("lovely")
    precondition(second.post.text == file.meta + "\nHello 🐈 lovely.")
    m.voiceWriter.flush()
    let voice = try String(contentsOf: dir.appendingPathComponent("Voice.md"), encoding: .utf8)
    precondition(!voice.contains("lovely") && voice.contains("nice"))
    let q = Quote(text: "lovely", range: (second.post.body as NSString).range(of: "lovely"))
    second.chat.add(q)
    second.chat.add(q)
    second.chat.add(Quote(text: "Hello", range: (second.post.body as NSString).range(of: "Hello")))
    precondition(second.chat.quotes.count == 2)
    do {
      let plan = RefreshPlan(before: "A\nB\nC\nD\nE\n", after: "A\nOne\nTwo\nD\nE\nAdded\n")
      precondition(plan.changes.count == 3)
      precondition(plan.result([]) == "A\nB\nC\nD\nE\n")
      precondition(plan.result([plan.changes[1]]) == "A\nB\nTwo\nD\nE\n")
      precondition(plan.result(Set(plan.changes)) == "A\nOne\nTwo\nD\nE\nAdded\n")
      let custom = plan.result([plan.changes[0]], edits: [plan.changes[0]: "My line 🐈", plan.changes[1]: "Ignored"])
      precondition(custom == "A\nMy line 🐈\nC\nD\nE\n")
      let original = "## First\n\nIntro\n\nOld quote\n\n![Art](art.gif)\n\n## Second\n\nOld ending"
      let proposed = "## First\n\nIntro\n\n## Second\n\nNew ending"
      let grouped = RefreshPlan(before: original, after: proposed)
      precondition(grouped.sections.map(\.title) == ["First", "Second"])
      precondition(grouped.sections.flatMap(\.changes) == grouped.changes)
      precondition(grouped.result(Set(grouped.sections[0].changes)) == proposed.replacingOccurrences(of: "New ending", with: "Old ending"))
      precondition(grouped.result(Set(grouped.changes)) == proposed)
      let acceptedSection = Set(grouped.sections[0].changes)
      let myVersion = "## First\n\nMy wording 🐈\n\nOne more line.\n"
      precondition(grouped.result(acceptedSection, passages: [0: myVersion]) == myVersion + "\n## Second\n\nOld ending")
      precondition(grouped.result([], passages: [0: myVersion]) == original)
      precondition(grouped.suggestion(grouped.sections[0], kept: acceptedSection, edits: [:]) == "## First\n\nIntro\n\nOld quote\n\n![Art](art.gif)\n")
      precondition(grouped.result(Set(grouped.changes), passages: [0: myVersion]) == myVersion + "\n## Second\n\nNew ending")
      let spacingOnly = RefreshPlan(before: "A\n\nB", after: "A\nB")
      precondition(spacingOnly.sections.count == 1 && spacingOnly.sections[0].changes == spacingOnly.changes)
      let fenced = RefreshPlan(before: "## Example\n```\n# old\n```\nEnd", after: "## Example\n```\n# new\n```\nDone")
      precondition(fenced.sections.map(\.title) == ["Example"])
      let long = RefreshPlan(before: String(repeating: "old\n", count: 400), after: String(repeating: "new\n", count: 400))
      precondition(long.sections.count == 2 && long.sections.flatMap(\.changes) == long.changes)
      let windows = RefreshPlan(before: "A\r\n🐈\r\nB\r\n", after: "A\nB\n")
      precondition(windows.result(Set(windows.changes), passages: [0: "My\nwords\n"]) == "My\r\nwords\r\n")
      precondition(windows.result(Set(windows.changes)) == "A\r\nB\r\n")
      let refresh = Model()
      refresh.store = m.store
      refresh.open(Post("content/blog/refresh.md", "---\ntitle: Test\n---\nA\nB\nC"))
      let body = refresh.post.body
      let conversation = refresh.chat
      conversation.startAudit()
      conversation.request = "Keep my story"
      let report = AuditReport("**Structure**\nMove this section.\n**Questions for me**\n1. Which year?\n2. Any examples?")
      precondition(report.findings == ["**Structure**", "Move this section."])
      precondition(report.questions == ["Which year?", "Any examples?"])
      precondition(report.response([0: "2024"], notes: "Source") == "Which year?\n2024\n\nSource")
      precondition(AuditReport("## Questions for me\n- Why?").questions == ["Why?"])
      let audit = try conversation.auditInput(.codex, body: body)
      let packet = try conversation.build(.codex, refresh, refresh.settings)
      precondition(packet.message.contains("Audit the post") && packet.message.contains(body))
      conversation.turns.append(Turn(provider: .codex, choice: EngineChoice(), request: conversation.request,
        quotes: [], sources: [], target: nil, snapshot: body, answer: "Which year?", complete: true, audit: audit))
      conversation.request = "2024"
      conversation.rewrite = true
      var settings = refresh.settings
      settings.history = 0
      settings.auditPrompt = "Audit my citations"
      settings.refreshPrompt = "Keep every heading"
      let saved = try JSONDecoder().decode(PromptSettings.self, from: JSONEncoder().encode(settings))
      precondition(saved.refreshInstructions(drafting: false) == "Audit my citations")
      let planPrompt = try conversation.build(.codex, refresh, saved)
      precondition(planPrompt.system.contains("Keep every heading") && !planPrompt.system.contains("Audit my citations"))
      for value in ["2024", "Keep my story", "Which year?", "Return only replacement Markdown"] {
        precondition(planPrompt.message.contains(value))
      }
      do {
        _ = try conversation.auditInput(.codex, body: body + "!")
        preconditionFailure("Stale audit")
      } catch is Failure {}
      conversation.startAudit()
      precondition(conversation.previousAudit == nil)
      conversation.auditSession = nil
      conversation.request = ""
      let whole = Quote(text: body, range: NSRange(location: 0, length: body.utf16.count))
      let t = Turn(provider: .codex, choice: EngineChoice(), request: "Refresh", quotes: [],
        sources: [], target: whole, snapshot: body, answer: "First\nSecond\nC", complete: true,
        threadID: refresh.chat.id)
      refresh.chat.turns.append(t)
      let edits = RefreshPlan(before: body, after: t.replacement)
      let partial = edits.result([edits.changes[0]])
      refresh.edit(refresh.post.text + "!")
      precondition(!refresh.applyRefresh(t, body: partial))
      refresh.edit(refresh.post.meta + body)
      precondition(refresh.applyRefresh(t, body: partial))
      precondition(refresh.post.text == "---\ntitle: Test\n---\nFirst\nB\nC")
      precondition(refresh.chat.turns.last?.decision == .applied)
    }
    let proposal = Turn(
      provider: .codex, choice: EngineChoice(), request: "Tighten", quotes: second.chat.quotes,
      sources: [], target: q, snapshot: second.post.body, answer: "good", complete: true)
    second.edit(second.post.text + "!")
    let manual = second.post.text
    second.accept(proposal)
    precondition(second.post.text == manual)
    second.edit(file.meta + "\nHello 🐈 lovely.")
    second.accept(proposal)
    precondition(second.post.body == "\nHello 🐈 good.")
    do {
      let draft = Post("content/blog/repeated.md", file.meta + "nice 🍎 nice.\n\nTwo\nlines here.")
      let model = Model()
      model.store = m.store
      model.open(draft)
      let chat = model.chat
      let last = (draft.text as NSString).range(of: "nice", options: .backwards)
      let selection = Quote.selected(last, in: draft.text, post: draft, source: true)!
      chat.select(selection, in: draft.body)
      precondition(chat.rewrite && !chat.quotes[0].matches(draft.body + "!"))
      let context = Quote.rendered("Two", body: draft.body)!
      chat.select(context, in: draft.body)
      precondition(chat.quotes.count == 2 && chat.quotes.first?.id == selection.id)
      chat.remove(selection)
      precondition(!chat.rewrite)
      chat.remove(context)
      chat.select(Quote.rendered("nice", body: draft.body)!, in: draft.body)
      precondition(!chat.rewrite)
      chat.quotes = []
      chat.select(selection, in: draft.body)
      var edit = Turn(provider: .codex, choice: EngineChoice(), request: "Simplify",
        quotes: chat.quotes, sources: [], target: chat.quotes.first, snapshot: draft.body,
        answer: "clear", threadID: chat.id)
      chat.turns = [edit]
      precondition(!model.canApply(edit) && model.inlineProposal(in: chat) == nil)
      edit.complete = true
      chat.turns = [edit]
      precondition(model.canApply(edit) && model.inlineProposal(in: chat)?.id == edit.id)
      precondition(model.inlineProposal(in: Conversation()) == nil)
      chat.quotes = []
      model.refine(edit)
      chat.request = "Rewrite the whole paragraph."
      var noHistory = PromptSettings()
      noHistory.history = 0
      noHistory.voice = false
      noHistory.enabled = []
      let retry = try chat.build(.codex,model,noHistory)
      precondition(retry.message.contains("Previous suggestion") && retry.message.contains("clear"))
      precondition(chat.refining?.id == edit.id && model.post.body == draft.body)
      chat.cancelRefinement()
      chat.request = ""
      precondition(chat.refining == nil && model.canApply(edit))
      model.draft.text += "!"
      precondition(model.inlineProposal(in: chat) == nil)
      model.draft.text = draft.text
      chat.decide(edit, .declined)
      precondition(model.inlineProposal(in: chat) == nil)
      model.accept(edit)
      precondition(model.post.text == draft.text && chat.turns[0].decision == .declined)
      chat.turns = [edit]
      model.accept(edit)
      precondition(model.post.body == "nice 🍎 clear.\n\nTwo\nlines here.")
      precondition(chat.turns[0].decision == .applied)
      let block = Quote.rendered("\n\nTwo\nlines ", body: model.post.body)!
      let multiline = Turn(provider: .codex, choice: EngineChoice(), request: "Condense",
        quotes: [block], sources: [], target: block, snapshot: model.post.body,
        answer: " One line\n", complete: true, threadID: chat.id)
      chat.turns.append(multiline)
      precondition(model.inlineProposal(in: chat)?.id == multiline.id)
      model.accept(multiline)
      precondition(model.inlineProposal(in: chat) == nil)
      precondition(model.post.body == "nice 🍎 clear.\n\nOne line here.")
      let initial = model.post.body
      let target = Quote.rendered("One line", body: initial)!
      let choices = [Provider.codex, .claude].map { provider in
        Turn(provider:provider, choice:EngineChoice(), request:"Shorten", quotes:[target], sources:[],
          target:target, snapshot:initial, answer:provider == .codex ? "One" : "A line", complete:true, threadID:chat.id)
      }
      for blind in [true,false] {
        var round = EditEval(blind:blind, total:2, request:"Shorten")
        precondition(!round.showAll)
        round.entries = choices
        for flag in [true,false] {
          round.showAll = flag
          precondition(blind ? round.name(0) == "A" : round.name(0).contains(choices[0].modelLabel))
        }
        precondition(!round.ready)
        round.finished = 2
        precondition(round.name(0).contains("Codex") != blind)
        chat.evalsEnabled = true
        chat.evaluation = round
        model.pickEval(choices[1])
        precondition(model.post.body == initial && chat.evalsEnabled)
        chat.skipEval()
        precondition(chat.evaluation!.name(0).contains("Codex") && model.post.body == initial)
        var scores = EvalScores()
        scores.record(chat.evaluation!, winner:choices[0])
        precondition(scores.blind.isEmpty && scores.named.isEmpty)
        scores.record(round, winner:choices[0])
        let table = blind ? scores.blind : scores.named
        precondition(table[choices[0].modelLabel]?.wins == 1 && table[choices[1].modelLabel]?.wins == 0)
        precondition((blind ? scores.named : scores.blind).isEmpty)
        chat.evaluation = round
      }
      chat.evalsEnabled = true
      chat.rewrite = true
      model.pickEval(choices[0])
      precondition(!chat.evalsEnabled && !chat.rewrite)
      precondition(chat.evaluation?.winner == choices[0].id && chat.evaluation?.closed == true)
      precondition(model.post.body == initial.replacingOccurrences(of:"One line",with:"One"))
      precondition(!model.canApply(choices[0]))
    }
    let other = Post("content/blog/xyz.md", "---\ncategory: Writing\n---\n[hello](/blog/abc/)")
    second.open(other)
    precondition(second.chat.quotes.isEmpty)
    let index = TopicIndex([file, other], second.site)
    precondition(index.links[other.path] == [file.path] && index.edges.count == 1)
    print("Multiple quotes, safe rewrite, article isolation and topic edges passed")
    var cfg = PromptSettings()
    do {
      let chat = Conversation()
      let excerpt = "Opening\n\n![" + String(repeating: "Long chart description ", count: 24)
        + "](/images/chart.png)\n\nLast line after the chart."
      let quote = Quote(text: excerpt, range: NSRange(location: NSNotFound, length: 0))
      precondition(quote.containsMarkdownImage)
      precondition(!Quote(text: "[link](url)", range: quote.range).containsMarkdownImage)
      chat.add(quote)
      chat.request = "What does this say?"
      for provider in Provider.allCases {
        let packet = try chat.build(provider, second, cfg)
        precondition(packet.message.contains("Quote 1\n" + excerpt))
      }
    }
    do {
      let repo = dir.appendingPathComponent("image-fixture")
      let site = Site(name: "Fixture", folder: "fixture", slug: "example/fixture",
        branch: "main", root: "content/", location: repo.path)
      let git = Git(site)
      let fm = FileManager.default
      let images = repo.appendingPathComponent("static/charts")
      try fm.createDirectory(at: images, withIntermediateDirectories: true)
      let sample = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("Resources/FolioMark.png")
      try fm.copyItem(at: sample, to: images.appendingPathComponent("chart 1.png"))
      try fm.createSymbolicLink(at: images.appendingPathComponent("linked.png"), withDestinationURL: sample)
      try git.run(["init","-q"])
      try git.run(["add","static"])
      let tree = try git.run(["write-tree"]).trimmingCharacters(in: .whitespacesAndNewlines)
      try git.run(["update-ref", git.ref, tree])
      try fm.removeItem(at: images.appendingPathComponent("chart 1.png"))
      let text = """
        Intro

        ![A](/charts/chart%201.png?v=2)
        ![B](/charts/chart%201.png)
        ![Outside](https://example.org/unrelated.png)
        ![Symlink](/charts/linked.png)
        ![Traversal](../../private.png)
        \u{60}![Example](/ignored.png)\u{60}
        """
      let q = Quote.rendered(text, body: text)!
      precondition(WritingRequest.bridge(for: []) == WritingRequest.bridge)
      let imageBridge = WritingRequest.bridge(for: ["quote-1.png", "quote-2.png"])
      precondition(imageBridge.contains("quote-1.png, quote-2.png") && imageBridge.contains("viewer"))
      let imagesFound = ChatAttachments.prepare([q], site: site, post: "content/blog/post.md")
      precondition(imagesFound.photos.map(\.name) == ["chart 1.png"] && imagesFound.skipped == 3)
      precondition(NSImage(data: imagesFound.photos[0].data) != nil)
      let original = "First.\r\n \r\nSecond.\r\n\r\nLast."
      let target = Quote.rendered(original, body: original)!
      var shortened = Turn(provider: .codex, choice: EngineChoice(), request: "Tighten",
        quotes: [target], sources: [], target: target, snapshot: original, answer: "First!", complete: true)
      precondition(Turn.paragraphs(original) == 3 && shortened.missingParagraphs != nil && !shortened.hasChange)
      shortened.answer = "First!\n\nSecond!\n\nLast!"
      precondition(shortened.missingParagraphs == nil && shortened.hasChange)
      print("Quoted images, Git-only resolution, deduplication and partial edit protection passed")
    }
    let initial = try second.chat.build(.codex, second, cfg)
    precondition(initial.system.count < 1200 && !initial.system.contains("Nick"))
    for (prompt, task) in [
      ("Fix typos", WritingTask.proof), ("Where do I lose the reader?", .review),
      ("Tighten this", .edit), ("Does this sound like me?", .voice), ("Suggest an SEO title", .seo),
      ("Make a LinkedIn post", .social),
    ] {
      second.chat.request = prompt
      precondition(second.chat.task == task)
      let packet = try second.chat.build(.codex, second, cfg)
      print(task.rawValue, packet.system.count, packet.reasons)
      precondition(packet.system.count < 5600)
      if task == .proof { precondition(packet.reasons == ["Site and title"]) }
    }
    second.chat.request = "Tighten the opening in my voice."
    let personal = try second.chat.build(.codex, second, cfg)
    let growth = Site.all[1]
    let community = try cfg.plan(growth, task: .voice, request: second.chat.request)
    if cfg.enabled.contains("formats") {
      precondition(community.blocks.joined().contains("Growth Circuit"))
    }
    if cfg.enabled.contains("samples") {
      precondition(personal.system.contains("Personal writing samples"))
    }
    precondition(!community.blocks.joined().contains("Personal writing samples"))
    second.chat.forcedTask = .proof
    let minimal = try second.chat.build(.codex, second, cfg)
    precondition(minimal.reasons == ["Site and title"])
    second.chat.forcedTask = nil
    let sampleText =
      "## nicklafferty.com / content/blog/xyz.md\n\n- CURRENT\n+ skip\n\n## Growth Circuit / other.md\n\n- OTHER SITE\n+ skip\n\n## nicklafferty.com / content/blog/another.md\n\n- RIGHT SITE\n+ take"
    try sampleText.write(
      to: dir.appendingPathComponent("Voice.md"), atomically: true, encoding: .utf8)
    let scoped = try second.chat.build(.codex, second, cfg)
    precondition(
      scoped.message.contains("RIGHT SITE") && !scoped.message.contains("OTHER SITE")
        && !scoped.message.contains("CURRENT"))
    second.chat.request = ""
    print("Routing, site boundaries and task override passed")
    do {
      var options = PromptSettings()
      precondition(options.passageContext == .nearby)
      let legacyData = try JSONEncoder().encode(options)
      let upgraded = try JSONDecoder().decode(PromptSettings.self, from: legacyData)
      precondition(upgraded.nearby == nil && upgraded.passageContext == .nearby)
      options.full = true
      let upgradedFull = try JSONDecoder().decode(PromptSettings.self, from: JSONEncoder().encode(options))
      precondition(upgradedFull.passageContext == .full)
      options.passageContext = .selection
      let explicit = try JSONDecoder().decode(PromptSettings.self, from: JSONEncoder().encode(options))
      precondition(explicit.passageContext == .selection)
      print("Nearby default, legacy full post and explicit selection settings passed")
      options.enabled = []
      options.voice = false
      let article = "## Launch\n\nDistant detail.\n\n🐈 Before.\n\nEdit this.\n\nAfter.\n\nUnrelated ending."
      let fixture = Model()
      fixture.store = second.store
      fixture.site = second.site
      let draft = Post("content/blog/context.md", "---\ntitle: Context trial\nprivate: secret\n---\n" + article)
      fixture.posts = [draft]
      fixture.open(draft)
      let chat = fixture.chat
      let quote = Quote.rendered("Edit this.", body:fixture.post.body)!
      chat.select(quote, in:fixture.post.body)
      chat.request = "Improve the flow"
      let minimal = try chat.build(.codex,fixture,options)
      precondition(!minimal.message.contains("Before.") && minimal.message.contains("Context trial"))
      options.nearby = nil
      for provider in [Provider.codex, .claude, .agy] {
        let nearby = try chat.build(provider,fixture,options)
        precondition(nearby.message.contains("## Launch") && nearby.message.contains("🐈 Before.") && nearby.message.contains("After."))
        precondition(!nearby.message.contains("secret") && !nearby.message.contains("Distant detail") && !nearby.message.contains("Unrelated ending"))
        precondition(nearby.message.components(separatedBy:"Edit this.").count == 2)
        precondition(nearby.labels.contains("Nearby text") && !nearby.labels.contains("Full post"))
      }
      chat.rewrite = false
      let ask = try chat.build(.codex,fixture,options)
      precondition(!ask.message.contains("Before."))
      chat.evalsEnabled = true
      let comparison = try chat.build(.codex,fixture,options)
      precondition(comparison.labels.contains("Nearby text"))
      chat.contextOverride = .full
      let full = try chat.build(.codex,fixture,options)
      precondition(full.message.contains("Unrelated ending") && !full.labels.contains("Nearby text"))
      chat.contextOverride = .selection
      let selected = try chat.build(.codex,fixture,options)
      precondition(!selected.message.contains("Before."))
      let long = String(repeating:"🐈", count:1200) + "specific" + String(repeating:"a", count:1200)
      let target = Quote(text:"specific",range:(long as NSString).range(of:"specific"))
      let excerpt = target.surroundings(in:long)!
      precondition(excerpt.count < 1030 && excerpt.filter { $0 == "🐈" }.count == 500)
      precondition(target.surroundings(in:"changed") == nil)
      print("Selection, nearby, full, Evals, stale anchors and Unicode budgets passed")
    }
    cfg.system = "Example rule"
    cfg.enabled.removeAll()
    cfg.notes = "TEST NOTES"
    cfg.history = 0
    cfg.voice = false
    cfg.title = false
    second.chat.turns = [proposal]
    let custom = dir.appendingPathComponent("writing.txt")
    try "Sample 1".write(to: custom, atomically: true, encoding: .utf8)
    cfg.custom = [custom.path]
    cfg.update(second.site) { $0.assignments[custom.path] = WritingTask.proof.rawValue }
    let taskOnly = try cfg.plan(second.site, task: .proof, request: "")
    let otherTask = try cfg.plan(second.site, task: .social, request: "")
    let otherSite = try cfg.plan(growth, task: .proof, request: "")
    precondition(taskOnly.blocks.count == 1 && otherTask.blocks.isEmpty && otherSite.blocks.isEmpty)
    cfg.update(second.site) { $0.assignments[custom.path] = "Always" }
    let packet = try second.chat.build(.codex, second, cfg)
    precondition(
      packet.system.contains("Example rule") && packet.system.contains("Sample 1")
        && packet.message.contains("TEST NOTES"))
    precondition(
      !packet.message.contains("Tighten") && !packet.message.contains("category:")
        && !packet.message.contains("hello") && !packet.message.contains("revision examples"))
    try "Sample 2".write(to: custom, atomically: true, encoding: .utf8)
    cfg.history = 1
    cfg.full = true
    cfg.metadata = true
    let updated = try second.chat.build(.codex, second, cfg)
    precondition(
      updated.system.contains("Sample 2") && updated.message.contains("category:")
        && updated.message.contains("hello") && updated.message.contains("Tighten"))
    let isolated = try second.chat.build(.claude, second, cfg)
    precondition(
      !isolated.message.contains("Tighten") && isolated.preview(.agy).contains(isolated.combined))
    let key = UUID().uuidString
    let prefs = UserDefaults(suiteName: key)!
    try cfg.save(prefs)
    precondition(PromptSettings.load(prefs) == cfg)
    var legacy = try JSONSerialization.jsonObject(with: JSONEncoder().encode(cfg)) as! [String: Any]
    legacy.removeValue(forKey: "profiles")
    legacy.removeValue(forKey: "adaptive")
    prefs.set(try JSONSerialization.data(withJSONObject: legacy), forKey: PromptSettings.key)
    let migrated = PromptSettings.load(prefs)
    precondition(
      migrated.system == cfg.system && migrated.enabled == cfg.enabled && migrated.adaptive != false
    )
    print("Existing settings preserved")
    prefs.removePersistentDomain(forName: key)
    try FileManager.default.removeItem(at: custom)
    do {
      _ = try second.chat.build(.codex, second, cfg)
      fatalError("Missing file silently ignored")
    } catch {}
    print("Prompt composition, live reload, history scope, persistence and missing files passed")
    second.open(Post(file.path, file.text + " More."))
    precondition(second.conflict)
    print(
      "Draft recovery, Unicode selection, front matter, AI exclusion, conflict detection passed")
  }
}

extension Drafts {
  @MainActor static func checkPushConflict() throws {
    let m = Model()
    m.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: m.store.root) }
    let path = "content/blog/review.md", old = Post(path, "Old")
    let key = m.site.folder + "/" + path + ".json"
    m.posts = [old]
    m.dirty.insert(path)
    try m.store.save(Draft(base: old.text, text: "Mine"), key)
    m.open(old)
    let item = try m.pushItems()[0]
    let latest = Post(path, "New")
    _ = try m.resolvePushConflict(item, latest: latest, keepDraft: true)
    let retry = try m.pushItems()[0]
    precondition(!retry.conflict && retry.draft.base == "New" && retry.post.text == "Mine")
    precondition(m.selected?.text == "New" && m.draft.text == "Mine")
    do {
      _ = try m.resolvePushConflict(item, latest: latest, keepDraft: false)
      fatalError("Stale comparison replaced draft")
    } catch is Failure {}
    _ = try m.resolvePushConflict(retry, latest: Post(path, "Newest"), keepDraft: false)
    let history = try m.store.history()
    precondition(history.contains { $0.before == "Mine" && $0.after == "Newest" })
    precondition(m.dirty.isEmpty && m.draft.text == "Newest" && m.unpushed[m.site]?.isEmpty == true)
    print("Push conflict resolution, stale comparison and recovery passed")
  }

  @MainActor static func checkDockIcon() throws {
    let key = UUID().uuidString
    let prefs = UserDefaults(suiteName: key)!
    let app = FileManager.default.temporaryDirectory.appendingPathComponent(key + ".app")
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: false)
    defer {
      prefs.removePersistentDomain(forName: key)
      try? FileManager.default.removeItem(at: app)
    }
    let file = app.appendingPathComponent("Icon\r")
    func iconData() -> Data? { try? Data(contentsOf: file.appendingPathComponent("..namedfork/rsrc")) }
    func apply(_ theme: FoldIcon) {
      let image = theme == .midnight ? nil : NSImage(cgImage: theme.image(128), size: .init(width: 128, height: 128))
      theme.persist(image, at: app, defaults: prefs)
    }
    apply(.paper)
    let paper = iconData()
    precondition(paper != nil)
    apply(.paper)
    precondition(iconData() == paper)
    apply(.studio)
    precondition(iconData() != nil && iconData() != paper)
    apply(.midnight)
    precondition(!FileManager.default.fileExists(atPath: file.path))
    apply(.studio)
    try FileManager.default.removeItem(at: app)
    try FileManager.default.createDirectory(at: app, withIntermediateDirectories: false)
    apply(.studio)
    precondition(iconData() != nil)
    let custom = NSImage(cgImage: FoldIcon.paper.image(64), size: .init(width: 64, height: 64))
    precondition(NSWorkspace.shared.setIcon(custom, forFile: app.path, options: []))
    let manual = iconData()
    apply(.midnight)
    precondition(manual != nil && iconData() == manual)
    print("Dock icon themes, relaunch, app replacement and manual icons passed")
  }
  @MainActor static func checkArtwork() throws {
    let model = Model()
    model.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: model.store.root) }
    let original = try Data(contentsOf: URL(fileURLWithPath: "Resources/FolioMark.png"))
    let event: Object = ["type": "imageGeneration", "result": original.base64EncodedString()]
    precondition(StreamJob.imageData(event) == original)
    let jpeg = try ArtKind.social.crop(original)
    let bitmap = NSBitmapImageRep(data: jpeg)!
    precondition(bitmap.pixelsWide == 1200 && bitmap.pixelsHigh == 630)
    model.site = Site.all[1]
    let post = Post("src/content/blog/example.md", "---\ntitle: Example\nheroImage: /old.jpg\nheroImageAlt: Old\n---\nBody")
    model.open(post)
    model.perform(.social)
    precondition(model.artworkPanel == .social)
    try model.applyArtwork(jpeg, kind: .social, alt: "Article card")
    try model.applyArtwork(ArtKind.hero.crop(original), kind: .hero, alt: "A \"hero\"")
    precondition(model.post.body == "Body" && model.pendingArtwork.count == 2)
    precondition(!model.post.meta.contains("/old.jpg") && model.post.meta.contains("socialImageAlt: \"Article card\""))
    let saved = try model.store.draft(model.site, post.path)
    precondition(saved?.artwork?.count == 2)
    for prompt in ["Change the headline of the graph", "Replace this image", "Redraw the chart", "Change the title"] {
      precondition(ImageIntent.matches(prompt, imageOnly: true))
    }
    for prompt in ["Does this graph support the claim?", "Fix the alt text on this chart", "Change the caption", "Rewrite the paragraph below this image", "How can I change the graph?"] {
      precondition(!ImageIntent.matches(prompt, imageOnly: true))
    }
    precondition(!ImageIntent.matches("Change the title", imageOnly:false))
    let md = "![Chart](/chart.png)"
    let article = Post("src/content/blog/images.md", "---\ntitle: Example\n---\n" + md + "\n🍎\n" + md)
    model.open(article)
    let quote = Quote(text:md, range:(article.body as NSString).range(of:md,options:.backwards))
    let photo = ChatImage(id:"public/chart.png",data:original,markdownPath:"/chart.png")
    let target = try ImageEdit(photo, quotes:[quote],model:model)
    let picture = try ImageEdit.jpeg(original, matching: photo.pixels!)
    let scaled = try ImageEdit.jpeg(jpeg,matching:PixelSize(width:2400,height:1260))
    precondition(PixelSize.read(scaled) == PixelSize(width:2400,height:1260))
    let small = try ImageEdit.jpeg(jpeg,matching:PixelSize(width:600,height:315))
    precondition(PixelSize.read(small) == PixelSize(width:600,height:315))
    do { _ = try ImageEdit.jpeg(jpeg,matching:PixelSize(width:600,height:600)); preconditionFailure() } catch {}
    do { try target.apply(small,to:model); preconditionFailure() } catch {}
    try target.apply(picture,to:model)
    precondition(model.post.body.hasPrefix(md + "\n🍎\n![Chart](/blog/images/img/fold-"))
    precondition(model.pendingArtwork.count == 1)
    do { try target.apply(picture,to:model); preconditionFailure() } catch {}
    let changed = model.post.body
    model.edit(article.text)
    precondition(model.pendingArtwork.isEmpty)
    model.edit(article.meta + changed)
    precondition(model.pendingArtwork.count == 1)
    let personal = Post("content/blog/example.md", "+++\ntitle = \"One\"\n[[faqs]]\nanswer = \"Yes\"\n+++\nBody")
    let (first, _) = try PostArt.update(personal, site: Site.all[0], kind: .social, id: UUID(), alt: "Card")
    precondition(first.contains("images = [") && first.contains("]"+String("\n[[faqs]]")))
    let (cover, _) = try PostArt.update(personal, site: Site.all[0], kind: .hero, id: UUID(), alt: "Example")
    let hero = Post(personal.path, cover)
    precondition(cover.contains("[cover]\nimage = ") && hero.body == "Body")
    precondition((try? PostArt.update(hero, site: Site.all[0], kind: .social, id: UUID(), alt: "Card")) == nil)
    print("Image event, crop, metadata, draft persistence and cover protection passed")
  }
  @MainActor static func checkFirstRun() async throws {
    let key = UUID().uuidString
    let defaults = UserDefaults(suiteName: key)!
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(key)
    defer {
      defaults.removePersistentDomain(forName: key)
      try? FileManager.default.removeItem(at: root)
    }
    let connections = RepositoryList(defaults: defaults)
    try connections.save([])
    let repo = root.appendingPathComponent("checkout")
    try FileManager.default.createDirectory(at: repo, withIntermediateDirectories: true)
    let git = Git(.empty, dir: repo)
    try git.run(["init", "-b", "main"])
    for input in ["https://github.com/org/site/tree/main/content?x=1", "https://github.com/org/site/blob/main/post.md#top", "org/site"] {
      let result = try Connect.pastedSlug(input)
      precondition(result == "org/site")
    }
    for input in ["https://token@github.com/org/site", "https://github.com.evil.org/org/site", "https://github.com/org/.."] {
      precondition((try? Connect.pastedSlug(input)) == nil)
    }
    let plain = root.appendingPathComponent("Notes")
    try FileManager.default.createDirectory(at: plain, withIntermediateDirectories: true)
    for (folder, reason) in [(plain, "isn’t a Git project"), (repo, "no GitHub connection")] {
      do { _ = try Connect.checkout(folder); preconditionFailure("Expected folder guidance") }
      catch let failure as Failure { precondition(failure.localizedDescription.contains(reason)) }
    }
    do { _ = try Connect.checkout(root); preconditionFailure("Expected a project picker") }
    catch let choices as Connect.FolderChoices {
      precondition(choices.folders.map(\.lastPathComponent) == ["checkout"])
    }
    try git.run(["remote", "add", "origin", "https://example.org/org/site.git"])
    do { _ = try Connect.checkout(repo); preconditionFailure("Expected a GitHub project") }
    catch let failure as Failure { precondition(failure.localizedDescription.contains("github.com")) }
    try git.run(["remote", "set-url", "origin", "https://github.com/org/site.git"])
    let child = repo.appendingPathComponent("content/blog")
    try FileManager.default.createDirectory(at: child, withIntermediateDirectories: true)
    let checkout = try Connect.checkout(child)
    let actualID = try checkout.root.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
    let expectedID = try repo.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
    precondition(actualID != nil && actualID?.isEqual(expectedID) == true)
    try git.run(["remote", "remove", "origin"])
    print("Plain folder guidance, parent picker, nested checkout and pasted links passed")
    let paths = [
      "src/content/blog/story.mdx", "content/post/one/index.md", "_posts/2026-01-02-my-post.markdown",
      "data/blog/next.mdx", "content/blog/gatsby/index.md", "posts/eleventy.md",
      "docs/tutorial/intro.mdx", "src/guide/essentials/intro.md", "app/blog/hello/page.mdx",
      "README.md", "node_modules/blog/test.md", "dist/blog/test.md"
    ]
    for path in paths {
      let url = repo.appendingPathComponent(path)
      try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
      try "# First post\n\nHello".write(to: url, atomically: true, encoding: .utf8)
    }
    let iconDir = repo.appendingPathComponent("website/public")
    try FileManager.default.createDirectory(at: iconDir, withIntermediateDirectories: true)
    let sampleIcon = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 64, pixelsHigh: 64,
      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    try sampleIcon.representation(using: .png, properties: [:])!.write(to: iconDir.appendingPathComponent("site.png"))
    try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: iconDir.appendingPathComponent("site.png").path)
    try Data("broken".utf8).write(to: repo.appendingPathComponent("favicon.png"))
    try git.run(["add", "."])
    try git.run(["-c","user.name=Fold","-c","user.email=test@example.org","commit","-m","Fixture"])
    try git.run(["update-ref", "refs/remotes/origin/main", "HEAD"])
    let groups = FolderOption.detect(try git.markdown(at: "HEAD").map { $0.0 })
    precondition(groups.count == 9 && groups.contains { $0.id == "src/guide/" })
    let seed = PostSeed(title: "A test", slug: "a-test")
    for group in groups {
      let site = Site(name: "Test", folder: "drafts", slug: "test/site", branch: "main",
                      root: "", location: repo.path, folders: [group.id])
      let posts = try Git(site).posts()
      precondition(posts.count == 1 && posts[0].title == "First post")
      let draft = seed.make(site, group.id, toml: false, outline: false, example: posts[0])
      precondition(site.contains(draft.path) && draft.path.hasSuffix("." + (posts[0].path as NSString).pathExtension))
      if group.id == "_posts/" {
        precondition(posts[0].date == "2026-01-02" && draft.path == "_posts/" + draft.date + "-a-test.markdown")
      }
      if group.id == "app/blog/" { precondition(draft.path == "app/blog/a-test/page.mdx") }
      if group.id == "content/blog/" { precondition(draft.path == "content/blog/a-test/index.md") }
      let store = Store(root: root.appendingPathComponent("cache"))
      try store.save(Draft(base: "", text: draft.text, isNew: true), site.folder + "/" + draft.path + ".json")
      let restored = try store.localPosts(site, excluding: [])
      precondition(restored.map(\.path) == [draft.path])
    }
    let site = Site(name:"Example",folder:"example",slug:"test/site",branch:"main",
                    root:"",location:repo.path,folders:["data/blog/"])
    let m = Model()
    m.connections = connections
    m.store = Store(root: root.appendingPathComponent("session"))
    m.start()
    precondition(m.onboarding && m.site == .empty && m.selected == nil)
    try m.connectSite(site)
    for _ in 0..<500 where m.busy { try await Task.sleep(for:.milliseconds(10)) }
    precondition(m.selected?.path == "data/blog/next.mdx")
    precondition(m.firstPostTip)
    m.commandK()
    precondition(m.palette && !m.firstPostTip)
    m.palette = false
    m.edit(m.post.text + " again")
    precondition(m.save(true))
    precondition(SiteIcon.thumbnail(site)?.width == 40 && SiteIcon.thumbnail(.notebook) == nil)
    m.renameSite(site, to: "  Fold 📝  ")
    precondition(m.displayName(site) == "Fold 📝" && m.displayName(.notebook) == Site.notebook.name)
    precondition(m.site == site && connections.read() == [site])
    let reopened = Model()
    reopened.connections = connections
    reopened.store = m.store
    reopened.start()
    for _ in 0..<500 where reopened.busy { try await Task.sleep(for:.milliseconds(10)) }
    precondition(!reopened.onboarding && reopened.post.body.hasSuffix("Hello again"))
    precondition(reopened.displayName(site) == "Fold 📝" && reopened.site == site)
    reopened.renameSite(site, to: site.name)
    precondition(reopened.displayName(site) == site.name)
    print("Picker icon fallback, rename, restored draft and name reset passed")
    let guided = Model()
    guided.connections = connections
    guided.store = Store(root: root.appendingPathComponent("guided"))
    var multi = site
    multi.folders = ["data/blog/", "src/content/blog/"]
    try guided.connectSite(multi, initialPath: "src/content/blog/story.mdx")
    for _ in 0..<500 where guided.busy { try await Task.sleep(for:.milliseconds(10)) }
    precondition(guided.selected?.path == "src/content/blog/story.mdx" && !guided.firstPostTip)
    precondition(Post("test.md", "---\npubDate: 2026-05-01\n---\n").date == "2026-05-01")
    for (file, expected) in [("astro.config.mjs", "Astro"), ("hugo.toml", "Hugo"),
                             ("next.config.ts", "Next.js"), ("gatsby-config.js", "Gatsby"),
                             ("docusaurus.config.ts", "Docusaurus"), ("mkdocs.yml", "MkDocs"),
                             (".eleventy.js", "Eleventy"), ("svelte.config.js", "SvelteKit")] {
      precondition(SiteFramework.detect(["web/" + file], near: "web/content/blog/") == expected)
    }
    precondition(SiteFramework.detect(["README.md"], near: "docs/") == nil)
    precondition(SiteFramework.detect(["config.toml","layouts/single.html"], near: "content/blog/") == "Hugo")
    let local = Model()
    local.connections = connections
    local.store = Store(root: root.appendingPathComponent("no-git"))
    try local.connectSite(.notebook)
    for _ in 0..<500 where local.busy { try await Task.sleep(for:.milliseconds(10)) }
    precondition(local.site.offline && local.selected?.localOnly == true && local.post.body.isEmpty)
    precondition(local.post.title == "Get Started" && local.post.path == "Get Started.md")
    let blank = try local.store.localPosts(.notebook, excluding: [])
    precondition(blank.count == 1 && blank[0].title == "Get Started")
    local.edit("# My first post\n\nA draft on this Mac.")
    precondition(local.save(true) && local.changeCount(.notebook) == 0)
    local.perform(.push)
    precondition(!local.confirm)
    let restart = Model()
    restart.connections = connections
    restart.store = local.store
    restart.start()
    for _ in 0..<500 where restart.busy { try await Task.sleep(for:.milliseconds(10)) }
    precondition(restart.site.offline && restart.post.title == "My first post" && restart.post.text == local.post.text)
    print("First launch, 9 content layouts, local drafts, framework detection and reopening passed")
  }
  @MainActor static func checkNewPosts() throws {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: dir) }
    for site in Site.all {
      let m = Model()
      m.store = Store(root: dir)
      m.site = site
      let seed = PostSeed(title: "Café life", slug: PostSeed.slugify("Café life"), kind: .study)
      let new = seed.make(site, site.destinations[0], toml: site.personal, outline: true)
      precondition(new.path.hasSuffix("cafe-life.md") && new.body.contains("## Results"))
      try m.beginPost(new, request: "Draft from these notes")
      precondition(
        m.changed && !m.conflict && m.chat.rewrite && m.assistant && m.post.text == new.text)
      let list = try m.store.localPosts(site, excluding: [])
      precondition(list.count == 1 && list.first?.path == new.path)
      let other = Model()
      other.site = site
      other.store = m.store
      other.open(list[0])
      precondition(other.changed && !other.conflict && other.post.body == new.body)
      other.open(Post(new.path, "unrelated version"))
      precondition(other.conflict)
      other.open(list[0])
      other.restoreOrDelete()
      let gone = try m.store.localPosts(site, excluding: [])
      precondition(gone.isEmpty)
    }
    NSApplication.shared.setActivationPolicy(.prohibited)
    let scroll = WritingView.scrollableTextView()
    guard let view = scroll.documentView as? WritingView else {
      throw Failure("Missing writing view")
    }
    let window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 480, height: 280), styleMask: [.titled],
      backing: .buffered, defer: false)
    window.contentView = scroll
    view.string = "Hello world\nNext line"
    window.makeFirstResponder(view)
    view.setSelectedRange(NSRange(location: 11, length: 0))
    func key(_ code: UInt16, _ flags: NSEvent.ModifierFlags) {
      let arrow = String(
        UnicodeScalar(code == 123 ? NSLeftArrowFunctionKey : NSRightArrowFunctionKey)!)
      view.keyDown(
        with: NSEvent.keyEvent(
          with: .keyDown, location: .zero, modifierFlags: flags.union([.function, .numericPad]),
          timestamp: 0, windowNumber: window.windowNumber, context: nil, characters: arrow,
          charactersIgnoringModifiers: arrow, isARepeat: false, keyCode: code)!)
    }
    key(123, .option)
    precondition(view.selectedRange().location == 6)
    key(123, .command)
    precondition(view.selectedRange().location == 0)
    key(124, [.command, .shift])
    precondition(view.selectedRange() == NSRange(location: 0, length: 11))
    print("New drafts, restore, collision, delete and native word and line navigation passed")
  }
  static func checkLearning() throws {
    var site = Site(
      name: "owner/repo", folder: "github-owner+repo", slug: "owner/repo", branch: "release",
      root: "")
    let options = FolderOption.detect([
      "content/a.md", "content/blog/year/a.mdx", "docs/b.markdown", "index.md",
    ])
    precondition(options.count == 4 && options.first?.id == "content/blog/")
    site.folders = ["content/"]
    precondition(site.contains("content/a.md") && !site.contains("content/blog/year/a.mdx"))
    let key = UUID().uuidString
    let prefs = UserDefaults(suiteName: key)!
    defer { prefs.removePersistentDomain(forName: key) }
    let list = RepositoryList(defaults: prefs)
    try list.save([site])
    precondition(list.read() == [site])
    let sample = Post(
      "x.md",
      "---\nauthor: Sam\n---\n"
        + String(repeating: "I wrote a line. Do you like it? I tested 5 examples. ", count: 12))
    let description = try VoiceAnalysis.describe([sample])
    precondition(
      sample.author == "Sam" && !description.contains("Sam")
        && !description.contains("wrote a line") && description.contains("33%"))
    let session = UUID()
    let history = [
      Revision(
        time: Date(), site: site.name, path: "a.md", before: "---\ntitle: hidden\n---\nBefore",
        after: "Intermediate", session: session),
      Revision(
        time: Date(), site: site.name, path: "a.md", before: "Intermediate", after: "After",
        session: session),
      Revision(time: Date(), site: site.name, path: "b.md", before: "Cut\nKeep", after: "Keep"),
      Revision(
        time: Date(), site: site.name, path: "a.md", before: "AI", after: "Proposal", author: "AI"),
      Revision(
        time: Date(), site: site.name, path: "a.md", before: "Restore", after: "Proposal",
        author: "Restore"),
      Revision(time: Date(), site: "other", path: "x.md", before: "Private", after: "Other"),
    ]
    let examples = EditExample.collect(history.reversed(), site: site)
    precondition(examples.map(\.diff) == ["- Cut", "- Before\n+ After"])
    let request = EditExample.packet(examples)
    precondition(!request.message.contains(".md") && !request.message.contains("hidden"))
    var cfg = PromptSettings()
    cfg.update(site) {
      $0.learned = "Be specific"
      $0.voiceProfile = description
    }
    precondition(!cfg.instructions(site, .edit, GuidePlan()).contains("Be specific"))
    cfg.update(site) {
      $0.useProfile = true
      $0.useLearned = true
    }
    try cfg.save(prefs)
    let saved = PromptSettings.load(prefs)
    precondition(
      saved.instructions(site, .voice, GuidePlan()).contains(description)
        && saved.instructions(site, .edit, GuidePlan()).contains("Be specific"))
    precondition(
      !saved.instructions(site, .proof, GuidePlan()).contains("Be specific")
        && !saved.instructions(.empty, .edit, GuidePlan()).contains(description))
    let plan = try saved.plan(site, task: .voice, request: "")
    precondition(plan.blocks.isEmpty)
    print("Folder boundaries, profiles, session cuts, AI exclusion and opt-in rules passed")
    if CommandLine.arguments.contains("--synthetic-analysis") {
      let edits = [
        (
          "It is worth noting that the park closed before sunset.", "The park closed before sunset."
        ),
        (
          "It is worth noting that the bus arrived ten minutes late.",
          "The bus arrived ten minutes late."
        ),
        ("It is worth noting that we won the debate.", "We won the debate."),
      ].enumerated().map {
        EditExample(
          id: $0.offset, path: "\($0.offset).md", date: Date(),
          diff: "- " + $0.element.0 + "\n+ " + $0.element.1)
      }
      let packet = EditExample.packet(edits)
      var answer = ""
      try StreamJob().run(.codex, packet.message, system: packet.system) { answer += $0 }
      print("Synthetic response", String(answer.prefix(500)))
    }
  }
}

extension Drafts {
  static func checkTrials() throws {
    let site = Site.all[0]
    let body = """
      I got to the station early on Saturday. Too early. The doors were locked and the next train was due in thirty minutes. I walked around the block to keep warm. The little shop by the crossing was open so I went inside and bought a notebook. It cost three dollars. I sat by the window and filled the first two pages with ideas for my garden. A row of peas. Maybe tomatoes if we get enough sun this year. When I looked up the train was already at the platform. I ran across the road and made it just before the doors closed. The notebook is still on my desk.
      """
    let posts = (1...5).map {
      Post("content/blog/\($0).md", "---\nauthor: Test\n---\nSample \($0). " + body)
    }
    let v = VoiceVersion(
      text: "Use a few short fragments mixed with first-person narrative.", sources: [posts[0].id])
    let old = VoiceVersion(text: "Long sentences.", sources: [posts[1].id])
    let p = VoiceProgress(
      posts: posts + [Post("duplicate.md", posts[0].text)], site: site, history: [], version: v,
      against: old)
    precondition(p.passages.count == 3 && !p.passages[0].text.contains("author:"))
    precondition(VoiceAnalysis.training(posts).count == 2)
    var rounds = [TrialRound]()
    for (i, sample) in p.passages.enumerated() {
      var calls = 0
      let r = try VoiceTrial.round(sample, current: v, baseline: old, reverse: i != 0) {
        _, system, input in
        calls += 1
        if calls == 1 { return "outline" }
        if calls <= 3 {
          precondition(input == "outline")
          return system.contains(v.text) ? "new draft" : "old draft"
        }
        precondition(!input.contains(v.text) && !input.contains(old.text))
        if i == 2 { return "A" }
        return input.contains("\nA\nnew draft") ? "A" : "B"
      }
      precondition(calls == 5 && r.current == "new draft" && r.baseline == "old draft")
      rounds.append(r)
    }
    let trial = VoiceTrial(current: v, baseline: old, engine: "simulated", rounds: rounds)
    precondition(trial.wins == 2 && trial.losses == 0 && rounds.last?.outcome == "Split")
    precondition(
      VoiceTrial.prior(to: v, in: [trial]) == nil
        && VoiceTrial.prior(to: old, in: [trial])?.id == trial.id)
    let store = Store(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    defer { try? FileManager.default.removeItem(at: store.root) }
    try store.save([trial], VoiceTrial.file(site))
    let saved = try VoiceTrial.load(store, site)
    precondition(saved.first?.wins == 2)
    let invalid = try? VoiceTrial.round(p.passages[0], current: v, baseline: old, reverse: false) {
      _, _, _ in "invalid"
    }
    precondition(invalid == nil)
    let a = Post(
      "content/blog/a.md",
      "---\ntitle: Train stations\n---\n[Old](b.md) [Outside](https://example.org/blog/c/)")
    let b = Post("content/blog/b.md", "---\ntitle: Train timetable\n---\n")
    let c = Post("content/blog/c.md", "---\ntitle: Train routes\n---\n")
    let map = TopicIndex([a, b, c], site)
    precondition(map.incoming[b.id] == [a.id] && map.isolated.map(\.id) == [a.id, c.id])
    precondition(
      !map.suggestions(b).contains { $0.path == a.path } && map.suggestions(c).count == 2)
    print("Blind reversal, split votes, holdouts, history and isolated link recommendations passed")
    if CommandLine.arguments.contains("--synthetic-trial") {
      let sample = TestPassage(Post("station.md", body))!
      let r = try VoiceTrial.round(sample, current: v, baseline: .plain, reverse: true) {
        label, system, input in
        var reply = ""
        try StreamJob().run(.codex, input, system: system) { reply += $0 }
        print(label, reply.count)
        return reply
      }
      print("Synthetic Codex comparison", r.outcome, r.votes)
    }
  }
}

extension Drafts {
  @MainActor static func checkLinks() throws {
    let m = Model()
    let site = m.site
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    m.store = Store(root: dir)
    defer { try? FileManager.default.removeItem(at: dir) }
    let body = "🌐 We added internal links to help readers find related posts."
    let meta = "---\r\ntitle: Publishing tips\r\nprivate: OMIT_THIS\r\n---\r\n"
    let source = Post(
      "content/blog/tips.md",
      meta + body
        + "\r\n```\r\ninternal links in code are bad\r\n```\r\n[already linked](https://example.com)\r\n"
    )
    let target = Post(
      "content/blog/links.md",
      "+++\ntitle = \"Internal links\"\ndescription = \"How to choose and place internal links in blog articles.\"\n+++\n"
    )
    let plan = LinkPlan(site: site, source: source, target: target)
    let route = plan.route
    precondition(route == "/blog/links/" && plan.lines.count == 1 && plan.lines[0].id == 5)
    precondition(
      LinkPlan(site: Site.all[1], source: source, target: Post("src/content/blog/tips.md", "abc"))
        .route == "/blog/tips")
    precondition(!LinkPlan.valid("//outside") && !LinkPlan.valid("/escape)[]"))
    let packet = plan.prompt(route)
    precondition(!packet.message.contains("OMIT_THIS") && !packet.message.contains("example.com"))
    let anchor = try plan.parse(#"{"line":5,"anchor":"internal links"}"#)
    precondition(
      (try? plan.match(5, "ternal links")) == nil && (try? plan.match(7, "internal links")) == nil)
    precondition(plan.candidates().first?.anchor == "internal links")
    let sample = try LinkPlan.connectionSample()
    let fields = sample["state"] as! [String: String]
    precondition(
      sample["model"] as? String == "jev-latest" && fields.count == 6
        && fields["anchor"] == "planting guide")
    let denied = try? LinkPlan.score(["answers": [:]])
    precondition(denied == nil)
    let bodyFields = plan.jevBody(anchor, route)["state"] as! [String: String]
    precondition(bodyFields.count == 6 && bodyFields["anchor"] == "internal links")
    let score = try LinkPlan.score(["answers": ["link": ["noul": 0.91]]])
    precondition(
      score == 0.91 && (try? LinkPlan.score(["answers": ["link": ["noul": true]]])) == nil)
    m.posts = [source, target]
    m.open(target)
    try m.applyLink(plan, anchor, route)
    let saved = try m.linkDraft(source.id)
    let expected = source.text.replacingOccurrences(
      of: "added internal links", with: "added [internal links](/blog/links/)")
    precondition(
      saved.text.utf8.elementsEqual(expected.utf8) && saved.base == source.text
        && m.selected?.id == target.id && m.dirty.contains(source.id))
    let history = try m.store.history()
    precondition(
      history.count == 1 && history[0].before == source.text && history[0].after == expected
        && history[0].author == "AI")
    precondition((try? m.applyLink(plan, anchor, route)) == nil)
    let duplicate = LinkPlan(site: site, source: Post(source.id, saved.text), target: target)
    precondition((try? duplicate.check(route)) == nil)
    m.open(source)
    m.edit(source.text + "New content")
    m.save(true)
    precondition((try? m.applyLink(plan, anchor, route)) == nil)
    let active = LinkPlan(site: site, source: m.post, target: target)
    try m.applyLink(active, anchor, route)
    precondition(m.draft.text.hasSuffix("New content") && m.draft.text.contains("[internal links]"))
    print(
      "Link route, six Jev fields, duplicate guard, stale checks, Unicode and draft preservation passed"
    )
    if CommandLine.arguments.contains("--synthetic-link") {
      var answer = ""
      try StreamJob().run(.codex, packet.message, system: packet.system) { answer += $0 }
      let picked = try plan.parse(answer)
      print("Synthetic Codex link", picked.line.id, picked.anchor)
    }
  }
}

extension Drafts {
  static func checkUpdateRestart() throws {
    precondition(FoldInstaller.fraction(received: 100, total: -1) == nil)
    precondition(FoldInstaller.fraction(received: 0, total: 0) == nil)
    precondition(FoldInstaller.fraction(received: 100, total: 400) == 0.25)
    precondition(FoldInstaller.fraction(received: 410, total: 400) == 1)
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appendingPathComponent("Fold test " + UUID().uuidString)
    defer { try? fm.removeItem(at: root) }
    let app = root.appendingPathComponent("Fold.app")
    for fail in [false, true] {
      let stage = root.appendingPathComponent(UUID().uuidString)
      for (bundle, version) in [(app, "1.0.0"), (stage.appendingPathComponent("Fold.app"), "1.0.1")] {
        let contents = bundle.appendingPathComponent("Contents")
        try fm.createDirectory(at: contents, withIntermediateDirectories: true)
        try PropertyListSerialization.data(fromPropertyList: ["CFBundleShortVersionString":version],
          format: .xml, options: 0).write(to: contents.appendingPathComponent("Info.plist"))
      }
      // Simulate Launch Services accepting or refusing the new bundle.
      let stub = fail ? #"open() { test -d "$stage/Failed.app"; }"# : "open() { return 0; }"
      let task = try FoldInstaller.process(stub + "\n" + FoldInstaller.restart,
        [stage.path, app.path, "2147483647", "1.0.0"])
      task.waitUntilExit()
      precondition(task.terminationStatus == 0)
      let data = try Data(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
      let info = try PropertyListSerialization.propertyList(from: data, format: nil) as! [String:String]
      precondition(info["CFBundleShortVersionString"] == (fail ? "1.0.0" : "1.0.1"))
    }
    print("Update replacement and rollback passed")
  }

  @MainActor static func checkReleaseNotice() async {
    let model = Model()
    precondition(model.canRestartForUpdate)
    model.busy = true
    precondition(!model.canRestartForUpdate)
    model.busy = false
    model.chat.request = "Unsent question"
    precondition(!model.canRestartForUpdate)
    model.threads["other"] = model.chat
    model.chat = Conversation()
    precondition(!model.canRestartForUpdate)
    model.threads["other"]?.request = ""
    precondition(model.canRestartForUpdate)
    model.threads["other"]?.turns.append(Turn(provider: .codex, choice: EngineChoice(), request: "Explain", quotes: [], sources: [], target: nil, snapshot: ""))
    model.threads["other"]?.begin(StreamJob())
    precondition(!model.canRestartForUpdate)

    let domain = UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    let check = FoldUpdates(installed: "0.7.9", defaults: defaults)
    let start = Date(timeIntervalSince1970: 1_800_000_000)
    precondition(check.available == nil)
    await check.refresh(now: start) { "0.7.10" }
    precondition(check.available == "0.7.10")
    let reopened = FoldUpdates(installed: "0.7.9", defaults: defaults)
    precondition(reopened.delay(at: start.addingTimeInterval(60)) == 86340)
    await reopened.refresh(now: start.addingTimeInterval(86399)) { fatalError("Repeated request") }
    precondition(FoldUpdates(installed: "0.7.10", defaults: defaults).available == nil)
    precondition(FoldUpdates(installed: "0.8.0", defaults: defaults).available == nil)
    await reopened.refresh(now: start.addingTimeInterval(86400)) { throw URLError(.notConnectedToInternet) }
    precondition(reopened.available == "0.7.10")
    await reopened.refresh(now: start.addingTimeInterval(172800)) { "1.0.0-rc1" }
    precondition(reopened.available == "0.7.10")
    await reopened.refresh(now: start.addingTimeInterval(259200)) { "0.7.8" }
    precondition(reopened.available == nil)
    precondition(reopened.delay(at: start) == 0)
    let manual = start.addingTimeInterval(259201)
    let success = await reopened.refresh(now: manual, force: true) { "1.0.1" }
    precondition(success && reopened.available == "1.0.1")
    let offline = await reopened.refresh(now: manual, force: true) { throw URLError(.notConnectedToInternet) }
    precondition(!offline && reopened.available == "1.0.1")
    let invalid = await reopened.refresh(now: manual, force: true) { "<html>" }
    precondition(!invalid && reopened.available == "1.0.1")
    let current = await reopened.refresh(now: manual, force: true) { "0.7.9" }
    precondition(current && reopened.available == nil)
    await reopened.refresh(now: manual) { fatalError("Automatic check ignored manual check") }
    print("Manual and daily update checks, offline fallback and numeric version check passed")
  }

  @MainActor static func checkStreamingReply() {
    let chat = Conversation()
    func start(_ quote: Quote? = nil) -> StreamJob {
      let job = StreamJob()
      chat.turns.append(Turn(provider: .codex, choice: EngineChoice(), request: "Explain",
        quotes: quote.map { [$0] } ?? [], sources: [], target: quote, snapshot: quote?.text ?? ""))
      chat.begin(job)
      return job
    }
    let first = start()
    var changes = 0
    let observer = chat.objectWillChange.sink { changes += 1 }
    defer { observer.cancel() }
    let chunks = ["One ", "🍎", "\n", "cafe", "\u{301}"]
    for chunk in chunks { chat.receive(chunk, from: first) }
    precondition(changes == 0 && chat.live?.text.length == chunks.joined().utf16.count)
    chat.stop()
    precondition(chat.turns[0].answer.utf8.elementsEqual(chunks.joined().utf8))
    precondition(chat.turns[0].note == "Stopped" && !chat.turns[0].complete && chat.live == nil)
    let next = start()
    chat.receive("stale", from: first)
    chat.finish(first)
    chat.receive("kept", from: next)
    chat.finish(next, note: "Interrupted")
    precondition(chat.turns[1].answer == "kept" && chat.turns[1].note == "Interrupted")
    let quote = Quote(text: "First\n\nSecond", range: NSRange(location: 0, length: 13))
    let short = start(quote)
    chat.receive("Only one", from: short)
    chat.finish(short)
    precondition(!chat.turns[2].complete && chat.turns[2].note == chat.turns[2].missingParagraphs)
    let done = start(quote)
    chat.receive("A\n", from: done)
    chat.receive("\nB", from: done)
    chat.finish(done)
    precondition(chat.turns[3].complete && chat.turns[3].answer == "A\n\nB" && chat.active == nil)
  }

  @MainActor static func checkCaretPaint() async throws {
    final class TestWindow: NSWindow {
      override var isKeyWindow: Bool { true }
      override var canBecomeKey: Bool { true }
    }
    final class Probe: WritingView {
      override var shouldDrawInsertionPoint: Bool { true }
      var drawnX: CGFloat?
      override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        if flag, drawnX == nil { drawnX = rect.minX }
        super.drawInsertionPoint(in: rect, color: color, turnedOn: flag)
      }
    }
    let window = TestWindow(contentRect: NSMakeRect(-5000, 10, 680, 400),
                            styleMask: .borderless, backing: .buffered, defer: false)
    window.alphaValue = 0
    let scroll = Probe.scrollableTextView()
    let view = scroll.documentView as! Probe
    view.textContainer?.replaceLayoutManager(WritingLayoutManager())
    view.wantsLayer = true
    view.isRichText = false
    window.contentView = scroll
    window.orderBack(nil)
    defer { window.orderOut(nil) }
    window.makeFirstResponder(view)
    for look in Look.allCases {
      view.font = look.font
      view.string = "I write"
      view.setSelectedRange(NSRange(location: 7, length: 0))
      try await Task.sleep(for: .milliseconds(60))
      for letter in " about Fold" {
        view.drawnX = nil
        let event = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [],
          timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
          context: nil, characters: String(letter), charactersIgnoringModifiers: String(letter),
          isARepeat: false, keyCode: 0)!
        view.keyDown(with: event)
        // Observe the first automatic paint. A later blink can mask a stale frame.
        for _ in 0..<50 where view.drawnX == nil {
          try await Task.sleep(for: .milliseconds(5))
        }
        precondition(view.string.last == letter && view.selectedRange().location == view.string.utf16.count)
        let screen = view.firstRect(forCharacterRange: view.selectedRange(), actualRange: nil)
        let expected = view.convert(window.convertFromScreen(screen), from: nil).minX
        precondition(abs((view.drawnX ?? -100) - expected) < 1.5, "Caret trailed the last letter in \(look) at \(letter): \(String(describing: view.drawnX)) vs \(expected)")
      }
    }
    print("First-frame caret position passed in every theme")
  }

  @MainActor static func checkEditUndo() async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let m = Model()
    m.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: m.store.root) }
    let file = Post("content/blog/sample.md", "+++\ntitle = \"Test\"\n+++\nblue 🍎 blue.")
    m.posts = [file]
    m.open(file)
    m.sidebar = true
    let domain = UUID().uuidString
    let defaults = UserDefaults(suiteName: domain)!
    defer { defaults.removePersistentDomain(forName: domain) }
    defaults.set(Look.paper.rawValue, forKey: "folioLook")
    let root = NSHostingView(rootView: Desk(m: m).defaultAppStorage(defaults).frame(width: 1050, height: 680))
    let window = NSWindow(contentRect: NSMakeRect(-5000, 10, 1050, 680),
                          styleMask: [.borderless], backing: .buffered, defer: false)
    window.contentView = root
    window.alphaValue = 0
    window.orderBack(nil)
    defer { window.orderOut(nil) }
    try await Task.sleep(for: .milliseconds(350))
    // A generic text field can summon the system AutoFill panel at launch.
    func search(in view: NSView) -> NSSearchField? {
      if let field = view as? NSSearchField { return field }
      for child in view.subviews {
        if let field = search(in: child) { return field }
      }
      return nil
    }
    guard let field = search(in: root), field.placeholderString == "Search all sites" else {
      throw Failure("Missing native library search field")
    }
    precondition(NSApp.activationPolicy() == .prohibited && window.alphaValue == 0)
    field.stringValue = "blue"
    NotificationCenter.default.post(name: NSControl.textDidChangeNotification, object: field)
    precondition(m.query == "blue")
    // Allow the equatable library to render the typed query before clearing it.
    try await Task.sleep(for: .milliseconds(150))
    m.query = ""
    try await Task.sleep(for: .milliseconds(100))
    precondition(field.stringValue.isEmpty)
    let q = Quote(text: "blue", range: (file.body as NSString).range(of: "blue", options: .backwards))
    let turn = Turn(provider: .codex, choice: EngineChoice(), request: "Change color", quotes: [q],
      sources: [], target: q, snapshot: file.body, answer: "green", complete: true, threadID: m.chat.id)
    m.chat.turns = [turn]
    m.accept(turn)
    try await Task.sleep(for: .milliseconds(450))
    let view = m.editor!, manager = view.undoManager!
    func checkSpacing() {
      let storage = view.textStorage!
      storage.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: storage.length)) { value, _, _ in
        precondition((value as? NSParagraphStyle)?.lineSpacing == 7, "Editing changed paragraph spacing")
      }
    }
    checkSpacing()
    let accepted = "blue 🍎 green."
    for font in Look.allCases.map({ $0.font }) + [NSFont.monospacedSystemFont(ofSize: 14, weight: .regular)] {
      let probe = WritingView(frame: NSRect(x: 0, y: 0, width: 300, height: 100))
      probe.font = font
      probe.string = "one place\nmore"
      probe.setSelectedRange(NSRange(location: 9, length: 0))
      let ink = probe.writingCaret(in: NSRect(x: 75, y: 0, width: 2, height: 28))
      precondition(ink.height == ceil(font.pointSize) && ink.width == 1.5 && ink.minX > 75)
    }
    let writing = view as! WritingView
    let line = NSRect(x: 80, y: 10, width: 2, height: 28)
    writing.setSelectedRange(NSRange(location: accepted.utf16.count, length: 0))
    let end = writing.writingCaret(in: line)
    precondition(end.height == 18 && end.width == 1.5 && end.minX > line.minX && end.maxY <= line.maxY - 7)
    writing.setSelectedRange(NSRange(location: 2, length: 0))
    precondition(writing.writingCaret(in: line).minX == line.minX)
    writing.setSelectedRange(NSRange(location: accepted.utf16.count, length: 0))
    precondition(manager.canUndo && view.string == accepted)
    view.insertText("!", replacementRange: NSRange(location: accepted.utf16.count, length: 0))
    try await Task.sleep(for: .milliseconds(450))
    for expected in [accepted, file.body] {
      manager.undo()
      try await Task.sleep(for: .milliseconds(450))
      checkSpacing()
      precondition(view.string == expected && m.post.body == expected)
    }
    for expected in [accepted, accepted + "!"] {
      manager.redo()
      try await Task.sleep(for: .milliseconds(450))
      checkSpacing()
      precondition(view.string == expected && m.post.body == expected)
    }
    // Resume typing after a save. Check raw bytes, since Swift String equality
    // alone would also accept a normalized version of the combining accent.
    let unicode = String(repeating: "Cafe\u{301} 🐈‍⬛ 漢字 **test**.\n", count: 400)
    let priorCount = m.changeCount(m.site)
    let long = Post("content/blog/unicode.md", file.meta + unicode)
    m.open(long)
    try await Task.sleep(for: .milliseconds(200))
    window.makeFirstResponder(view)
    view.insertText("A", replacementRange: NSRange(location: 0, length: 0))
    precondition(m.save(true))
    let updates = Mutex(0)
    let observer = m.objectWillChange.sink { updates.withLock { $0 += 1 } }
    let label = Mutex(false)
    withObservationTracking { _ = m.saveStatus.text } onChange: { label.withLock { $0 = true } }
    view.setSelectedRange(NSRange(location: 1, length: 0))
    view.insertText("🌍", replacementRange: NSRange(location: NSNotFound, length: 0))
    precondition(m.status == "Editing" && label.withLock { $0 })
    precondition(updates.withLock { $0 } == 0, "Typing refreshed the entire desk")
    precondition(m.draft.text.utf8.elementsEqual((file.meta + "A🌍" + unicode).utf8))
    precondition(view.selectedRange().location == 3, "Unexpected caret \(view.selectedRange())")
    precondition(m.save(true))
    let stored = try m.store.draft(m.site, long.path)
    precondition(stored?.text.utf8.elementsEqual(m.draft.text.utf8) == true)
    updates.withLock { $0 = 0 }
    view.insertText("", replacementRange: NSRange(location: 0, length: 3))
    precondition(!m.changed && updates.withLock { $0 } > 0)
    observer.cancel()
    precondition(m.save(true) && m.changeCount(m.site) == priorCount)
    print("Unicode, immediate save, status, and returning to the clean draft passed")
    let second = Post("content/blog/second.md","An entirely different body.")
    m.open(second)
    try await Task.sleep(for:.milliseconds(180))
    precondition(m.editor === view && view.string == second.body && !manager.canUndo && !manager.canRedo)
    precondition(m.post.path == second.path && m.analyzed == second.body)
    window.makeFirstResponder(view)
    let start = NSRange(location: 0, length: 0)
    view.setSelectedRange(start)
    view.insertText("X", replacementRange: start)
    checkSpacing()
    view.insertNewline(nil)
    checkSpacing()
    let sample = "A [link](https://example.org) and **bold**.\n\nA second paragraph.\n\n"
    view.insertText(NSAttributedString(string: sample, attributes: [.paragraphStyle: NSParagraphStyle.default]),
                    replacementRange: view.selectedRange())
    checkSpacing()
    try await Task.sleep(for: .milliseconds(450))
    checkSpacing()
    precondition(view.string == "X\n" + sample + second.body)
    print("Paper spacing survives typing, newline, attributed insertion, AI edits, undo and redo")
    m.chat.request = "Keep this unsent instruction"
    m.open(file)
    m.open(second)
    precondition(m.chat.request == "Keep this unsent instruction")
    m.voiceWriter.flush()
    print("Accepted AI rewrite, typing, native undo and redo, article boundaries and prompt retention passed")
  }
}

extension Drafts {
  @MainActor static func checkProviderCatalog() async {
    let standard = EngineInfo(id:"demo", title:"Demo", efforts:["low","high","xhigh"])
    precondition(standard.effortOptions == ["","low","high","xhigh"])
    precondition(standard.choice("xhigh").effort == "xhigh" && standard.choice().effort.isEmpty)
    let variants = EngineInfo(id:"base", title:"Demo", efforts:["medium","high"],
                              variants:["medium":"base-medium","high":"base-high"])
    precondition(variants.effortOptions == ["medium","high"])
    precondition(variants.choice("high").model == "base-high")
    precondition(EngineInfo(id:"fixed", title:"Fixed", efforts:[]).effortOptions.isEmpty)
    let counts = Mutex([Provider:Int]())
    let cache = ProviderCatalog { provider, known in
      counts.withLock { $0[provider, default: 0] += 1 }
      return ProviderCatalog.Entry(state: known ?? .ready,
        models: [EngineInfo(id: "example", title: "Example", efforts: [], isDefault: true)])
    }
    cache.warm()
    cache.warm()
    for _ in 0..<10 {
      for provider in Provider.allCases {
        let entry = await cache.load(provider)
        precondition(EvalModel.choices(provider, entry: entry).count == 1)
      }
    }
    precondition(cache.entries.count == Provider.allCases.count)
    precondition(counts.withLock { $0.values.allSatisfy { $0 == 1 } })
    cache.refresh(.codex, state: .signedOut)
    let signedOut = await cache.load(.codex)
    precondition(EvalModel.choices(.codex, entry: signedOut).isEmpty)
    cache.refresh(.codex, state: .ready)
    let signedIn = await cache.load(.codex)
    precondition(EvalModel.choices(.codex, entry: signedIn).count == 1)
    precondition(counts.withLock { $0[.codex] == 3 && $0[.claude] == 1 && $0[.agy] == 1 })
    print("Session catalog, shared requests and provider-specific refresh passed")
  }
}

extension Drafts {
  @MainActor static func checkComparisonSelection() {
    let model = Model()
    model.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at:model.store.root) }
    let passage = "First 🍎.\n\nSecond.\n\nThird."
    let file = Post("content/blog/selection.md","Start.\n\n" + passage + "\n\nEnd.")
    model.open(file)
    let editor = WritingView()
    let window = NSWindow(contentRect:NSRect(x:0,y:0,width:500,height:300),styleMask:.titled,backing:.buffered,defer:false)
    window.contentView = editor
    let coordinator = Manuscript(text:.constant(file.body),source:false,model:model,chat:model.chat,
      look:.midnight,highlight:false,style:model.highlightStyle,stats:model.stats,analyzed:model.analyzed).makeCoordinator()
    defer { withExtendedLifetime(coordinator) {} }
    editor.delegate = coordinator
    window.makeFirstResponder(editor)
    model.editor = editor
    editor.string = file.body
    let chat = model.chat
    precondition(chat.comparisonProblem(body:file.body, instruction:chat.comparisonInstruction) != nil)
    editor.setSelectedRange((file.body as NSString).range(of:passage))
    model.captureComparisonSelection()
    chat.rewrite = false
    precondition(chat.quotes.count == 1 && chat.quotes[0].text == passage)
    precondition(chat.request.isEmpty && !chat.comparisonInstruction.isEmpty)
    chat.evalsEnabled = true
    precondition(chat.task == WritingTask.detect(chat.comparisonInstruction, rewrite: true))
    let preview = try! chat.build(.codex, model, model.settings)
    precondition(preview.message.contains(chat.comparisonInstruction) && preview.message.contains(passage))
    chat.evalsEnabled = false
    precondition(!chat.rewrite && chat.request.isEmpty)
    precondition(chat.comparisonProblem(body:file.body, instruction:chat.comparisonInstruction) == nil)
    precondition(chat.comparisonProblem(body:file.body, instruction:" ") != nil)
    precondition(chat.comparisonProblem(body:file.body + "!", instruction:chat.comparisonInstruction) != nil)
    chat.request = "Be specific"
    precondition(chat.comparisonInstruction == chat.request)
    editor.setSelectedRange(NSRange(location:(file.body as NSString).range(of:"🍎").location, length:0))
    let shortcut = NSEvent.keyEvent(with:.keyDown,location:.zero,modifierFlags:.command,timestamp:0,
      windowNumber:window.windowNumber,context:nil,characters:"e",charactersIgnoringModifiers:"e",
      isARepeat:false,keyCode:14)!
    precondition(window.performKeyEquivalent(with:shortcut))
    precondition(chat.requestedEvalSheet == .comparison && model.assistant && chat.request == "Be specific")
    precondition(chat.quotes.first?.text == "First 🍎." && chat.quotes.first?.range == editor.selectedRange())
    chat.requestedEvalSheet = nil
    editor.setSelectedRange((file.body as NSString).range(of:passage))
    model.comparePassage()
    precondition(chat.requestedEvalSheet == .comparison && chat.quotes.count == 1 && chat.quotes.first?.text == passage)
    chat.requestedEvalSheet = nil
    editor.setSelectedRange(NSRange(location:7,length:0))
    model.comparePassage()
    precondition(chat.requestedEvalSheet == nil && model.error != nil && chat.quotes.first?.text == passage)
    print("Direct three-paragraph comparison, default prompt and stale selection checks passed")
  }
}

extension Drafts {
  @MainActor static func checkProfileCache() async throws {
    let store = Store(root:PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at:store.root) }
    let writer = VoiceWriter()
    for n in 0..<42 {
      try store.appendRevision(Revision(time:Date(timeIntervalSince1970:Double(n)),site:"Test",path:"p" + String(n),
        before:"I really like it.",after:"I like it.",author:n == 41 ? "AI" : nil))
      writer.schedule(store) { fatalError($0) }
      if n == 10 { writer.flush() }
    }
    writer.flush()
    let url = store.root.appendingPathComponent("Voice.md")
    let cached = try Data(contentsOf:url)
    try store.writeProfile(store.history())
    let replay = try Data(contentsOf:url)
    precondition(cached == replay)
    let content = String(decoding:cached,as:UTF8.self)
    precondition(content.contains("(41 edits)") && !content.contains("Test / p41") && content.components(separatedBy:"## Test /").count == 31)
    print("Incremental profile matches full replay after rapid saves, 30 samples and AI exclusion passed")
  }
}
