import SwiftUI
import UniformTypeIdentifiers
import WebKit

// One private checkout per open preview. Only the serial preview worker writes it.
final class PreviewWorkspace: @unchecked Sendable {
  let lock = NSLock()
  var prepared: String?
  var dir = PreviewWorkspace.temporary()
  static func temporary() -> URL {
    FileManager.default.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(
      "Folio-" + UUID().uuidString)
  }
  static func discard(_ folder: URL) {
    DispatchQueue.global(qos: .utility).async { try? FileManager.default.removeItem(at: folder) }
  }
  deinit { Self.discard(dir) }
}
final class SiteSnapshot: NSObject {
  let workspace: PreviewWorkspace
  private var dir: URL { workspace.dir }
  init(workspace: PreviewWorkspace) { self.workspace = workspace }

  let output = PreviewWorkspace.temporary()
  private(set) var assets: URL!
  private(set) var root: URL!
  private(set) var route = ""
  private(set) var document = Data()
  deinit { PreviewWorkspace.discard(output) }
  static func supports(_ site: Site, _ post: Post) -> Bool {
    !site.managed && Post.safeNewPath(post.path)
      && ((site.personal && post.path.hasPrefix("content/blog/"))
        || (site.growth && post.path.hasPrefix("src/content/blog/")))
  }
  static func build(_ site: Site, _ post: Post, workspace: PreviewWorkspace = PreviewWorkspace(), artwork: [String: URL] = [:])
    throws -> SiteSnapshot
  {
    guard supports(site, post) else { throw Failure("This folder supports Markdown preview.") }
    workspace.lock.lock()
    defer { workspace.lock.unlock() }
    try Task.checkCancellation()
    let snapshot = SiteSnapshot(workspace: workspace)
    try snapshot.render(site, post, artwork: artwork)
    return snapshot
  }
  private func run(_ tool: String, _ args: [String]) throws {
    try Task.checkCancellation()
    let paths = [home.path + "/bin", "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]
    guard
      let exe = paths.map({ $0 + "/" + tool }).first(where: {
        FileManager.default.isExecutableFile(atPath: $0)
      })
    else { throw Failure("Install \(tool) to build this site.") }
    let p = Process()
    p.executableURL = URL(fileURLWithPath: exe)
    p.arguments = args
    p.currentDirectoryURL = dir
    p.environment = [
      "PATH": paths.joined(separator: ":"), "HOME": dir.path, "ASTRO_TELEMETRY_DISABLED": "1",
      "WRANGLER_SEND_METRICS": "false", "NO_COLOR": "1",
    ]
    p.standardInput = FileHandle.nullDevice
    let log = dir.appendingPathComponent(".build-log")
    try Data().write(to: log)
    let out = try FileHandle(forWritingTo: log)
    defer { try? out.close() }
    p.standardOutput = out
    p.standardError = out
    try p.run()
    let deadline = Date().addingTimeInterval(120)
    while p.isRunning {
      if Task.isCancelled || Date() > deadline {
        p.terminate()
        p.waitUntilExit()
        throw Failure("Build stopped. Try Markdown preview or rebuild.")
      }
      Thread.sleep(forTimeInterval: 0.06)
    }
    guard p.terminationStatus == 0 else {
      let lines = (try String(contentsOf: log, encoding: .utf8)).split(separator: "\n")
      throw Failure(lines.suffix(16).joined(separator: "\n"))
    }
  }
  private func extract(_ repo: URL, _ sha: String, _ paths: [String], into destination: URL) throws
  {
    let git = Git(.empty, dir: repo)
    let tree = try git.run(["ls-tree", "-rz", sha, "--"] + paths)
    guard !tree.split(separator: "\0").contains(where: { $0.hasPrefix("120000 ") }) else {
      throw Failure("Preview requires a source tree without symbolic links.")
    }
    let tar = dir.appendingPathComponent("snapshot.tar")
    try git.run(["archive", "--format=tar", "--output=" + tar.path, sha] + paths)
    try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    try run("tar", ["-xf", tar.path, "-C", destination.path])
    try FileManager.default.removeItem(at: tar)
  }
  private func render(_ site: Site, _ post: Post, artwork: [String: URL]) throws {
    let fm = FileManager.default
    try fm.createDirectory(
      at: output, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let git = Git(site)
    let sha = try git.run(["rev-parse", git.ref]).trimmingCharacters(in: .whitespacesAndNewlines)
    let keyID = site.slug + "/" + sha + "/" + post.path
    let prepare = workspace.prepared != keyID
    if prepare {
      PreviewWorkspace.discard(dir)
      workspace.prepared = nil
      workspace.dir = PreviewWorkspace.temporary()
      try fm.createDirectory(
        at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
      let paths =
        site.personal
        ? ["config.toml", "assets", "content", "data", "layouts", "static"]
        : ["src", "public", "package.json", "tsconfig.json", "astro.config.mjs"]
      try extract(site.repo, sha, paths, into: dir)
    }
    assets = dir.appendingPathComponent(site.personal ? "static" : "public")
      .resolvingSymlinksInPath()
    for (path, source) in artwork {
      let file = dir.appendingPathComponent(path).standardizedFileURL.resolvingSymlinksInPath()
      guard file.path.hasPrefix(assets.path + "/"), file.pathExtension == "jpg",
        file.lastPathComponent.hasPrefix("fold-") else { throw Failure("Invalid preview image path.") }
      if !fm.fileExists(atPath: file.path) {
        try fm.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try fm.copyItem(at: source, to: file)
      }
    }
    let target = dir.appendingPathComponent(post.path)
    try fm.createDirectory(
      at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
    try post.text.write(to: target, atomically: true, encoding: .utf8)
    var page: URL
    if site.personal {
      if prepare {
        let theme = "themes/hugo-PaperMod"
        let version = try git.run(["rev-parse", sha + ":" + theme]).trimmingCharacters(
          in: .newlines)
        try extract(
          site.repo.appendingPathComponent(theme), version, [],
          into: dir.appendingPathComponent(theme))
        // Keep navigation metadata, skip expensive image transforms in unrelated bodies.
        let content = dir.appendingPathComponent("content")
        if let files = fm.enumerator(at: content, includingPropertiesForKeys: nil) {
          for case let file as URL in files
          where file.pathExtension == "md"
            && file.resolvingSymlinksInPath().path != target.resolvingSymlinksInPath().path
          {
            let other = Post(file.path, try String(contentsOf: file, encoding: .utf8))
            try other.meta.write(to: file, atomically: true, encoding: .utf8)
          }
        }
        var key = String((post.path as NSString).deletingPathExtension.dropFirst(7)).lowercased()
          .replacingOccurrences(of: " ", with: "-")
        if key.hasSuffix("/index") { key.removeLast(6) }
        let literal = String(decoding: try JSONEncoder().encode(key), as: UTF8.self)
          .replacingOccurrences(of: "\\/", with: "/")
        let config =
          "staticDir = ['folio-empty']\n[segments.folio]\n[[segments.folio.includes]]\npath = "
          + literal + "\n"
        try config.write(
          to: dir.appendingPathComponent("folio.toml"), atomically: true, encoding: .utf8)
        workspace.prepared = keyID
      }
      try run(
        "hugo",
        [
          "-DF", "--config", "config.toml,folio.toml", "--renderSegments", "folio", "--baseURL",
          "http://localhost/", "--destination", output.path,
        ])
      root = output
      let files = fm.enumerator(at: root, includingPropertiesForKeys: nil)
      var matches = [URL]()
      while let file = files?.nextObject() as? URL {
        if file.lastPathComponent == "index.html",
          let html = try? String(contentsOf: file, encoding: .utf8), html.contains("<article"),
          html.contains("post-single")
        {
          matches.append(file)
        }
      }
      guard matches.count == 1 else {
        throw Failure(
          "Hugo couldn’t identify a single blog page for this filename. Check the slug and front matter."
        )
      }
      page = matches[0]
    } else {
      let deps = site.repo.appendingPathComponent("node_modules")
      let cli = "astro/bin/astro.mjs"
      guard fm.fileExists(atPath: deps.appendingPathComponent(cli).path) else {
        throw Failure("Install Growth Circuit’s npm dependencies in the local checkout first.")
      }
      if prepare {
        try fm.createSymbolicLink(
          at: dir.appendingPathComponent("node_modules"), withDestinationURL: deps)
        let pages = dir.appendingPathComponent("src/pages")
        let template = "blog/[slug].astro"
        let data = try Data(contentsOf: pages.appendingPathComponent(template))
        try fm.removeItem(at: pages)
        try fm.createDirectory(
          at: pages.appendingPathComponent("blog"), withIntermediateDirectories: true)
        try data.write(to: pages.appendingPathComponent(template))
        let middleware = dir.appendingPathComponent("src/middleware.ts")
        if fm.fileExists(atPath: middleware.path) { try fm.removeItem(at: middleware) }
        let config = """
          import config from "./astro.config.mjs";
          export default {...config, output:"static", publicDir:"./folio-empty", adapter:undefined, redirects:{},cacheDir:"./.cache",vite:{...config.vite,cacheDir:"./.vite"}};
          """
        try config.write(
          to: dir.appendingPathComponent("folio.mjs"), atomically: true, encoding: .utf8)
        workspace.prepared = keyID
      }
      try run(
        "node", ["node_modules/" + cli, "build", "--config", "folio.mjs", "--outDir", output.path])
      root = output
      page = root.appendingPathComponent(
        "blog/" + target.deletingPathExtension().lastPathComponent + "/index.html")
    }
    route =
      "/"
      + page.resolvingSymlinksInPath().pathComponents.dropFirst(
        root.resolvingSymlinksInPath().pathComponents.count
      ).dropLast().joined(separator: "/")
      + "/"
    let html = try String(contentsOf: page, encoding: .utf8)
    let policy = """
      <meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; style-src 'unsafe-inline' folio-site:; img-src data: folio-site:; font-src data: folio-site:; base-uri 'none'; form-action 'none'">
      """
    let local = html.replacingOccurrences(of: "http://localhost/", with: "folio-site://preview/")
    guard let head = local.range(of: "<head>", options: .caseInsensitive) else {
      throw Failure("Missing website template.")
    }
    document = Data((local[..<head.upperBound] + policy + local[head.upperBound...]).utf8)
  }
  var url: URL {
    URL(string: "folio-site://preview")!.appendingPathComponent(route, isDirectory: true)
  }
}
extension SiteSnapshot: WKURLSchemeHandler {
  func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
    guard let u = task.request.url, u.host == "preview" else {
      task.didFailWithError(URLError(.badURL))
      return
    }
    let data: Data
    let mime: String
    if u == url {
      data = document
      mime = "text/html"
    } else {
      // Read unchanged assets from the prepared checkout instead of copying them per edit.
      let ext = u.pathExtension.lowercased()
      guard
        [
          "css", "jpeg", "jpg", "png", "webp", "gif", "avif", "svg", "woff", "woff2", "ttf", "otf",
          "ico",
        ].contains(ext),
        let file = [output, assets!].lazy.compactMap({ base -> URL? in
          let file = base.appendingPathComponent(u.path).standardizedFileURL
            .resolvingSymlinksInPath()
          guard file.path.hasPrefix(base.resolvingSymlinksInPath().path + "/"),
            FileManager.default.fileExists(atPath: file.path)
          else { return nil }
          return file
        }).first, let bytes = try? Data(contentsOf: file, options: .mappedIfSafe)
      else {
        task.didFailWithError(URLError(.fileDoesNotExist))
        return
      }
      data = bytes
      mime =
        ext == "css"
        ? "text/css"
        : UTType(filenameExtension: ext)?.preferredMIMEType ?? "application/octet-stream"
    }
    task.didReceive(
      URLResponse(url: u, mimeType: mime, expectedContentLength: data.count, textEncodingName: nil))
    task.didReceive(data)
    task.didFinish()
  }
  func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
}

// Only Folio’s isolated content world can access this selection. Page scripts stay disabled.
enum PreviewSelection {
  @MainActor static func mirror(_ model: Model, in web: WKWebView) {
    guard model.previewWeb === web, !web.isLoading else { return }
    var args: [String: Any] = ["text": "", "before": "", "after": "", "follow": model.syncScroll]
    if model.mode == .split, let view = model.editor {
      let r = view.selectedRange()
      let ns = view.string as NSString
      if r.length > 0, NSMaxRange(r) <= ns.length {
        let start = max(0, r.location - 160)
        let end = NSMaxRange(r)
        args["before"] = ns.substring(with: NSRange(location: start, length: r.location - start))
        args["text"] = ns.substring(with: r)
        args["after"] = ns.substring(with: NSRange(location: end, length: min(160, ns.length - end)))
      }
    }
    web.callAsyncJavaScript("window.foldMirror?.(text,before,after,follow)", arguments: args,
      in: nil, in: .defaultClient, completionHandler: nil)
  }
  static let mirrorScript = #"""
    (() => {
      const style = document.createElement('style');
      style.textContent = '::highlight(fold-selection){background-color:#d2c8ff;color:#201740}';
      document.head.append(style);
      const root = document.querySelector('.blog-post-body,.post-content') ||
        document.querySelector('article') || document.querySelector('main') || document.body;
      let index, cachedNodes;
      function nodes() {
        if (cachedNodes) return cachedNodes;
        const walker = document.createTreeWalker(root, NodeFilter.SHOW_TEXT);
        const result = [];
        while (walker.nextNode()) {
          const n = walker.currentNode;
          if (n.data && !n.parentElement.closest('script,style,template,noscript,svg,nav,[hidden]'))
            result.push(n);
        }
        return cachedNodes = result;
      }
      // Keep UTF-16 offsets so one range can span links, emphasis and paragraphs.
      const plain = s => s.replace(/<[^>]*>|\]\([^)]*\)|^\s*(?:[-+*]|\d+\.)\s+/gm,'').replace(/[\s*_\x60#\[\]~]/g,'')
        .replace(/[‘’]/g,"'").replace(/[“”]/g,'"');
      function build() {
        const positions = [], parts = [];
        for (const node of nodes()) {
          for (let i=0;i<node.length;i++) {
            const c = plain(node.data[i]);
            if (c) { parts.push(c); positions.push({node,i}); }
          }
        }
        return {content:parts.join(''),positions};
      }
      window.foldMirror = (text,before,after,follow) => {
        CSS.highlights.delete('fold-selection');
        const term = plain(text);
        if (!term) return;
        const {content,positions} = index ||= build();
        const left = plain(before), right = plain(after);
        let best = -1, score = -1, tie = false;
        for (let p=content.indexOf(term);p>=0;p=content.indexOf(term,p+1)) {
          let l=0,r=0;
          while (l<left.length && left[left.length-l-1]===content[p-1-l]) l++;
          while (r<right.length && right[r]===content[p+term.length+r]) r++;
          if (l+r>score) { best=p; score=l+r; tie=false; }
          else if (l+r===score) tie=true;
        }
        if (best<0 || tie) return;
        const first=positions[best], last=positions[best+term.length-1], range=new Range();
        range.setStart(first.node,first.i);
        range.setEnd(last.node,last.i+1);
        CSS.highlights.set('fold-selection',new Highlight(range));
        const rect=range.getBoundingClientRect();
        if (follow && (rect.bottom<0 || rect.top>innerHeight))
          scrollBy({top:rect.top-innerHeight*0.32,behavior:'instant'});
      };
      // Optimistically update only a unique, literal text run. The local renderer
      // remains authoritative for formatting, structure and ambiguous passages.
      window.foldEdit = (line,offset,count,value) => {
        if (!line.trim() || /[\r\n]/.test(value)) return;
        let hit;
        for (const node of nodes()) {
          const i=node.data.indexOf(line);
          if (i<0) continue;
          if (hit || node.data.indexOf(line,i+1)>=0) return;
          hit={node,i};
        }
        if (!hit) return;
        CSS.highlights.delete('fold-selection');
        hit.node.replaceData(hit.i+offset,count,value);
        index=null;
      };
    })()
    """#

  @MainActor static func install(_ config: WKWebViewConfiguration) {
    let source = mirrorScript + ";\n" + """
      (() => {
        let anchors = [];
        const key = t => t.toLowerCase().replace(/[^\\p{L}\\p{N}]/gu,'').slice(0,42);
        window.folioScroll = data => {
          if (data.points) {
            const nodes = new Map();
            const root = document.querySelector('article') || document.querySelector('main') || document.body;
            for (const el of root.querySelectorAll('h1,h2,h3,h4,h5,h6,p,li,pre,td')) {
              const k = key(el.textContent);
              if(k.length >= 4) nodes.set(k,nodes.has(k) ? null : el);
            }
            anchors = data.points.map(p => [p.y,nodes.get(key(p.text))]).filter(p => p[1]);
          }
          const max = Math.max(0,document.documentElement.scrollHeight-innerHeight);
          let a = 0, b = data.span, c = 0, d = max;
          const top = el => Math.min(max,Math.max(0,el.getBoundingClientRect().top+window.scrollY-20));
          for(const [y,el] of anchors){
            if(y < 36 || y >= data.span) continue;
            if(y <= data.y){a=y;c=top(el);}
            else {b=y;d=top(el);break;}
          }
          const target = c+(d-c)*(data.y-a)/(b-a);
          window.scrollTo({top:target,behavior:'instant'});
        };
        for (const quote of document.querySelectorAll('blockquote.twitter-tweet')) {
          const post = quote.querySelector('a[href*="/status/"]');
          if (!post) continue;
          const link = document.createElement('a');
          link.href = post.href;
          link.textContent = 'View media on X ↗';
          link.style.display = 'block';
          quote.append(link);
        }
        let selected, outline;
        function clear(){
          if (selected) selected.style.outline = outline;
          selected = null;
        }
        document.addEventListener('click', e => {
          clear();
          if (e.target.tagName !== 'IMG') return;
          e.preventDefault();
          selected = e.target;
          outline = selected.style.outline;
          selected.style.outline = '3px solid #8064ed';
          getSelection()?.removeAllRanges();
        },true);
        window.folioSelection = () => {
          const text = getSelection()?.toString();
          if (text) { getSelection().removeAllRanges(); clear(); return text; }
          if (!selected) return '';
          const path = selected.getAttribute('src') || '';
          const alt = selected.alt || 'Image';
          clear();
          return '!['+alt+']('+(path.startsWith('data:') ? 'embedded image' : path.slice(0,2048))+')';
        };
      })()
      """
    config.userContentController.addUserScript(
      WKUserScript(
        source: source, injectionTime: .atDocumentEnd, forMainFrameOnly: true, in: .defaultClient))
  }
  static let read = "window.folioSelection?.() || getSelection()?.toString() || ''"
}
struct SitePage: NSViewRepresentable {
  let snapshot: SiteSnapshot
  let model: Model
  let prepared: PreparedPreview
  class Delegate: NSObject, WKNavigationDelegate, WKURLSchemeHandler {
    weak var model: Model?
    var current: SiteSnapshot?
    var requested: SiteSnapshot?
    var offset = 0.0
    func webView(_ webView: WKWebView, start task: WKURLSchemeTask) {
      guard let current else {
        task.didFailWithError(URLError(.cancelled))
        return
      }
      current.webView(webView, start: task)
    }
    func webView(_ webView: WKWebView, stop task: WKURLSchemeTask) {}
    func webView(
      _ webView: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
      if action.navigationType == .linkActivated, let raw = action.request.url?.absoluteString,
         let item = PreviewEmbed.parse(raw) {
        model?.clickedEmbed = item
      }
      decisionHandler(
        action.navigationType == .other && action.request.url == current?.url
          && action.targetFrame?.isMainFrame == true ? .allow : .cancel)
    }
    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
      if offset > 0 {
        webView.evaluateJavaScript("window.scrollTo(0,\(offset))", completionHandler: nil)
      }
      if let model { PreviewSelection.mirror(model, in: webView) }
    }
    @MainActor func display(_ page: SiteSnapshot, in web: WKWebView) {
      guard requested !== page else { return }
      requested = page
      func load() {
        current = page
        web.load(URLRequest(url: page.url, cachePolicy: .reloadIgnoringLocalCacheData))
      }
      guard current != nil else {
        load()
        return
      }
      web.evaluateJavaScript("window.scrollY") { [weak self] y, _ in
        guard let self, self.requested === page else { return }
        self.offset = y as? Double ?? 0
        load()
      }
    }
  }
  static func makeWeb(_ handler: Delegate) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    config.defaultWebpagePreferences.allowsContentJavaScript = false
    PreviewSelection.install(config)
    config.setURLSchemeHandler(handler, forURLScheme: "folio-site")
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 620, height: 700), configuration: config)
    web.navigationDelegate = handler
    return web
  }
  func makeNSView(context: Context) -> WKWebView {
    let web = prepared.web
    prepared.handler.model = model
    model.previewWeb = web
    PreviewSelection.mirror(model, in: web)
    return web
  }
  func updateNSView(_ web: WKWebView, context: Context) {
    prepared.handler.display(snapshot, in: web)
  }
}

// One build at a time. An obsolete job can never publish its result or error.
@MainActor final class PreviewQueue<Output>: ObservableObject {
  @Published private(set) var value: Output?
  @Published private(set) var building = false
  @Published private(set) var issue = ""
  private var worker: Task<Output, Error>?
  private var pending: Task<Void, Never>?
  var ready: ((Output) -> Void)?
  private var revision = 0
  func stop(clear: Bool = false) {
    revision += 1
    pending?.cancel()
    worker?.cancel()
    building = false
    if clear {
      value = nil
      issue = ""
    }
  }
  func schedule(delay: Duration, build: @escaping @Sendable () throws -> Output) {
    revision += 1
    pending?.cancel()
    worker?.cancel()
    let ticket = revision
    let prior = worker
    if !building { building = true }
    if !issue.isEmpty { issue = "" }
    pending = Task { [weak self] in
      do {
        try await Task.sleep(for: delay)
        _ = await prior?.result
        try Task.checkCancellation()
        guard let self, self.revision == ticket else { return }
        let job = Task.detached(priority: .utility) {
          try Task.checkCancellation()
          return try build()
        }
        self.worker = job
        let result = try await job.value
        guard self.revision == ticket else { return }
        self.ready?(result)
        self.value = result
      } catch {
        guard let self, self.revision == ticket else { return }
        self.issue = error.localizedDescription
      }
      guard let self, self.revision == ticket else { return }
      self.worker = nil
      self.building = false
    }
  }
  func settle() async { await pending?.value }
}
@MainActor final class PreparedPreview {
  let queue = PreviewQueue<SiteSnapshot>()
  var artwork: [String: URL] = [:]
  let workspace = PreviewWorkspace()
  let handler = SitePage.Delegate()
  lazy var web = SitePage.makeWeb(handler)
  private var requested: String?
  init() {
    queue.ready = { [weak self] snapshot in
      guard let self else { return }
      self.handler.display(snapshot, in: self.web)
    }
  }
  func request(_ site: Site, _ post: Post, delay: Duration = .zero, force: Bool = false) {
    guard SiteSnapshot.supports(site, post) else { return }
    if !force, requested == post.text, queue.building || queue.value != nil || !queue.issue.isEmpty
    {
      return
    }
    requested = post.text
    let workspace = workspace
    let files = artwork
    queue.schedule(delay: delay) { try SiteSnapshot.build(site, post, workspace: workspace, artwork: files) }
  }
}
struct WebsitePreview: View {
  let site: Site, post: Post, look: Look
  let model: Model
  var live = false
  let prepared: PreparedPreview
  @ObservedObject private var queue: PreviewQueue<SiteSnapshot>
  @State private var showSite = false
  init(site: Site, post: Post, look: Look, model: Model, live: Bool = false) {
    self.site = site
    self.post = post
    self.look = look
    self.model = model
    self.live = live
    prepared = model.prepared
    queue = model.prepared.queue
  }
  #if VISUAL_TESTS
    static func fixture(_ m: Model, mobile: Bool, site: Bool) -> Self {
      var v = Self(site: m.site, post: m.post, look: .midnight, model: m)
      v._mobile = State(initialValue: mobile)
      v._showSite = State(initialValue: site)
      return v
    }
  #endif
  var showing: Bool { live || showSite }
  var snapshot: SiteSnapshot? { showing ? queue.value : nil }
  @State private var mobile = false
  @State private var details = false
  @State private var fallback: Post?
  @State private var embeds: [PreviewEmbed] = []
  @State private var showEmbeds = false
  var supported: Bool { SiteSnapshot.supports(site, post) }
  var body: some View {
    VStack(spacing: 0) {
      if supported || live || !embeds.isEmpty {
        HStack(spacing: 9) {
          if showing && queue.building {
            ProgressView().controlSize(.small)
          } else if showing && !queue.issue.isEmpty {
            Button {
              details.toggle()
            } label: {
              Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }.buttonStyle(.plain).help("Show build error")
          } else if live {
            Image(systemName: "circle.fill").font(.system(size: 7)).foregroundStyle(look.accent)
          }
          Text(
            showing && queue.building
              ? "Updating…"
              : showing && !queue.issue.isEmpty
                ? (snapshot == nil ? "Build failed" : "Last good build")
                : snapshot?.route ?? "Markdown"
          ).lineLimit(1).truncationMode(.middle).foregroundStyle(look.subtle)
          Spacer(minLength: 0)
          if live {
            Button {
              model.toggleScrollSync()
            } label: {
              Image(systemName: "link").overlay {
                if !model.syncScroll {
                  Rectangle().frame(width: 19, height: 1.5).rotationEffect(.degrees(48))
                }
              }.foregroundStyle(model.syncScroll ? look.accent : look.subtle).frame(
                width: 24, height: 24
              ).contentShape(Rectangle())
            }.buttonStyle(.plain).help(
              model.syncScroll ? "Unsync scrolling" : "Sync scrolling with editor"
            ).accessibilityLabel(
              model.syncScroll ? "Unsync scrolling" : "Sync scrolling with editor"
            ).accessibilityValue(model.syncScroll ? "On" : "Off")
          }
          if !embeds.isEmpty {
            Button { showEmbeds = true } label: {
              Label("Embeds (\(embeds.count))", systemImage: "play.rectangle")
            }.buttonStyle(.plain).actionPointer().foregroundStyle(look.accent)
              .help("Preview X posts and YouTube videos")
              .sheet(isPresented: $showEmbeds) { EmbedViewer(items: embeds) }
          }
          Picker("Width", selection: $mobile) {
            Image(systemName: "desktopcomputer").tag(false)
            Image(systemName: "iphone").tag(true)
          }.labelsHidden().pickerStyle(.segmented).fixedSize()
          if !live && snapshot != nil { Button("Markdown") { showSite = false } }
          if supported {
            Button {
              build()
            } label: {
              if live {
                Image(systemName: "arrow.clockwise")
              } else {
                Text(snapshot == nil ? "Build website" : "Rebuild")
              }
            }.disabled(showing && queue.building).help(
              "Build from this draft using the local site template")
          }
        }.font(.system(size: 12)).padding(.horizontal, 12).frame(height: 42).background(look.rail)
        if showing && !queue.issue.isEmpty && (details || snapshot == nil) {
          ScrollView {
            Text(verbatim: queue.issue).font(.caption).textSelection(.enabled).padding(10)
          }.frame(maxHeight: 88)
        }
      }
      Group {
        if let snapshot {
          SitePage(snapshot: snapshot, model: model, prepared: prepared)
        } else if live && supported && queue.issue.isEmpty {
          VStack(spacing: 10) {
            Bookplate(color: look.accent)
            Text("Building \(site.name)…").foregroundStyle(look.subtle)
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
          let draft = live ? fallback ?? post : post
          Preview(site: site, post: draft, model: model).id(draft.path)
        }
      }.frame(maxWidth: mobile ? 390 : .infinity).frame(maxWidth: .infinity)
    }.onAppear { if live && supported { prepared.request(site, post) } }
      .onChange(of: post.text) {
        if live && supported {
          prepared.request(site, post, delay: .milliseconds(360))
        } else {
          showSite = false
        }
      }
      .task(id: post.body) {
        do { try await Task.sleep(for: .milliseconds(250)) } catch { return }
        let found = PreviewEmbed.find(post.body)
        if embeds != found { embeds = found }
      }
      .task(id: post.text) {
        guard live && !supported else { return }
        if fallback != nil { do { try await Task.sleep(for: .milliseconds(150)) } catch { return } }
        fallback = post
      }
  }
  func build() {
    details = false
    let force = showing && !queue.building
    showSite = true
    prepared.request(site, post, force: force)
  }
}
