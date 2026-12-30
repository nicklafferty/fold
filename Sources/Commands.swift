import SwiftUI
import WebKit

enum DeskAction: String, CaseIterable {
  case chat = "Ask AI about this post"
  case cleanup = "Remove AI writing"
  case learnedPhrases = "What Fold has learned"
  case polish = "Review & Polish"
  case reviewCut = "What would I cut?"
  case distribute = "Social posts"
  case personalVoice = "Your voice profile"
  case scorecard = "Model scorecard"
  case theme = "Change theme"
  case split = "Open Split"
  case write = "Open Write"
  case writeLikeMe = "Write like me"
  case newPost = "New post"
  case source = "Edit Markdown source"
  case preview = "Preview post"
  case highlights = "Toggle writing highlights"
  case changes = "Review changes"
  case history = "Revision history"
  case topics = "Explore topic map"
  case library = "Toggle sidebar"
  case voice = "Voice studio"
  case hero = "Import cover image"
  case social = "Import social image"
  case push = "Push to GitHub"
  case reviewLead = "Find my opening"
  case reviewVoice = "Where do I sound different?"
  case reviewEvidence = "Check my receipts"
  case reviewMeaning = "Did I change the meaning?"
  case reviewSkip = "What can I skip?"
  case reviewTitle = "Does the headline pay off?"
  case reviewCard = "Check the share card"
  case highlightSettings = "Customize highlights"
  case shortcuts = "Keyboard shortcuts"
  case embedTweet = "Embed tweet"
  case embedVideo = "Embed YouTube video"
  case embedPodcast = "Embed Spotify episode"
  case maintenance = "Site maintenance"
  case docs = "Open Fold docs"
  case searchConsole = "Google Search Console"
  case checkUpdates = "Check for updates"
  case settings = "Writing settings"
  var symbol: String {
    switch self {
    case .checkUpdates: return "arrow.triangle.2.circlepath"
    case .docs: return "book"
    case .searchConsole: return "chart.line.uptrend.xyaxis"
    case .maintenance: return "heart.text.square"
    case .embedTweet: return "quote.bubble"
    case .embedVideo: return "play.rectangle"
    case .embedPodcast: return "headphones"
    case .personalVoice: return "waveform"
    case .writeLikeMe: return "pencil.and.outline"
    case .learnedPhrases: return "text.magnifyingglass"
    case .cleanup: return "eraser"
    case .polish: return "wand.and.stars"
    case .distribute: return "paperplane"
    case .push: return "arrow.up"
    case .theme: return "paintpalette"
    case .scorecard: return "chart.bar"
    case .chat: return "bubble.left"
    case .split: return "rectangle.split.2x1"
    case .write: return "pencil"
    case .newPost: return "square.and.pencil"
    case .source: return "chevron.left.forwardslash.chevron.right"
    case .preview: return "eye"
    case .highlights: return "highlighter"
    case .changes: return "plusminus"
    case .history: return "clock.arrow.circlepath"
    case .topics: return "point.3.connected.trianglepath.dotted"
    case .library: return "sidebar.left"
    case .voice: return "waveform"
    case .hero: return "photo"
    case .social: return "rectangle.on.rectangle"
    case .reviewCut, .reviewLead, .reviewVoice, .reviewEvidence, .reviewMeaning, .reviewSkip, .reviewTitle, .reviewCard: return "text.magnifyingglass"
    case .highlightSettings: return "paintpalette"
    case .shortcuts: return "keyboard"
    case .settings: return "gearshape"
    }
  }
  var hint: String {
    switch self {
    case .personalVoice: return "personal insights learn archive export writing style vocabulary"
    case .writeLikeMe: return "blind voice test rewrite personalized"
    case .checkUpdates: return "fold version upgrade latest release"
    case .docs: return "help documentation guides manual"
    case .searchConsole: return "gsc traffic google analytics oauth"
    case .maintenance: return "health what to fix bulk find replace links scheduled dates"
    case .cleanup: return "tells clean up voice humanize strip clichés highlights slop"
    case .learnedPhrases: return "learning learned habits patterns my phrases repeated words ai tells cuts"
    case .polish: return "and ai tells filler checker internal links publish"
    case .distribute: return "content flywheel share twitter x linkedin buffer schedule chart repurpose analytics"
    case .push: return "publish pull request"
    case .embedTweet: return "insert x post twitter shortcode"
    case .embedVideo: return "insert clip video shortcode"
    case .embedPodcast: return "insert podcast audio shortcode"
    case .shortcuts: return "hotkeys key bindings keys commands settings"
    case .highlightSettings: return "palette color colour adverbs passive filler long sentence settings"
    case .reviewCut: return "decider local review trim filler sentences"
    case .reviewLead: return "decider local review lead intro hook"
    case .reviewVoice: return "decider local review voice tone drift"
    case .reviewEvidence: return "decider local review evidence claims sources"
    case .reviewMeaning: return "decider local review rewrite facts changes"
    case .reviewSkip: return "decider local review duplicate repetition paragraphs"
    case .reviewTitle: return "decider local review title promise"
    case .reviewCard: return "decider local review thumbnail crop social og"
    case .hero: return "cover artwork picture"
    case .social: return "og og:image open graph share card artwork"
    case .theme: return "appearance midnight paper studio dark light"
    case .scorecard: return "evals scoreboard rankings wins picks blind comparisons"
    case .chat: return "chat assistant question"
    case .split: return "live preview website side by side"
    case .write: return "editor focus close split"
    case .source: return "front matter"
    case .topics: return "links skyline"
    default: return ""
    }
  }
  var shortcut: String {
    switch self {
    case .push: return "⌘P"
    case .write: return "⌘["
    case .split: return "⌘]"
    case .newPost: return "⌘N"
    case .history: return "⇧⌘H"
    case .library: return "⌘B"
    case .voice: return "⇧⌘V"
    case .settings: return "⌘,"
    default: return ""
    }
  }
}
struct CommandSearch {
  enum Result: Hashable {
    case command(DeskAction)
    case article(ArticleHit)
  }
  var postsOnly = false { didSet { index = 0; rebuild() } }
  var query = "" { didSet { index = 0; rebuild() } }
  var articles = [ArticleHit]() { didSet { rebuild() } }
  var catalog = EmbedCatalog() { didSet { index = 0; rebuild() } }
  private(set) var rows = DeskAction.allCases.filter(EmbedCatalog().supports).map(Result.command)
  var index = 0
  var selection: Result? { rows.indices.contains(index) ? rows[index] : nil }
  var current: DeskAction? {
    if case .command(let action) = selection { return action }
    return nil
  }
  var article: ArticleHit? {
    if case .article(let hit) = selection { return hit }
    return nil
  }

