import SwiftUI

@main struct Everyday {
  @MainActor static func main() async throws {
    setbuf(stdout, nil)
    _ = NSApplication.shared
    let big = CommandLine.arguments.contains("large")
    let count = big ? 2000 : 150
    let sections = big ? 240 : 24
    let folder = PreviewWorkspace.temporary()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let m = Model()
    m.store = Store(root: folder)
    m.site = Site(
      name: "Fixture", folder: "fixture", slug: "fixture/test", branch: "main", root: "content/",
      location: folder.path)
    m.sites = [m.site]
    func article(_ i: Int) -> Post {
      let unit = """
        ## Notes from café \(i)

        We looked carefully at [this report](https://example.org/reports/\(i)) before we published it. The **first draft** was written quickly. We really wanted to see what would happen if we gave the same set of notes to a second editor and asked for a shorter version of the story.

        """
      return Post(
        "content/blog/story-\(i).md",
        "---\ntitle: Field notes \(i)\n---\n"
          + String(repeating: unit + "\n", count: i < 51 ? sections : 6))
    }
    let posts = (0..<count).map(article)
    m.posts = posts
    let w = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 1280, height: 820), styleMask: .borderless,
      backing: .buffered, defer: false)
    let view = NSHostingView(rootView: Desk(m: m))
    func flush() {
      view.layoutSubtreeIfNeeded()
      w.displayIfNeeded()
      CATransaction.flush()
    }
    func now() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }
    func emit(_ name: String, _ i: Int, _ start: Double, _ mid: Double) {
      let end = now()
      print(
        big ? "large" : "typical", name, i, end - start, mid - start, end - mid,
        DeciderStatus.footprint(getpid()) ?? 0)
    }
    print("fixture", count, posts[0].body.utf8.count, Analysis(posts[0].body).words)
    let start = now()
    m.open(posts[0])
    w.contentView = view
    w.orderBack(nil)
    flush()
    guard let e = m.editor else { throw Failure("No editor") }
    w.makeFirstResponder(e)
    precondition(e.isEditable && e.string == posts[0].body)
    emit("mount", 0, start, start)
    for i in 1...50 {
      try await Task.sleep(for: .milliseconds(35))
      let t = now()
      m.open(posts[i])
      let mid = now()
      flush()
      while m.editor?.string != posts[i].body {
        if now() - t > 2000 { throw Failure("Stale editor") }
        await Task.yield()
        flush()
      }
      emit("open", i, t, mid)
      guard m.editor === e, e.isEditable else { throw Failure("Editor replaced") }
    }
    try await Task.sleep(for: .milliseconds(500))
    let p = posts[50]
    let offset = (p.body as NSString).range(of: "this report").location
    w.makeFirstResponder(e)
    e.setSelectedRange(NSRange(location: offset, length: 0))
    var expected = p.body
    for i in 0..<250 {
      let key = String(Array("short")[i % 5])
      let t = now()
      e.insertText(key, replacementRange: NSRange(location: NSNotFound, length: 0))
      let mid = now()
      flush()
      emit("type", i, t, mid)
      expected = (expected as NSString).replacingCharacters(
        in: NSRange(location: offset + i, length: 0), with: key)
      guard e.selectedRange().location == offset + i + 1, m.draft.text == p.meta + expected,
        e.string == expected
      else { throw Failure("Lost edit") }
      if i % 5 == 4 {
        let t = now()
        precondition(m.save(true))
        let mid = now()
        flush()
        emit("save", i / 5, t, mid)
        let d = try m.store.draft(m.site, p.path)
        precondition(d?.text == p.meta + expected && m.checkpoint == d?.text)
      }
      try await Task.sleep(for: .milliseconds(25))
    }
    try await Task.sleep(for: .milliseconds(700))
    m.voiceWriter.flush()
    let history = try m.store.history()
    precondition(history.count == 50 && m.analyzed == expected && m.error == nil)
    print("done", DeciderStatus.footprint(getpid()) ?? 0)
    w.orderOut(nil)
  }
}
