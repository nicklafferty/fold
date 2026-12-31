import SwiftUI
import WebKit

enum Mode: String, CaseIterable {
  case write = "Write"
  case split = "Split"
  static let primary: [Mode] = [.write, .split]
  static let secondary = allCases.filter { !primary.contains($0) && $0 != .topics }
  var icon: String {
    switch self {
    case .source: return "chevron.left.forwardslash.chevron.right"
    case .preview: return "eye"
    case .changes: return "plusminus"
    case .topics: return "point.3.connected.trianglepath.dotted"
    case .write: return "pencil"
    case .split: return "rectangle.split.2x1"
    }
  }
  var writing: Bool { self == .write || self == .split }
  case source = "Source"
  case preview = "Preview"
  case topics = "Topics"
  case changes = "Changes"
}
@MainActor final class Model: ObservableObject {
  let repositories = RepositoryCache()
  let catalog = ProviderCatalog()
  @Published var site = Site.all[0] { didSet { if oldValue != site { shelf = Shelf() } } }
  @Published var sites: [Site] = [] { didSet {
    articleIndex.removeAll()
    if !Set(oldValue).isSubset(of:Set(sites)) { Task { await repositories.clear() } }
  } }
  @Published var onboarding = false
  @Published var creating = false
  @Published var studio = false
  @Published var localReview: ReviewKind?
  var reviewKeeps = Set<String>()
  @Published var reviewMarks: [ReviewFinding] = []
  var lastCheck: ReviewKind?
  var revisit: ReviewFinding?
  func inspectMark(at index: Int) {
    guard let kind = lastCheck, !busy, let hit = reviewMarks.first(where: { row in
      guard let q = row.quote else { return false }
      return NSLocationInRange(index,q.range) && q.matches(post.body)
    }) else { return }
    revisit = hit
    localReview = kind
  }
  @Published var artworkPanel: ArtKind?
  var afterSetup = false
  func openStudio() {
    guard save(true), !busy else { return }
    do {
      history = try store.history()
      studio = true
    } catch { self.error = error.localizedDescription }
  }
  var profileOnly = false
  var prepared = PreparedPreview()
  @Published var syncScroll =
    UserDefaults.standard.object(forKey: "folio.syncScroll") as? Bool ?? true
  func toggleScrollSync(_ defaults: UserDefaults = .standard) {
    syncScroll.toggle()
    defaults.set(syncScroll, forKey: "folio.syncScroll")
    if syncScroll { (editor?.delegate as? Manuscript.Delegate)?.sync() }
  }
  var warmEnabled = false
  func warm(delay: Duration) {
    guard warmEnabled, selected != nil,
      Site.all.contains(where: {
        $0.slug.lowercased() == site.slug.lowercased()
          && $0.repo.standardizedFileURL.path == site.repo.standardizedFileURL.path
      })
    else { return }
    prepared.request(site, post, delay: delay)
  }
  @Published var firstPostTip = false
  @Published var siteNames: [String: String] = [:]
  var missingSiteIcons = Set<Site>()
  var siteIcons: [Site: CGImage] = [:]
  var connections = RepositoryList()
  private var started = false
  func start() {
    guard !started else { return }
    started = true
    catalog.warm()
    warmEnabled = true
    siteNames = connections.defaults.dictionary(forKey: "fold.siteNames") as? [String: String] ?? [:]
    sites = connections.read()
    let lastSite = connections.defaults.string(forKey: "fold.lastSite")
    site = sites.first { $0.folder == lastSite } ?? sites.first ?? .empty
    if sites.isEmpty { setup() } else { load(site) }
  }
  func connectSite(_ target: Site, initialPath: String? = nil) throws {
    var next = sites
    if let index = next.firstIndex(where: { $0.slug == target.slug }) {
      next[index] = target
    } else {
      next.append(target)
    }
    try connections.save(next)
    firstPostTip = sites.isEmpty && initialPath == nil && !target.offline
    sites = next
    load(target, path: initialPath)
  }
  func setup(profile: Bool = false) {
    guard !busy, save(true) else { return }
    profileOnly = profile
    onboarding = true
  }
  @Published var posts: [Post] = [] {
    didSet { libraryVersion &+= 1; articleIndex[site] = nil }
  }
  private(set) var libraryVersion = 0
  private(set) var savedDraftVersion = 0
  @Published var shelf = Shelf()
  func updateShelf(_ next: Shelf) {
    guard next != shelf else { return }
    do {
      try store.save(next, Shelf.file(site))
      shelf = next
    } catch { self.error = error.localizedDescription }
  }
  @Published var selected: Post? { didSet { parsed = nil } }
  private var fromEditor = false
  var draft = Draft(base: "", text: "") {
    willSet { if !fromEditor { objectWillChange.send() } }
    didSet { parsed = nil }
  }
  @Published var dirty: Set<String> = []
  var pendingReviews: [Site: [String: String]] = [:]
  var checkingMerges = false
  @Published var backgroundLibraryVersion = 0 { didSet { articleIndex.removeAll() } }
  var articleIndex: [Site: [ArticleHit]] = [:]
  var pendingArticle: (hit: ArticleHit, newTab: Bool)?
  var paletteForTab = false
  @Published var allSites = false
  @Published var unpushed: [Site: Set<String>] = [:]