  private mutating func rebuild() {
    let words = query.lowercased().split(whereSeparator: { $0.isWhitespace })
    let posts = ArticleHit.matches(query, in: articles)
    if postsOnly {
      rows = (words.isEmpty ? Array(articles.prefix(20)) : posts).map(Result.article)
      return
    }
    var names = [Result](), aliases = [Result]()
    for action in DeskAction.allCases where catalog.supports(action) {
      let label = action.rawValue.lowercased()
      if words.allSatisfy({ label.contains($0) }) {
        names.append(.command(action))
      } else if words.allSatisfy({ label.contains($0) || action.hint.contains($0) }) {
        if posts.isEmpty { names.append(.command(action)) }
        else { aliases.append(.command(action)) }
      }
    }
    rows = names + posts.map(Result.article) + aliases
  }
  mutating func step(_ by: Int) {
    if !rows.isEmpty { index = (index + by + rows.count) % rows.count }
  }
}

extension Quote {
  static func selected(_ range: NSRange, in text: String, post: Post, source: Bool) -> Quote? {
    guard range.length > 0, text.utf8.elementsEqual((source ? post.text : post.body).utf8) else {
      return nil
    }
    let offset = source ? post.meta.utf16.count : 0
    guard range.location >= offset else { return nil }
    let bodyRange = NSRange(location: range.location - offset, length: range.length)
    guard let r = Range(bodyRange, in: post.body) else { return nil }
    return Quote(text: String(post.body[r]), range: bodyRange)
  }
  static func rendered(_ text: String, body: String) -> Quote? {
    guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
    let ns = body as NSString
    let first = ns.range(of: text, options: .literal)
    let unique =
      first.location != NSNotFound && first == ns.range(of: text, options: [.backwards, .literal])
    return Quote(text: text, range: unique ? first : NSRange(location: NSNotFound, length: 0))
  }
}
extension Model {
  func navigate(_ next: Mode) {
    guard save(true) else { return }
    prefix = post.meta
    mode = next
    if next == .split { sidebar = false }
  }
  func perform(_ action: DeskAction) {
    switch action {
    case .distribute: if selected != nil && !busy && save(true) { showingSocial = true }
    case .checkUpdates: showingUpdateCheck = true
    case .docs: NSWorkspace.shared.open(FoldHelp.url())
    case .searchConsole: if !busy && save(true) { maintenance = .google }
    case .maintenance: if !busy && save(true) { maintenance = .health }
    case .embedTweet, .embedVideo, .embedPodcast: break // Handled inside the palette.
    case .chat, .scorecard:
      if mode == .topics { navigate(.write) }
      if action == .scorecard { chat.requestedEvalSheet = .scorecard }
      assistant = true
      chat.focus = UUID()
    case .personalVoice, .writeLikeMe:
      guard !busy, selected != nil else { return }
      var target: Quote?
      if action == .writeLikeMe, let editor, mode.writing || mode == .source {
        var range = editor.selectedRange()
        if range.length == 0 && range.location <= editor.string.utf16.count {
          range = (editor.string as NSString).paragraphRange(for: range)
        }
        if range.length > 0, let quote = Quote.selected(range, in: editor.string, post: post, source: mode == .source) {
          let trimmed = quote.text.trimmingCharacters(in: .whitespacesAndNewlines)
          if !trimmed.isEmpty {
            let local = (quote.text as NSString).range(of: trimmed, options: .literal)
            target = Quote(text: trimmed, range: NSRange(location: quote.range.location + local.location, length: local.length))
          }
        }
      }
      voiceSession = VoiceSession(token: session, body: post.body, quote: target, testing: action == .writeLikeMe)
    case .learnedPhrases: showingLearnedPhrases = true
    case .cleanup:
      guard selected != nil, !busy, cleanup == nil else { return }
      if !mode.writing { navigate(.write) }
      let body = post.body
      let matches = analyzed.utf8.elementsEqual(body.utf8) ? stats.tells :
        VoiceCleanup.filtered(VoiceCleanup.scan(body, custom: VoiceCleanup.customMatcher(highlightStyle.customPhrases)), in: body, keeping: highlightStyle.keptPhrases)
      cleanup = VoiceCleanup(session: session, body: body, hits: matches)
    case .polish:
      if selected != nil && save(true) { polishing = true }
    case .push:
      guard !site.offline else { error = "This draft is stored on your Mac. Connect a GitHub site to publish posts."; return }
      if (changed || !dirty.isEmpty) && save(true) { confirm = true }
    case .newPost: creating = true
    case .split: navigate(.split)
    case .write: navigate(.write)
    case .source: navigate(.source)
    case .preview: navigate(.preview)
    case .changes: navigate(.changes)
    case .topics: navigate(.topics)
    case .history: showHistory()
    case .highlights:
      if !mode.writing { navigate(.write) }
      if Mark.allCases.contains(where: highlightStyle.shows) { highlights.toggle() }
      else { perform(.highlightSettings) }
    case .library:
      if mode == .topics {
        navigate(.write)
        sidebar = true
      } else {
        sidebar.toggle()
      }
    case .reviewCut, .reviewLead, .reviewVoice, .reviewEvidence, .reviewMeaning, .reviewSkip, .reviewTitle, .reviewCard:
      if selected != nil && !busy && save(true) { localReview = ReviewKind(rawValue: action.rawValue) }
    case .hero, .social:
      if selected != nil && !busy && save(true) { artworkPanel = action == .hero ? .hero : .social }
    case .voice: openStudio()
    case .theme:
      settingsTab = .appearance
      showSettings = true
    case .shortcuts:
      settingsTab = .shortcuts
      showSettings = true
    case .settings, .highlightSettings:
      settingsTab = action == .highlightSettings ? .highlights : .context
      showSettings = true
    }
  }
  func commandK() {
    guard selected != nil, !busy else { return }
    firstPostTip = false
    if palette {
      palette = false
      return
    }
    if captureSelection() { return }
    showPalette()
  }
  func commandT() {
    guard selected != nil, canSwitchSite else { return }
    firstPostTip = false
    showPalette(newTab: true)
  }
  private func showPalette(newTab: Bool = false) {
    paletteForTab = newTab
    paletteHandoff.begin(in: editor?.window ?? NSApp?.keyWindow)
    palette = true
  }
  func attach(_ quote: Quote) {
    chat.select(quote, in: post.body)
    perform(.chat)
  }
  func captureSelection() -> Bool {
    if mode.writing || mode == .source, let view = editor, let window = view.window,
      window.firstResponder === view, view.selectedRange().length > 0
    {
      let selection = view.selectedRange()
      if let q = Quote.selected(selection, in: view.string, post: post, source: mode == .source) {
        view.setSelectedRange(NSRange(location: NSMaxRange(selection), length: 0))
        attach(q)
      } else {
        error = "Select text inside the article body. Front matter stays local."
      }
      return true
    }
    if let web = previewWeb, let responder = web.window?.firstResponder as? NSView,
      responder === web || responder.isDescendant(of: web)
    {
      let token = session
      web.evaluateJavaScript(PreviewSelection.read, in: nil, in: .defaultClient) {
        [weak self, weak web] result in
        guard let self, let web, self.session == token, self.previewWeb === web else { return }
        if case .success(let value) = result, let string = value as? String,
          let quote = Quote.rendered(string, body: self.post.body)
        {
          self.attach(quote)
        } else {
          self.showPalette()
        }
      }
      return true
    }
    return false
  }
}

