import SwiftUI
import WebKit

enum DeskAction: String, CaseIterable {
  case chat = "Ask AI about this post"
  case scorecard = "Model scorecard"
  case split = "Open Split"
  case write = "Open Write"
  case newPost = "New post"
  case source = "Edit Markdown source"
  case preview = "Preview post"
  case highlights = "Toggle writing highlights"
  case changes = "Review changes"
  case history = "Revision history"
  case topics = "Explore topic map"
  case library = "Toggle sidebar"
  case voice = "Voice studio"
  case hero = "Generate hero image"
  case social = "Generate social image"
  case polish = "Review & Polish"
  case push = "Push to GitHub"
  case reviewCut = "What would I cut?"
  case reviewLead = "Find my opening"
  case reviewVoice = "Where do I sound different?"
  case reviewEvidence = "Check my receipts"
  case reviewMeaning = "Did I change the meaning?"
  case reviewSkip = "What can I skip?"
  case reviewTitle = "Does the headline pay off?"
  case reviewCard = "Check the share card"
  case highlightSettings = "Customize highlights"
  case shortcuts = "Keyboard shortcuts"
  case settings = "Writing settings"
  var symbol: String {
    switch self {
    case .polish: return "wand.and.stars"
    case .push: return "arrow.up"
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
    case .polish: return "ai tells filler checker internal links publish"
    case .push: return "publish pull request"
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
  var query = "" { didSet { index = 0 } }
  var index = 0
  var rows: [DeskAction] {
    let words = query.lowercased().split(whereSeparator: { $0.isWhitespace })
    return DeskAction.allCases.filter { action in
      let terms = (action.rawValue + " " + action.hint).lowercased()
      return words.allSatisfy { terms.contains($0) }
    }
  }
  var current: DeskAction? { rows.indices.contains(index) ? rows[index] : nil }
  mutating func step(_ by: Int) {
    let n = rows.count
    if n > 0 { index = (index + by + n) % n }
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
    case .chat, .scorecard:
      if mode == .topics { navigate(.write) }
      if action == .scorecard { chat.requestedEvalSheet = .scorecard }
      assistant = true
      chat.focus = UUID()
    case .polish:
      if selected != nil && save(true) { polishing = true }
    case .push:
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
    if palette {
      palette = false
      return
    }
    if captureSelection() { return }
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
          self.palette = true
        }
      }
      return true
    }
    return false
  }
}

struct CommandPalette: View {
  let look: Look
  let choose: (DeskAction?) -> Void
  @State var search = CommandSearch()
  @FocusState private var focused: Bool
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 12) {
        Image(systemName: "magnifyingglass").foregroundStyle(look.accent)
        TextField("Search commands…", text: $search.query).textFieldStyle(.plain).font(
          .system(size: 18)
        ).focused($focused)
          .onSubmit { if let current = search.current { choose(current) } }
          .onKeyPress(.downArrow) {
            search.step(1)
            return .handled
          }
          .onKeyPress(.upArrow) {
            search.step(-1)
            return .handled
          }
        Button("esc") { choose(nil) }.buttonStyle(.plain).keyboardShortcut(.cancelAction)
          .foregroundStyle(look.subtle)
      }.padding(.horizontal, 20).frame(height: 60)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 2) {
            if search.rows.isEmpty {
              Text("No commands found").foregroundStyle(look.subtle).padding(32)
            }
            ForEach(search.rows, id: \.self) { item in
              Button {
                choose(item)
              } label: {
                HStack(spacing: 12) {
                  Image(systemName: item.symbol).frame(width: 20).foregroundStyle(
                    item == search.current ? look.accent : look.subtle)
                  Text(item.rawValue)
                  Spacer()
                  Text(item.shortcut).foregroundStyle(look.subtle)
                  if item == search.current { Text("↩").foregroundStyle(look.subtle) }
                }.padding(.horizontal, 12).frame(height: 37).background(
                  item == search.current ? look.selection : .clear,
                  in: RoundedRectangle(cornerRadius: 7)
                ).contentShape(Rectangle())
              }.buttonStyle(.plain).id(item)
            }
          }.padding(8)
        }.frame(height: 328).onChange(of: search.current) {
          if let current = search.current { proxy.scrollTo(current) }
        }
      }
      Divider()
      HStack {
        Text("↑ ↓  Navigate")
        Spacer()
        Text("↩  Run command")
      }.font(.caption).foregroundStyle(look.subtle).padding(.horizontal, 20).frame(height: 36)
    }.frame(width: 514).background(look.canvas).foregroundStyle(look.text).tint(look.accent)
      .onAppear { focused = true }
  }
}