  func changeCount(_ target: Site) -> Int {
    if target.offline { return 0 }
    let paths = unpushed[target] ?? []
    guard target == site, let p = selected else { return paths.count }
    let edited = changed && draft.text != draft.base && draft.text != draft.sent
    return paths.count - (paths.contains(p.path) ? 1 : 0) + (edited ? 1 : 0)
  }

  var canRestartForUpdate: Bool {
    guard canSwitchSite, editor?.hasMarkedText() != true else { return false }
    return (Array(threads.values) + [chat]).allSatisfy {
      $0.active == nil && $0.evaluation?.pending != true &&
        $0.request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
  }

  @Published var maintenance: MaintenancePage?
  var canSwitchSite: Bool {
    maintenance == nil && !busy && !creating && !palette && !studio && !onboarding && !showSettings
      && localReview == nil && artworkPanel == nil && !showingHistory && voiceSession == nil && !showingLearnedPhrases && cleanup == nil && !polishing && !confirm && !discard && error == nil
  }

  func switchLibrary(to target: Site?) {
    guard canSwitchSite, target.map({ sites.contains($0) }) ?? true else { return }
    query = ""
    allSites = target == nil
    if mode == .topics { mode = .write }
    sidebar = true
    if let target, target != site { load(target) }
  }
  @Published var linkTarget: String?
  @Published var mode = Mode.write { didSet { if mode != .topics { linkTarget = nil } } }
  @Published var query = ""
  @Published var blogs = true
  @Published var highlights = true
  #if VISUAL_TESTS
  @Published var highlightStyle = HighlightStyle()
  #else
  @Published var highlightStyle = HighlightStyle.load() {
    didSet {
      highlightStyle.save()
      if oldValue.keptPhrases != highlightStyle.keptPhrases || oldValue.customPhrases != highlightStyle.customPhrases {
        let keptChanges = (oldValue.keptPhrases ?? []).symmetricDifference(highlightStyle.keptPhrases ?? [])
        let customChanges = (oldValue.customPhrases ?? []).symmetricDifference(highlightStyle.customPhrases ?? [])
        TellHistory().reset(keptChanges.union(customChanges))
        stats.filterTells(in: analyzed, keeping: highlightStyle.keptPhrases, custom: highlightStyle.customPhrases)
      }
    }
  }
  #endif
  // A new typing burst changes the footer even when the draft was already
  // dirty. Observe that label independently of the editor and library.
  @Observable final class SaveStatus { var text = "" }
  let saveStatus = SaveStatus()
  var status: String {
    get { saveStatus.text }
    set { saveStatus.text = newValue }
  }
  @Published var busy = false
  @Published var error: String?
  @Published var stats = Analysis("")
  @Published var analyzed = ""
  @Published var history: [Revision] = []
  @Published var showingHistory = false
  var afterSocial: DeskAction?
  @Published var showingSocial = false
  @Published var voiceSession: VoiceSession?
  @Published var showingUpdateCheck = false
  @Published var showingLearnedPhrases = false
  @Published var cleanup: VoiceCleanup?
  @Published var polishing = false
  @Published var confirm = false
  @Published var discard = false
  @Published var sidebar = true
  var store = Store()
  @Published var assistant = false
  @Published var settings = PromptSettings.load()
  var settingsTab = WritingTab.highlights
  @Published var showSettings = false
  var scope = NSRange(location: 0, length: 0)
  @Published var chat = Conversation()
  var threads: [String: Conversation] = [:]
  private var activeThreadKey: String?
  weak var editor: NSTextView?
  weak var previewWeb: WKWebView?
  let paletteHandoff = PaletteHandoff()
  @Published var palette = false { didSet { if !palette { paletteHandoff.reset() } } }
  var pendingCommand: DeskAction?
  var embedCatalog = EmbedCatalog()
  var pendingEmbed: (UUID, String, Int, String)?
  @Published var clickedEmbed: PreviewEmbed?
  func insertPendingEmbed() {
    guard let (token, original, position, code) = pendingEmbed else { return }
    pendingEmbed = nil
    guard session == token, mode.writing || mode == .source, let view = editor,
      view.isEditable, !view.hasMarkedText(), view.string.utf8.elementsEqual(original.utf8),
      original.utf8.elementsEqual((mode == .source ? draft.text : post.body).utf8),
      position >= (mode == .source ? post.meta.utf16.count : 0), position <= original.utf16.count
    else { error = "Click in the article body and try inserting the embed again."; return }
    if EmbedCatalog.needsIntro(original, at: position, hasHeader: !post.meta.isEmpty) {
      error = "Hugo reads a leading brace as a file header. Add a heading or some text before the embed."
      return
    }
    view.window?.makeFirstResponder(view)
    view.breakUndoCoalescing()
    view.insertText(EmbedCatalog.block(code, in: original, at: position),
                    replacementRange: NSRange(location: position, length: 0))
    view.breakUndoCoalescing()
    view.undoManager?.setActionName("Insert Embed")
  }
  func ask() {
    if captureSelection() { return }
    if assistant { assistant = false } else { perform(.chat) }
  }
  func canApply(_ turn: Turn) -> Bool {
    guard turn.decision == nil, turn.hasChange, let target = turn.target else { return false }
    if let id = turn.threadID {
      guard chat.id == id, chat.evaluation?.current?.id == turn.id || chat.turns.contains(where: { $0.id == turn.id && $0.decision == nil })
      else { return false }
    }
    let body = post.body
    return turn.snapshot.utf8.elementsEqual(body.utf8) && target.matches(body)
  }
  func applyRefresh(_ turn: Turn, body: String) -> Bool {
    guard turn.quotes.isEmpty, turn.target?.text == turn.snapshot,
      !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, body != turn.snapshot
    else { return false }
    return applyTurn(turn, replacement: body)
  }
  func accept(_ turn: Turn) {
    _ = applyTurn(turn, replacement: turn.replacement)
  }
  private func applyTurn(_ turn: Turn, replacement: String) -> Bool {
    guard canApply(turn), let q = turn.target, save(true)
    else { return false }
    prefix = post.meta
    scope = q.range
    if mode != .split && mode != .source { mode = .write }
    guard applyAI(replacement) else { return false }
    chat.decide(turn, .applied)
    return true
  }
  @discardableResult func applyAI(_ replacement: String, author: String = "AI") -> Bool {
    let old = draft.text
    let replacementText = prefix + (post.body as NSString).replacingCharacters(in: scope, with: replacement)
    guard replacementText != old else { return false }
    let new = ModifiedDate.stamp(replacementText, base: draft.base, site: site, path: post.path)
    do {
      try recordCheckpoint(
        Revision(
          time: Date(), site: site.name, path: post.path, before: old, after: new, author: author))
      checkpoint = new
      // Register the same range replacement as typing so earlier typing and redo survive.
      let source = mode == .source
      if let view = editor, let window = view.window, !view.hasMarkedText(),
         view.string.utf8.elementsEqual((source ? old : post.body).utf8) {
        var range = scope
        if source { range.location += prefix.utf16.count }
        window.makeFirstResponder(view)
        view.breakUndoCoalescing()
        view.insertText(replacement, replacementRange: range)
        view.breakUndoCoalescing()
        view.undoManager?.setActionName(author == "AI" ? "AI Edit" : author)
      }
      edit(new)
      prefix = post.meta
      save(false)
      analyze()
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  let voiceWriter = VoiceWriter()
  private func recordCheckpoint(_ revision: Revision) throws {
    try store.appendRevision(revision)
    if revision.author == nil {
      voiceWriter.schedule(store) { [weak self] message in self?.error = message }
    }
  }
  var pending: Task<Void, Never>?
  var session = UUID()
  var lastSavedText = ""
  var checkpoint = ""
  var prefix = ""
  private var parsed: Post?
  var post: Post {
    if let parsed { return parsed }
    let value = Post(selected?.path ?? "", draft.text)
    parsed = value
    return value
  }
  var changed: Bool { draft.text != selected?.text }
  var conflict: Bool {
    (draft.base != selected?.text || (draft.isNew == true && selected?.localOnly != true))
      && changed
  }
  var revision: Revision {
    Revision(
      time: Date(), site: site.name, path: post.path, before: checkpoint, after: draft.text,
      session: session)
  }
  var filtered: [Post] {
    posts.filter { p in
      (!blogs || site.isArticle(p.path) || dirty.contains(p.path))
        && (query.isEmpty || p.title.localizedCaseInsensitiveContains(query)
          || p.path.localizedCaseInsensitiveContains(query))
    }.sorted { dirty.contains($0.path) && !dirty.contains($1.path) }
  }
  func load(_ target: Site, refresh: Bool = false, path: String? = nil) {
    guard target != .empty, !busy, save(true) else { return }
    busy = true
    let last = path ?? (site == target ? selected?.path : nil)
    Task {
      defer {
        busy = false
        if started && !refresh && pendingReviews[target]?.isEmpty == false { checkForMerges() }
      }
      do {
        if refresh && !target.offline { try await Task.detached { try Git(target).fetch() }.value }
        let snapshot = try await repositories.library(target)
        var list = snapshot.posts
        list.insert(
          contentsOf: try store.localPosts(target, excluding: Set(list.map { $0.path })), at: 0)
        if target.offline && list.isEmpty {
          let draft = Draft(base: "", text: "", isNew: true)
          let file = "Get Started.md"
          try store.save(draft, target.folder + "/" + file + ".json")
          list = [.placeholder(file, draft)]
        }
        let changes = try store.libraryChanges(target, list, reconcile: true)
        if let path, !list.contains(where: { $0.path == path }) {
          throw Failure("This file is no longer available. Refresh the repository and try again.")
        }
        let restored = try Shelf.read(store, target)
        site = target
        if refresh { siteIcons[target] = nil; missingSiteIcons.remove(target) }
        embedCatalog = snapshot.embeds
        posts = list
        let available = Set(list.map(\.path))
        var seen = Set<String>()
        shelf = restored
        if let tabs = restored.tabs {
          var pruned = restored
          pruned.tabs = tabs.filter { available.contains($0) && seen.insert($0).inserted }
          updateShelf(pruned)
        }
        if started { connections.defaults.set(target.folder, forKey: "fold.lastSite") }
        pendingReviews[target] = changes.reviews
        dirty = changes.dirty
        unpushed[target] = changes.unpushed
        selected = nil
        query = ""
        let preferred = last.flatMap { available.contains($0) ? $0 : nil }
          ?? shelf.recent.first.flatMap { tabPaths.contains($0) ? $0 : nil }
          ?? tabPaths.first ?? shelf.recent.first
        if let p = list.first(where: { $0.path == preferred }) ?? filtered.first ?? list.first {
          if !target.isArticle(p.path) { blogs = false }
          open(p)
          if afterSetup {
            afterSetup = false
            history = try store.history()
            studio = false
          }
        }
      } catch {
        afterSetup = false
        self.error = error.localizedDescription
      }
    }
  }
  var tabPaths: [String] { shelf.tabs ?? [] }

  func closeTab(_ path: String) {
    guard !busy, tabPaths.count > 1, let i = tabPaths.firstIndex(of: path) else { return }
    if selected?.path == path {
      let neighbor = tabPaths[i + 1 < tabPaths.count ? i + 1 : i - 1]
      guard let next = posts.first(where: { $0.path == neighbor }) else { return }
      open(next)
      guard selected?.path == neighbor else { return }
    }
    removeTab(path)
  }

  func removeTab(_ path: String) {
    var next = shelf
    next.tabs = tabPaths.filter { $0 != path }
    updateShelf(next)
  }

  func open(_ p: Post) { open(p, inNewTab: false) }
  func open(_ p: Post, inNewTab: Bool) {
    guard save(true) else { return }
    do {
      var d = try store.draft(site, p.path) ?? Draft(base: p.text, text: p.text)
      if !p.localOnly && (d.text == d.base || d.text == p.text) {
        if d.base != p.text && d.text == p.text {
          try store.save(Draft(base: p.text, text: p.text), site.folder + "/" + p.path + ".json")
        }
        d = Draft(base: p.text, text: p.text)
      }
      let key = site.name + "/" + p.path
      // Never evict a prompt, a comparison, attached context or an active job.
      if let oldKey = activeThreadKey, oldKey != key, chat.isPristine {
        if threads[oldKey] === chat { threads.removeValue(forKey: oldKey) }
      }
      chat = threads[key] ?? Conversation()
      threads[key] = chat
      activeThreadKey = key
      prepared.queue.stop(clear: true)
      prepared = PreparedPreview()
      reviewKeeps.removeAll()
      reviewMarks = []
      revisit = nil
      session = UUID()
      var paths = tabPaths
      if !paths.contains(p.path) {
        if !inNewTab, let current = selected?.path, let i = paths.firstIndex(of: current) {
          paths[i] = p.path
        } else { paths.append(p.path) }
      }
      var next = shelf.opening(p.path)
      next.tabs = paths
      selected = p
      updateShelf(next)
      draft = d
      prepared.artwork = pendingArtwork.mapValues(store.artURL)
      lastSavedText = d.text
      checkpoint = d.text
      prefix = post.meta
      mode = conflict ? .changes : mode == .split ? .split : .write
      status = site.offline ? "Saved locally" : changed ? "Local draft" : "On " + site.branch
      warm(delay: .milliseconds(180))
      analyze()
    } catch { self.error = error.localizedDescription }
  }
  private var analysisTask: Task<Void, Never>?
  private var analyzing: String?
  func analyze() {
    let body = post.body
    #if VISUAL_TESTS
    stats = Analysis(body, custom: highlightStyle.customPhrases)
    stats.filterTells(in: body, keeping: highlightStyle.keptPhrases, custom: highlightStyle.customPhrases)
    analyzed = body
    #else
    if analyzing?.utf8.elementsEqual(body.utf8) == true { return }
    analysisTask?.cancel()
    analyzing = nil
    guard !analyzed.utf8.elementsEqual(body.utf8) else { return }
    analyzing = body
    let custom = highlightStyle.customPhrases
    analysisTask = Task { [weak self] in
      let result = await Task.detached(priority:.userInitiated) { Analysis(body, custom: custom) }.value
      guard let self, !Task.isCancelled else { return }
      analyzing = nil
      guard post.body.utf8.elementsEqual(body.utf8) else { return }
      var filtered = result
      filtered.filterTells(in: body, keeping: highlightStyle.keptPhrases, custom: highlightStyle.customPhrases)
      stats = filtered
      analyzed = body
    }
    #endif
  }
  func edit(_ text: String, typing: Bool = false) {
    if !reviewMarks.isEmpty { reviewMarks = [] }
    // TextKit already displays each keystroke. Keep the model current for
    // commands and saves, without rebuilding the whole window per character.
    fromEditor = typing && mode.writing && !assistant
      && (status == "Editing" || (changed && draft.sent == nil))
      && chat.evaluation == nil && chat.turns.isEmpty && changed == (text != selected?.text)
    draft.text = text
    fromEditor = false
    if mode == .split { warm(delay: .milliseconds(360)) }
    if status != "Editing" { status = "Editing" }
    pending?.cancel()
    pending = Task {
      do { try await Task.sleep(for: .milliseconds(360)) } catch { return }
      save(false)
      analyze()
    }
  }
  @discardableResult func save(_ record: Bool) -> Bool {
    guard let p = selected else { return true }
    pending?.cancel()
    let warmAfterSave = status == "Editing" && mode == .write
    defer { if warmAfterSave { warm(delay:.milliseconds(950)) } }
    if record && analyzed != post.body { analyze() }
    do {
      if status == "Editing" || record && checkpoint != draft.text {
        if draft.text != lastSavedText && !conflict {
          let stamped = ModifiedDate.stamp(draft.text, base: draft.base, site: site, path: p.path)
          if stamped != draft.text {
            if checkpoint == draft.text { checkpoint = stamped }
            draft.text = stamped
            prefix = post.meta
          }
        }
        try store.save(draft, site.folder + "/" + p.path + ".json")
        if let i = articleIndex[site]?.firstIndex(where: { $0.path == p.path }) {
          articleIndex[site]?[i] = ArticleHit(post,site:site)
        }
        if lastSavedText != draft.text { savedDraftVersion &+= 1 }
        lastSavedText = draft.text
        if record || status == "Editing" {
          let log = ReviewLog.load(store,site)
          if let removed = log.pending[p.path] {
            reviewEvent {
              if !post.body.contains(removed) { $0.retained += 1 }
              $0.pending.removeValue(forKey:p.path)
            }
          }
        }
        if p.localOnly, let i = posts.firstIndex(where: { $0.path == p.path }) {
          posts[i] = .placeholder(p.path, draft)
        }
        if dirty.contains(p.path) != changed {
          if changed { dirty.insert(p.path) } else { dirty.remove(p.path) }
        }
        if changed && draft.text != draft.base && draft.text != draft.sent {
          unpushed[site, default: []].insert(p.path)
        } else {
          unpushed[site]?.remove(p.path)
        }
        if record && checkpoint != draft.text {
          try recordCheckpoint(revision)
          checkpoint = draft.text
        }
        status = site.offline || changed ? "Saved locally" : "On " + site.branch
      }
      return true
    } catch {
      self.error = error.localizedDescription
      return false
    }
  }
  func showHistory() {
    guard save(true) else { return }
    do {
      history = try store.history()
      showingHistory = true
    } catch { self.error = error.localizedDescription }
  }
  func resolvePushConflict(_ item: PushItem, latest: Post, keepDraft: Bool) throws -> Draft {
    let path = item.id
    guard latest.path == path, site.contains(path),
      let index = posts.firstIndex(where: { $0.path == path }), !posts[index].localOnly,
      let saved = try store.draft(site, path), saved.isNew != true,
      saved.base.utf8.elementsEqual(item.draft.base.utf8),
      saved.text.utf8.elementsEqual(item.draft.text.utf8),
      selected?.path != path || draft.text.utf8.elementsEqual(saved.text.utf8)
    else { throw Failure("Your draft changed. Reopen Push to compare the latest versions.") }

    let changed = saved.text != latest.text
    var next = Draft(base: latest.text, text: keepDraft && changed ? saved.text : latest.text)
    if keepDraft && changed {
      next.artwork = saved.artwork
    } else if changed {
      try store.appendRevision(Revision(time: Date(), site: site.name, path: path,
        before: saved.text, after: latest.text, author: "Restore"))
    }
    try store.save(next, site.folder + "/" + path + ".json")
    posts[index] = latest
    savedDraftVersion &+= 1
    pendingReviews[site]?.removeValue(forKey: path)
    if next.text != next.base {
      dirty.insert(path)
      unpushed[site, default: []].insert(path)
    } else {
      dirty.remove(path)
      unpushed[site]?.remove(path)
    }
    if selected?.path == path {
      pending?.cancel()
      checkpoint = next.text
      draft = next
      lastSavedText = next.text
      open(latest)
    }
    return next
  }

  func replace(with text: String) {
    guard let p = selected, save(true) else { return }
    if text != draft.text {
      do {
        try recordCheckpoint(
          Revision(
            time: Date(), site: site.name, path: p.path, before: draft.text, after: text,
            author: "Restore"))
        checkpoint = text
      } catch {
        self.error = error.localizedDescription
        return
      }
    }
    draft.base = p.text
    draft.isNew = p.localOnly
    edit(text)
    prefix = post.meta
    save(true)
    analyze()
    mode = .write
  }
}