// Own focus synchronously for the few frames before the SwiftUI field joins the window.
// Only this window's first responder gets key events. Replay through AppKit for IME support.
@MainActor final class PaletteHandoff: NSResponder {
  private var pending = [NSEvent]()
  override var acceptsFirstResponder: Bool { true }
  override func keyDown(with event: NSEvent) { pending.append(event) }
  func begin(in window: NSWindow?) {
    reset()
    guard let window else { return }
    nextResponder = window
    if !window.makeFirstResponder(self) { reset() }
  }
  func reset() {
    pending.removeAll()
    nextResponder = nil
  }
  func deliver(to field: NSTextField) {
    guard !pending.isEmpty, let editor = field.currentEditor() else { reset(); return }
    let keys = pending
    reset()
    for event in keys { editor.keyDown(with: event) }
  }
}

// The field editor consumes up/down before SwiftUI key handlers see them.
private struct PaletteField: NSViewRepresentable {
  let handoff: PaletteHandoff?
  let newTab: Bool
  @Binding var query: String
  let move: (Int) -> Void
  let submit: () -> Void

  final class Coordinator: NSObject, NSTextFieldDelegate {
    var field: PaletteField
    init(_ field: PaletteField) { self.field = field }
    func controlTextDidChange(_ notification: Notification) {
      if let input = notification.object as? NSTextField { field.query = input.currentEditor()?.string ?? input.stringValue }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
      guard !textView.hasMarkedText() else { return false }
      switch command {
      case #selector(NSResponder.moveDown(_:)): field.move(1)
      case #selector(NSResponder.moveUp(_:)): field.move(-1)
      case #selector(NSResponder.insertNewline(_:)): field.submit()
      default: return false
      }
      return true
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  final class Input: NSTextField {
    weak var handoff: PaletteHandoff?
    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard let window else { return }
      if handoff == nil || window.firstResponder !== handoff {
        if window.makeFirstResponder(self) { return }
      }
      // Keep collecting input in order until SwiftUI finishes installing the binding.
      DispatchQueue.main.async { [weak self] in
        guard let self, let window = self.window else { return }
        guard window.makeFirstResponder(self) else { return }
        self.handoff?.deliver(to: self)
      }
    }
  }
  func makeNSView(context: Context) -> NSTextField {
    let input = Input()
    input.handoff = handoff
    input.stringValue = query
    let prompt = newTab ? "Search titles or URLs for a new tab" : "Search commands, titles or URLs"
    input.placeholderString = prompt + "…"
    input.setAccessibilityLabel(prompt)
    input.font = .systemFont(ofSize: 18)
    input.isBordered = false
    input.drawsBackground = false
    input.focusRingType = .none
    input.usesSingleLineMode = true
    input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    input.delegate = context.coordinator
    return input
  }
  func updateNSView(_ input: NSTextField, context: Context) {
    context.coordinator.field = self
    if input.currentEditor() == nil && input.stringValue != query { input.stringValue = query }
  }
}

struct CommandPalette: View {
  let look: Look
  var model: Model? = nil
  var tourArticle: ((ArticleHit) -> Void)? = nil
  let choose: (DeskAction?) -> Void
  @State private var loading = false
  @State private var missingSites = [String]()
  @State var search = CommandSearch()
  @State var themeIndex: Int?
  @State private var embedding: DeskAction?
  @AppStorage("folioLook") private var selectedLook = Look.midnight

