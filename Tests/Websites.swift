import SwiftUI
import WebKit

@main struct Websites {
  @MainActor static func main() async throws {
    setbuf(stdout, nil)
    NSApplication.shared.setActivationPolicy(.prohibited)
    for site in Site.all {
      let model = Model()
      let domain = "FolioScrollTest." + UUID().uuidString
      let defaults = UserDefaults(suiteName: domain)!
      defer { defaults.removePersistentDomain(forName: domain) }
      model.syncScroll = true
      model.site = site
      model.store = Store(root: PreviewWorkspace.temporary())
      defer { try? FileManager.default.removeItem(at: model.store.root) }
      let seed = PostSeed(
        title: "A test of \"quotes\" & links", summary: "A small test.", slug: "folio-preview-test",
        kind: .study)
      let start = Date()
      let base = seed.make(site, site.destinations[0], toml: site.personal, outline: true)
      let path = site.personal ? "/ads/monday_300_a.png" : "/apple-touch-icon.png"
      let article = Post(
        base.path,
        base.text + "\nA **bold** example\n\nQuick test sentence\n\n![Test image](\(path))\n\n"
          + String(repeating: "Some text for scrolling.\n\n", count: 55))
      model.warmEnabled = true
      model.open(article)
      let warm = model.prepared
      await warm.queue.settle()
      guard warm.queue.value != nil else { throw Failure("Warmup failed " + warm.queue.issue) }
      for _ in 0..<100 where warm.web.isLoading { try await Task.sleep(for: .milliseconds(50)) }
      let before = warm.queue.value
      let ready = Date()
      model.perform(.split)
      let host = NSHostingView(rootView: Desk(m: model))
      let window = NSWindow(
        contentRect: NSRect(x: -5000, y: 0, width: 1280, height: 800), styleMask: [.borderless],
        backing: .buffered, defer: false)
      window.contentView = host
      window.alphaValue = 0
      window.orderBack(nil)
      func waitFor(_ phrase: String) async throws -> WKWebView {
        for _ in 0..<250 {
          if let web = model.previewWeb, web.bounds.width >= 280, !web.isLoading,
            let text = try? await web.evaluateJavaScript("document.body.innerText") as? String,
            text.contains(phrase)
          {
            return web
          }
          try await Task.sleep(for: .milliseconds(100))
        }
        let shown = try? await model.previewWeb?.evaluateJavaScript("document.body.innerText.slice(0,100)")
        print("Preview diagnostic", model.mode, model.post.path, model.previewWeb?.bounds.width ?? -1, shown ?? "nil")
        throw Failure("Missing preview of " + phrase + " on " + site.name)
      }
      let web = try await waitFor("What I tested")
      precondition(
        before === model.prepared.queue.value && web === warm.web && !warm.queue.building)
      print("Warm split ready", Date().timeIntervalSince(ready))
      print(site.name, web.url?.path ?? "no url", Date().timeIntervalSince(start))
      guard web.url?.scheme == "folio-site", web.url?.path == "/blog/folio-preview-test",
        let editor = model.editor
      else { throw Failure("Missing live article") }
      let left = editor.convert(editor.bounds, to: nil)
      let right = web.convert(web.bounds, to: nil)
      print("Pane widths", left.width, right.width)
      precondition(left.midX < right.midX && min(left.width, right.width) >= 280)
      let phrase = "What I tested"
      let range = (editor.string as NSString).range(of: phrase)
      window.makeFirstResponder(editor)
      editor.setSelectedRange(range)
      try await Task.sleep(for: .milliseconds(120))
      func mirrored() async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
          web.callAsyncJavaScript(
          "return [...(CSS.highlights.get('fold-selection') || [])].map(r=>r.toString()).join('')",
            arguments: [:], in: nil, in: .defaultClient) { result in
              continuation.resume(with: result.map { $0 as? String ?? "" })
            }
        }
      }
      let selected = try await mirrored()
      guard selected == phrase else { throw Failure("Selection mismatch: " + selected) }
      editor.setSelectedRange(NSRange(location: range.location, length: 0))
      try await Task.sleep(for: .milliseconds(100))
      let cleared = try await mirrored()
      precondition(cleared.isEmpty)
      let prose = (editor.string as NSString).range(of: "A **bold** example")
      editor.setSelectedRange(prose)
      try await Task.sleep(for: .milliseconds(100))
      let rich = try await mirrored()
      precondition(rich == "A bold example")
      let replace = (editor.string as NSString).range(of: "Quick test sentence")
      let editStart = Date()
      editor.insertText("Live preview sentence", replacementRange: replace)
      var live = false
      for _ in 0..<32 {
        if try await web.evaluateJavaScript("document.body.innerText.includes('Live preview sentence')") as? Bool == true {
          live = true
          break
        }
        try await Task.sleep(for:.milliseconds(5))
      }
      guard live else { throw Failure("No immediate edit in preview") }
      print("Plain text visible ms",Date().timeIntervalSince(editStart)*1000)
      editor.insertText("Quick test sentence", replacementRange: (editor.string as NSString).range(of: "Live preview sentence"))
      print("Mirrored selection, Markdown, clearing and live edits passed")
      let css = try await web.evaluateJavaScript("document.styleSheets.length") as! Int
      precondition(css > 0)
      _ = try await web.evaluateJavaScript(
        "document.querySelector('img[alt=\"Test image\"]').click();true")
      window.makeFirstResponder(web)
      model.commandK()
      try await Task.sleep(for: .milliseconds(300))
      let selection = model.chat.quotes.first?.text
      model.assistant = false
      print("Image context", selection ?? "missing")
      precondition(selection?.contains("Test image") == true)
      let loaded =
        try await web.evaluateJavaScript(
          "document.querySelector('img[alt=\"Test image\"]').naturalWidth") as! Int
      precondition(loaded > 0)
      model.toggleScrollSync(defaults)
      precondition(!defaults.bool(forKey: "folio.syncScroll"))
      _ = try await web.evaluateJavaScript("window.scrollTo(0,360);true")
      try await Task.sleep(for: .milliseconds(200))
      let refresh = Date()
      model.edit(article.text + "\nFirst change")
      try await Task.sleep(for: .milliseconds(120))
      model.edit(article.text + "\nLatest revision")
      let updated = try await waitFor("Latest revision")
      try await Task.sleep(for: .milliseconds(300))
      let scroll = try await updated.evaluateJavaScript("window.scrollY") as! Double
      print("Live update including debounce", Date().timeIntervalSince(refresh), "scroll", scroll)
      precondition(updated === web && scroll > 300)
      let clip = editor.enclosingScrollView!.contentView
      clip.scroll(to: NSPoint(x: 0, y: 0))
      try await Task.sleep(for: .milliseconds(150))
      let independent = try await web.evaluateJavaScript("window.scrollY") as! Double
      precondition(independent > 300)
      model.toggleScrollSync(defaults)
      try await Task.sleep(for: .milliseconds(180))
      let aligned = try await web.evaluateJavaScript("window.scrollY") as! Double
      precondition(aligned < 5 && defaults.bool(forKey: "folio.syncScroll"))
      for f in [0.6, 1.0, 0.0] {
        clip.scroll(to: NSPoint(x: 0, y: (editor.bounds.height - clip.bounds.height) * f))
        try await Task.sleep(for: .milliseconds(250))
        let fraction =
          try await web.evaluateJavaScript(
            "scrollY/(document.documentElement.scrollHeight-innerHeight)") as! Double
        print("Scroll", f, fraction)
        precondition(abs(fraction - f) < 0.23)
      }
      let image = try await updated.takeSnapshot(configuration: nil)
      try NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(
        using: .png, properties: [:])!.write(
          to: URL(fileURLWithPath: "/private/tmp/folio-live-" + site.folder + ".png"))
      let asset = try ArtKind.hero.crop(Data(contentsOf: URL(fileURLWithPath: "Resources/FolioMark.png")))
      try model.applyArtwork(asset, kind: .hero, alt: "Fold test image")
      await model.prepared.queue.settle()
      if !model.prepared.queue.issue.isEmpty { throw Failure(model.prepared.queue.issue) }
      guard let link = PostArt.path(model.post, .hero), let page = model.prepared.queue.value else {
        throw Failure("Missing hero metadata")
      }
      let previewBytes = try Data(contentsOf: page.assets.appendingPathComponent(link))
      precondition(previewBytes == asset)
      print("Approved hero loaded in the isolated site preview")
      model.perform(.write)
      try await Task.sleep(for: .milliseconds(250))
      model.open(Post("content/blog/switch-post.md", article.text))
      let obsolete = model.prepared
      model.edit(article.text + "\nchanged")
      model.open(Post("README.md", "# Notes\n\nFirst version"))
      precondition(
        obsolete !== model.prepared && obsolete.queue.value == nil && !obsolete.queue.building
          && !model.prepared.queue.building)
      model.perform(.split)
      let fallback = try await waitFor("First version")
      model.edit("# Notes\n\nSecond version")
      let refreshed = try await waitFor("Second version")
      precondition(fallback === refreshed)
      print("Markdown fallback updated in place")
      window.orderOut(nil)
      window.contentView = nil
    }
  }
}
