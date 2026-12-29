import SwiftUI

// Replay a chat response during sustained draft scrolling. No provider or network required.
@main struct StreamScroll {
  @MainActor static func main() async throws {
    setbuf(stdout, nil)
    NSApplication.shared.setActivationPolicy(.prohibited)
    let folder = PreviewWorkspace.temporary()
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: folder) }
    let m = Model()
    m.store = Store(root: folder)
    m.site = Site(name:"Fixture", folder:"fixture", slug:"fixture/test", branch:"main", root:"content/", location:folder.path)
    m.sites = [m.site]
    let paragraph = "I checked the numbers in [the report](https://example.org). Of the 40 people who replied, 37 said they build tools with AI. Here’s what I learned from their answers.\n\n"
    let post = Post("content/blog/test.md", "---\ntitle: Notes\n---\n" + String(repeating:paragraph,count:400))
    m.posts = [post]
    m.open(post)
    m.assistant = true
    let chat = m.chat
    let w = NSWindow(contentRect:NSRect(x:-5000,y:0,width:1280,height:820),styleMask:.borderless,backing:.buffered,defer:false)
    w.alphaValue = 0
    let host = NSHostingView(rootView: Desk(m:m))
    w.contentView = host
    w.orderBack(nil)
    func flush() {
      host.layoutSubtreeIfNeeded()
      w.displayIfNeeded()
      CATransaction.flush()
    }
    func now() -> Double { ProcessInfo.processInfo.systemUptime * 1000 }
    try await Task.sleep(for:.milliseconds(700))
    flush()
    guard let editor = m.editor, let scroll = editor.enclosingScrollView else { throw Failure("Missing editor") }
    for size in [0, 20, 180] {
      let job = StreamJob()
      let initial = String(repeating:paragraph,count:size)
      chat.turns = [Turn(provider:.codex,choice:EngineChoice(),request:"Explain this report",quotes:[],sources:[],target:nil,snapshot:"",answer:initial)]
      #if BASELINE
      chat.active = job
      #else
      chat.begin(job)
      #endif
      try await Task.sleep(for:.milliseconds(400))
      var times = [Double](), last = now(), expected = initial
      for i in 0..<150 {
        let start = now()
        if size > 0 {
          let delta = i % 10 == 9 ? " café.\n\n" : " a sample"
          expected += delta
          #if BASELINE
          chat.turns[0].answer += delta
          #else
          chat.receive(delta, from:job)
          #endif
        }
        let y = CGFloat((i+1)*36)
        scroll.contentView.scroll(to:NSPoint(x:0,y:y))
        scroll.reflectScrolledClipView(scroll.contentView)
        flush()
        precondition(abs(scroll.contentView.bounds.minY-y)<1)
        if i > 0 { times.append(start-last) }
        last = start
        try await Task.sleep(for:.microseconds(Int(max(0,16.667 - (now()-start))*1000)))
      }
      #if !BASELINE
      if size > 0 {
        try await Task.sleep(for:.milliseconds(100))
        flush()
        func find(_ view: NSView) -> NSTextView? {
          if let text = view as? NSTextView, text.string == expected { return text }
          for child in view.subviews { if let match = find(child) { return match } }
          return nil
        }
        guard let live = find(host) else { throw Failure("Reply not rendered") }
        precondition(live.visibleRect.maxY >= live.bounds.maxY - 1, "Last line out of view")
        precondition(live.isSelectable && !live.isEditable && live.bounds.width > 100)
      }
      #endif
      chat.stop()
      precondition(chat.turns[0].answer == expected && editor.string == post.body)
      times.sort()
      print("initial bytes",initial.utf8.count,"scroll intervals ms median",times[74],"p95",times[141],"max",times.last!,"over 25ms",times.filter{$0>25}.count,"of",times.count)
    }
  }
}