  private func open(_ article: ArticleHit) {
    if let tourArticle { tourArticle(article); return }
    model?.pendingArticle = (article, search.postsOnly)
    choose(nil)
  }

  private func loadArticles() async {
    guard let model else { return }
    loading = true
    defer { loading = false }
    let active = model.site
    for site in [active] + model.sites.filter({ $0 != active }) {
      do {
        var hits = try await model.commandArticles(for: site)
        guard !Task.isCancelled else { return }
        if site == active, let path = model.selected?.path, let i = hits.firstIndex(where: { $0.path == path }) {
          hits[i] = ArticleHit(model.post, site: site)
        }
        if search.postsOnly && site == active {
          hits.removeAll { $0.path == model.selected?.path }
        }
        let selected = search.index == 0 ? nil : search.selection
        search.articles += hits
        if let selected, let i = search.rows.firstIndex(of: selected) { search.index = i }
      } catch {
        if Task.isCancelled { return }
        missingSites.append(model.displayName(site))
      }
    }
  }

  private func resultRow(_ result: CommandSearch.Result, selected: Bool) -> some View {
    Button {
      switch result {
      case .article(let hit): open(hit)
      case .command(let action): run(action)
      }
    } label: {
      HStack(spacing: 12) {
        switch result {
        case .command(let item):
          Image(systemName: item.symbol).frame(width: 20)
            .foregroundStyle(selected ? look.accent : look.subtle)
          Text(item.rawValue)
          Spacer()
          Text(item.shortcut).foregroundStyle(look.subtle)
        case .article(let hit):
          Image(systemName: "doc.text").frame(width: 20)
            .foregroundStyle(selected ? look.accent : look.subtle)
          VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: hit.title).lineLimit(1)
            Text(verbatim: (model?.displayName(hit.site) ?? hit.site.name) + "  ·  " + hit.route)
              .font(.callout).foregroundStyle(look.subtle).lineLimit(1).truncationMode(.middle)
          }.frame(height: 52)
          Spacer()
        }
        if selected { Text("↩").foregroundStyle(look.subtle) }
      }.padding(.horizontal, 12).frame(minHeight: 37)
        .background(selected ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
  }

