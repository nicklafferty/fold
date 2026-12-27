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
