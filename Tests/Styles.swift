import CoreText
import SwiftUI

@main struct Styles {
  @MainActor static func main() throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    CTFontManagerRegisterFontsForURL(
      cwd.appendingPathComponent("Resources/InterVariable.ttf") as CFURL, .process, nil)
    let m = Model()
    m.store = Store(
      root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
    m.posts = try Git(m.site).posts()
    m.open(m.posts.first { $0.path.hasSuffix("how-i-built-rolodex.md") }!)
    m.history = [
      ("notes.md", "I recently began a test.", "I ran a test."),
      ("writing.md", "It is worth noting that the team finished.", "We finished."),
      ("research.md", "It is worth noting that the results varied.", "Results varied."),
    ].map { Revision(time: Date(), site: m.site.name, path: $0.0, before: $0.1, after: $0.2) }
    m.settings.update(m.site) {
      $0.voiceSamples = Array(m.posts.prefix(2).map(\.path))
      $0.voiceProfile = "Short lines"
    }
    defer { try? FileManager.default.removeItem(at: m.store.root) }
    let fixture = TestPassage(Post("example.md", String(repeating: "I ran a test. ", count: 30)))!
    var history = [VoiceTrial]()
    for i in 1...3 {
      let rounds = (0..<3).map { n in
        TrialRound(
          original: fixture, brief: "Example", baseline: "Example", current: "Example",
          votes: Array(repeating: n < i ? "Current" : n == 1 ? "Tie" : "Baseline", count: 2))
      }
      history.insert(
        VoiceTrial(
          current: VoiceVersion(text: "Fixture \(i)", sources: []),
          baseline: history.first?.current ?? .plain, engine: "Simulated preview", rounds: rounds),
        at: 0)
    }
    let folder = cwd.appendingPathComponent("Previews")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for name in [
      "Commands", "Create", "Jev", "Topics", "LinkPaths", "LinkPathsSmall", "TopicsSmall",
      "VoiceStudio",
      "Goals",
      "Comparison",
      "Scores", "Studio", "Chat",
      "Writing",
      "Files", "Context", "Site", "Onboarding",
      "LinkReview", "Learning", "Profile",
    ] {
      if name == "Scores" { try m.store.save(history, VoiceTrial.file(m.site)) }
      let look = name == "Studio" ? Look.studio : Look.midnight
      let map = name.hasPrefix("Topics") || name.hasPrefix("LinkPaths")
      m.mode = map ? .topics : .write
      m.linkTarget =
        name == "LinkPathsSmall"
        ? m.posts.first?.path
        : name == "LinkPaths" ? m.posts.first { $0.title.hasPrefix("How One Blog") }?.path : nil
      m.sidebar = false
      m.assistant = name == "Chat"
      if m.assistant {
        m.chat.request = "Tighten these paragraphs in my voice."
        for line in m.post.body.components(separatedBy: "\n").filter({ !$0.isEmpty }).prefix(2) {
          m.chat.add(Quote(text: line, range: (m.post.body as NSString).range(of: line)))
        }
      }
      let defaults = UserDefaults(suiteName: "FolioPreview." + look.rawValue)!
      defaults.set(look.rawValue, forKey: "folioLook")
      let settings = !map && !["Chat", "LinkPaths", "Topics", "Studio"].contains(name)
      let studio = ["VoiceStudio", "Comparison", "Scores"].contains(name)
      let width =
        name == "LinkReview"
        ? 660 : name.hasSuffix("Small") ? 1000 : studio ? 850 : settings ? 812 : 1170
      let height =
        name == "LinkReview"
        ? 502 : name.hasSuffix("Small") ? 620 : studio ? 606 : settings ? 572 : 765
      let demo = LinkPlan(
        site: m.site,
        source: Post(
          "content/blog/launch.md",
          "---\ntitle: How we launched our first guide\n---\nAfter publication, we used internal links to bring readers from older posts into the new guide."
        ),
        target: Post(
          "content/blog/internal-linking.md",
          "---\ntitle: A practical guide to internal links\n---\n"))
      let root =
        name == "Commands"
        ? AnyView(CommandPalette(look: look, choose: { _ in }).preferredColorScheme(.dark))
        : name == "Create"
          ? AnyView(NewPost(m: m, look: look).preferredColorScheme(.dark))
          : name == "LinkReview"
            ? AnyView(
              LinkReview(
                m: m, plan: demo, look: look, applied: { _ in }, path: demo.route,
                suggestion: try demo.match(4, "internal links")
              ).preferredColorScheme(.dark))
            : studio
              ? AnyView(
                VoiceStudio(m: m, page: name == "Comparison" ? 1 : name == "Scores" ? 2 : 0))
              : name == "Goals"
                ? AnyView(
                  Onboarding(
                    m: m, step: 4, site: m.site,
                    goals: VoiceProgress(
                      posts: m.posts, site: m.site, history: m.history,
                      version: VoiceVersion(m.settings.rules(m.site)))))
                : name == "Learning"
                  ? AnyView(Learning(m: m))
                  : name == "Profile"
                    ? AnyView(
                      Onboarding(
                        m: m, step: 3, site: m.site,
                        summary: try VoiceAnalysis.describe(Array(m.posts.prefix(12)))))
                    : name == "Onboarding"
                      ? AnyView(Onboarding(m: m))
                      : settings
                        ? AnyView(
                          WritingSettings(
                            m: m,
                            tab: name == "Jev"
                              ? .jev
                              : name == "Site"
                                ? .site
                                : name == "Files" ? .files : name == "Context" ? .context : .prompt)
                        )
                        : AnyView(Desk(m: m))
      let view = NSHostingView(
        rootView: root.defaultAppStorage(defaults).frame(
          width: CGFloat(width), height: CGFloat(height)))
      let window = NSWindow(
        contentRect: NSMakeRect(0, 0, CGFloat(width), CGFloat(height)), styleMask: [.borderless],
        backing: .buffered,
        defer: false)
      window.appearance = NSAppearance(named: look == .midnight ? .darkAqua : .aqua)
      window.contentView = view
      window.setFrameOrigin(NSPoint(x: -5000, y: 0))
      window.alphaValue = 0
      window.orderBack(nil)
      RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.55))
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])!.write(
        to: folder.appendingPathComponent(name + ".png"))
      window.orderOut(nil)
    }
  }
}
