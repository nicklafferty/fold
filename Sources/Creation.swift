import SwiftUI

extension Site {
  var growth: Bool { slug.lowercased() == Site.all[1].slug.lowercased() }
  var personal: Bool { slug.lowercased() == Site.all[0].slug.lowercased() }
  var destinations: [String] {
    (folders ?? [root + "blog/"]).sorted { a, b in
      let x = a.hasSuffix("blog/")
      let y = b.hasSuffix("blog/")
      return x == y ? a < b : x
    }
  }
}
enum FormatKind: String, CaseIterable {
  case essay = "Essay"
  case guide = "How-to"
  case study = "Study"
  case review = "Review"
  case recap = "Recap"
  var sections: [String] {
    switch self {
    case .essay: return ["What changed", "What I learned"]
    case .guide: return ["What you’ll need", "Step 1", "How to check your work"]
    case .study: return ["What I tested", "Method", "Results", "Limitations"]
    case .review: return ["How I used it", "What worked", "Tradeoffs", "Who it’s for"]
    case .recap: return ["What happened", "Highlights", "What’s next"]
    }
  }
}
struct PostSeed {
  var title = "", summary = "", slug = "", author = "nick", kind = FormatKind.essay
  static func slugify(_ input: String) -> String {
    input.folding(
      options: [.diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX")
    ).lowercased().replacingOccurrences(of: "['’]", with: "", options: .regularExpression).split {
      !$0.isASCII || (!$0.isLetter && !$0.isNumber)
    }.joined(separator: "-")
  }
  func make(_ site: Site, _ folder: String, toml: Bool, outline: Bool, example: Post? = nil) -> Post {
    func quoted(_ text: String) -> String {
      String(decoding: try! JSONEncoder().encode(text), as: UTF8.self).replacingOccurrences(
        of: "\\/", with: "/")
    }
    let date = DateFormatter()
    date.locale = Locale(identifier: "en_US_POSIX")
    date.dateFormat = "yyyy-MM-dd"
    let today = date.string(from: Date())
    let t = quoted(title.trimmingCharacters(in: .whitespacesAndNewlines))
    let d = quoted(
      summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? title : summary)
    let header: String
    if site.growth {
      header = """
        ---
        title: \(t)
        description: \(d)
        publishDate: \(today)
        updatedDate: \(today)
        authors: [\(author)]
        featured: false
        category: \(quoted(kind.rawValue))
        ---
        """
    } else if site.offline {
      header = "# " + title
    } else if toml {
      header = """
        +++
        title = \(t)
        description = \(d)
        date = "\(today)"
        lastmod = "\(today)"
        tags = []
        showtoc = true
        draft = false
        +++
        """
    } else {
      header = "---\ntitle: \(t)\ndescription: \(d)\ndate: \(today)\n---"
    }
    let ext = (example?.path as NSString?)?.pathExtension.lowercased() ?? "md"
    let suffix = ["markdown", "mdx"].contains(ext) ? ext : "md"
    let dated = folder.lowercased().hasSuffix("_posts/")
    let entry = ((example?.path ?? "") as NSString).lastPathComponent
    let bundle = ["index." + ext, "page." + ext, "+page." + ext].contains(entry)
      && example?.path != folder + entry
    let path = folder + (dated ? today + "-" : "") + slug + (bundle && !dated ? "/" + entry : "." + suffix)
    return Post(
      path,
      header + "\n"
        + (outline ? "\n\n" + kind.sections.map { "## " + $0 + "\n" }.joined(separator: "\n") : ""))
  }
}
extension Model {
  func restoreOrDelete() {
    guard let p = selected else { return }
    guard p.localOnly else {
      replace(with: p.text)
      return
    }
    do {
      pending?.cancel()
      try FileManager.default.removeItem(
        at: store.root.appendingPathComponent(site.folder + "/" + p.path + ".json"))
      threads.removeValue(forKey: site.name + "/" + p.path)?.stop()
      selected = nil
      posts.removeAll { $0.path == p.path }
      pendingReviews[site]?.removeValue(forKey: p.path)
      dirty.remove(p.path)
      unpushed[site]?.remove(p.path)
      status = ""
      if let next = filtered.first ?? posts.first { open(next) }
    } catch { self.error = error.localizedDescription }
  }
  func beginPost(_ post: Post, request: String?) throws {
    guard save(true) else { throw Failure("Save your current changes first.") }
    guard Post.safeNewPath(post.path), site.contains(post.path),
      !posts.contains(where: { $0.path.caseInsensitiveCompare(post.path) == .orderedSame }),
      try store.draft(site, post.path) == nil
    else { throw Failure("That path already has a post or draft. Pick another slug.") }
    let d = Draft(base: "", text: post.text, isNew: true)
    try store.save(d, site.folder + "/" + post.path + ".json")
    let row = Post.placeholder(post.path, d)
    posts.insert(row, at: 0)
    dirty.insert(row.path)
    unpushed[site, default: []].insert(row.path)
    query = ""
    open(row)
    assistant = request != nil
    if let request {
      chat.request = request
      chat.forcedTask = .voice
      chat.rewrite = true
      chat.focus = UUID()
    }
    creating = false
  }
}
struct NewPost: View {
  @ObservedObject var m: Model
  let look: Look
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var seed = PostSeed()
  @State private var location: String?
  @State private var custom = false
  @State private var start = 1
  @State private var failure = ""
  @FocusState private var focused: Bool
  #if VISUAL_TESTS
    static func fixture(_ model: Model, _ value: PostSeed, _ choice: Int) -> Self {
      var result = Self(m: model, look: .midnight)
      result._seed = State(initialValue: value)
      result._start = State(initialValue: choice)
      return result
    }
  #endif
  var folder: String { location ?? m.site.destinations.first ?? "" }
  var post: Post {
    let example = m.posts.first { Site.contentGroup($0.path) == folder && !$0.localOnly }
    return seed.make(
      m.site, folder,
      toml: m.site.personal
        || (!m.site.growth
          && example?.meta.hasPrefix("+++") == true),
      outline: start != 0, example: example)
  }
  var problem: String? {
    if seed.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      return "You can change the title later in Source."
    }
    if seed.slug.isEmpty || seed.slug != PostSeed.slugify(seed.slug) || seed.slug.count > 180 {
      return "Use lowercase letters, numbers and hyphens for the slug."
    }
    if m.site.growth
      && seed.slug.range(
        of:
          #"(?:19|20)\d{2}|(?:^|-)\d{4}(?:-|$)|\d{4}-\d{2}|(?:^|-)\d{8}(?:-|$)|(?:^|-)\d{1,2}-\d{1,2}-\d{2,4}(?:-|$)"#,
        options: .regularExpression) != nil
    {
      return "Growth Circuit slugs can’t include dates or years."
    }
    let path = post.path
    if m.posts.contains(where: { $0.path.caseInsensitiveCompare(path) == .orderedSame }) {
      return "That file already exists. Choose another slug."
    }
    return nil
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      HStack {
        Bookplate(color: look.accent)
        Text(m.site.name).foregroundStyle(look.subtle)
        Spacer()
        Text("New post").bold()
      }
      TextField("Give it a working title", text: $seed.title).textFieldStyle(.plain).font(
        .system(size: 25, weight: .semibold)
      ).focused($focused).onChange(of: seed.title) {
        if !custom { seed.slug = PostSeed.slugify(seed.title) }
      }
      TextField(
        "What’s the main point? This becomes your description.", text: $seed.summary,
        axis: .vertical
      ).lineLimit(2...3).textFieldStyle(.plain).font(.system(size: 15))
      Divider()
      Picker("Content type", selection: $seed.kind) {
        ForEach(FormatKind.allCases, id: \.self) { Text($0.rawValue) }
      }.pickerStyle(.segmented).frame(maxWidth: .infinity, alignment: .leading)
      Picker("Start with", selection: $start) {
        Text("Blank page").tag(0)
        Text("Outline").tag(1)
        Text("AI draft").tag(2)
      }.pickerStyle(.segmented).frame(maxWidth: .infinity, alignment: .leading)
      if start != 0 {
        VStack(alignment: .leading, spacing: 7) {
          ForEach(seed.kind.sections, id: \.self) { section in
            HStack {
              Text("##").foregroundStyle(look.accent)
              Text(section)
            }
          }
        }.font(.system(size: 13, weight: .medium)).frame(maxWidth: .infinity, alignment: .leading)
          .padding(14).background(look.rail, in: RoundedRectangle(cornerRadius: 9))
      }
      if m.site.growth {
        Picker("Byline", selection: $seed.author) {
          Text("Nick Lafferty").tag("nick")
          Text("Lucy Hoyle").tag("lucy")
          Text("Nick & Lucy").tag("nick, lucy")
        }.fixedSize()
      }
      HStack(spacing: 3) {
        if m.site.destinations.count > 1 {
          Picker("Folder", selection: Binding(get: { folder }, set: { location = $0 })) {
            ForEach(m.site.destinations, id: \.self) { Text($0.isEmpty ? "Root" : $0) }
          }.labelsHidden().fixedSize()
        } else {
          Text(folder)
        }
        if folder.lowercased().hasSuffix("_posts/") { Text(post.date + "-") }
        TextField(
          "post-slug",
          text: Binding(
            get: { seed.slug },
            set: {
              custom = true
              seed.slug = $0
            })
        ).textFieldStyle(.plain).foregroundStyle(look.text)
        Text(String(post.path.dropFirst(folder.count + seed.slug.count + (folder.lowercased().hasSuffix("_posts/") ? 11 : 0))))
        Button {
          custom = false
          seed.slug = PostSeed.slugify(seed.title)
        } label: {
          Image(systemName: "arrow.counterclockwise")
        }.buttonStyle(.plain).help("Reset slug from title")
      }.font(.system(size: 12, design: .monospaced)).foregroundStyle(look.subtle)
      DisclosureGroup("Front matter") {
        ScrollView {
          Text(verbatim: post.meta).font(.system(size: 11, design: .monospaced)).textSelection(
            .enabled
          ).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
        }.frame(height: 110)
      }
      Divider()
      HStack {
        Text(
          failure.isEmpty
            ? problem
              ?? (start == 2
                ? "Review the prompt in chat before sending."
                : m.site.offline ? "Saved on this Mac." : "Saved locally until you push for review.") : failure
        ).font(.caption).foregroundStyle(failure.isEmpty ? look.subtle : .red)
        Spacer()
        Button("Cancel") { m.creating = false }.keyboardShortcut(.cancelAction)
        Button(start == 2 ? "Prepare prompt" : "Create post") {
          do {
            try m.beginPost(
              post,
              request: start == 2
                ? "Write a first draft of this \(seed.kind.rawValue.lowercased()) in my voice. \(seed.summary) Use the outline as a starting point. Start with prose, use H2 sections, and leave placeholders for missing facts or personal stories. Omit the title and front matter."
                : nil)
          } catch { failure = error.localizedDescription }
        }.buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction).disabled(problem != nil)
      }
    }.animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: seed.kind).animation(
      reduceMotion ? nil : .easeOut(duration: 0.16), value: start
    ).padding(26).frame(width: 570).background(look.canvas).foregroundStyle(look.text).tint(
      look.accent
    ).onAppear { focused = true }.onChange(of: seed.slug) { failure = "" }
  }
}