  private func run(_ action: DeskAction) {
    if [.embedTweet, .embedVideo, .embedPodcast].contains(action) {
      embedding = action
      return
    }
    guard tourArticle == nil, action == .theme else { choose(action); return }
    themeIndex = ThemeChoices.themes.firstIndex(of: look)
  }

  private func applyTheme(_ theme: Look) {
    selectedLook = theme
    choose(nil)
  }

  private func moveTheme(_ step: Int) {
    let count = ThemeChoices.themes.count
    themeIndex = ((themeIndex ?? 0) + step + count) % count
  }

  @FocusState private var focused: Bool
  var body: some View {
    VStack(spacing: 0) {
      if let embedding, let model {
        EmbedPrompt(action: embedding, catalog: search.catalog, back: { self.embedding = nil }) { code in
          if let view = model.editor {
            model.pendingEmbed = (model.session, view.string, view.selectedRange().location, code)
          }
          choose(nil)
        }
      } else if let themeIndex {
        HStack {
          Button { self.themeIndex = nil } label: { Label("Commands", systemImage: "chevron.left") }
            .buttonStyle(.plain).foregroundStyle(look.accent)
          Spacer()
          Text("Change theme").font(.headline)
        }.padding(.horizontal, 20).frame(height: 60)
        Divider()
        ThemeChoices(current: look, cursor: themeIndex, choose: applyTheme)
          .padding(20).frame(height: 138).focusable().focusEffectDisabled().focused($focused)
          .onKeyPress(.leftArrow) { moveTheme(-1); return .handled }
          .onKeyPress(.rightArrow) { moveTheme(1); return .handled }
          .onKeyPress(.return) { applyTheme(ThemeChoices.themes[themeIndex]); return .handled }
          .onAppear { focused = true }
        Divider()
        Text("← →  Choose a theme     ↩  Apply").font(.caption).foregroundStyle(look.subtle).frame(height: 36)
      } else {
        HStack(spacing: 12) {
          Image(systemName: "magnifyingglass").foregroundStyle(look.accent)
          PaletteField(handoff: model?.paletteHandoff, newTab: model?.paletteForTab == true, query: Binding(get: { search.query }, set: { search.query = $0 }), move: { search.step($0) }) {
            if let article = search.article { open(article) }
            else if let current = search.current { run(current) }
          }.frame(maxWidth: .infinity)
          Button("esc") { choose(nil) }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
            .foregroundStyle(look.subtle)
        }.padding(.horizontal, 20).frame(height: 60)
        Divider()
        ScrollViewReader { proxy in
          ScrollView {
            LazyVStack(spacing: 2) {
              if search.rows.isEmpty {
                Text(loading ? "Searching sites…" : search.postsOnly ? "No other posts found" : "No commands or posts found").foregroundStyle(look.subtle).padding(32)
              }
              ForEach(Array(search.rows.enumerated()), id: \.element) { index, result in
                resultRow(result, selected: search.index == index).id(result)
              }
              if !missingSites.isEmpty && !search.query.isEmpty {
                Text("Unavailable: " + missingSites.joined(separator:", ")).font(.caption).foregroundStyle(look.subtle)
              }
            }.padding(8)
          }.frame(height: 328).onChange(of: search.index) { if let row = search.selection { proxy.scrollTo(row) } }
            .onChange(of: search.query) { if let row = search.rows.first { proxy.scrollTo(row,anchor:.top) } }
        }
        Divider()
        HStack {
          Text("↑ ↓  Navigate")
          Spacer()
          Text(tourArticle != nil ? "↩  Continue tour" : search.postsOnly ? "↩  Open in new tab" : search.article == nil ? "↩  Run command" : "↩  Open post")
        }.font(.caption).foregroundStyle(look.subtle).padding(.horizontal, 20).frame(height: 36)
      }
    }.frame(width: 514).background(look.canvas).foregroundStyle(look.text).tint(look.accent)
      .task {
        if model?.paletteForTab == true { search.postsOnly = true }
        if let model, model.mode.writing || model.mode == .source, model.editor != nil {
          search.catalog = model.embedCatalog
        }
        await loadArticles()
      }
      .onExitCommand { choose(nil) }
  }
}
