import SwiftUI

struct TopicIndex {
  var incoming: [String: Set<String>] = [:]
  var posts: [Post] = []
  var topics = [String: String]()
  var isolated: [Post] { posts.filter { incoming[$0.path] == nil } }
  func suggestions(_ target: Post) -> [Post] {
    func tokens(_ p: Post) -> Set<String> {
      Set(
        p.title.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter {
          $0.count > 2
            && ![
              "the", "you", "your", "and", "how", "for", "why", "with", "from", "what", "this",
              "that", "are", "can",
            ].contains($0)
        })
    }
    let terms = tokens(target)
    var results = [(Post, Int)]()
    for p in posts where p.path != target.path && links[p.path]?.contains(target.path) != true {
      let same = topics[p.path] == topics[target.path] && topics[p.path] != "Other"
      let score =
        tokens(p).intersection(terms).count * 3 + (same ? 2 : 0)
        + (links[target.path]?.contains(p.path) == true ? 4 : 0)
      if score > 0 { results.append((p, score)) }
    }
    return results.sorted { $0.1 == $1.1 ? $0.0.path < $1.0.path : $0.1 > $1.1 }.prefix(3).map {
      $0.0
    }
  }
  var groups: [String: [Post]] = [:]
  var names: [String] = []
  var edges: [String: Set<String>] = [:]
  var links: [String: Set<String>] = [:]
  static func topic(_ p: Post, generic: Bool = false) -> String {
    for line in p.meta.components(separatedBy: .newlines) {
      let lower = line.lowercased()
      if lower.hasPrefix("category:") {
        return String(line.dropFirst(9)).trimmingCharacters(
          in: .whitespaces.union(CharacterSet(charactersIn: "\"'")))
      }
      guard lower.hasPrefix("tags") else { continue }
      if generic,
        let value = lower.dropFirst(4).split(whereSeparator: { " =:[],\"\'".contains($0) }).first
      {
        return String(value)
      }
      let tags = Set(lower.components(separatedBy: CharacterSet.alphanumerics.inverted))
      for (tag, name) in [
        ("evals", "AI evals"), ("aeo", "AI search"), ("seo", "AI search"), ("notion", "Notion"),
        ("ai", "AI tools"), ("marketing", "Marketing"), ("writing", "Writing"), ("life", "Life"),
        ("work", "Work"), ("email", "Email"), ("apps", "Tools"), ("tools", "Tools"),
      ] where tags.contains(tag) { return name }
    }
    return "Other"
  }
  init(_ posts: [Post], _ site: Site) {
    let blog = posts.filter {
      site.isArticle($0.path) && !$0.path.hasSuffix("/_index.md")
    }
    var bySlug: [String: Post] = [:]
    var ambiguous = Set<String>()
    func register(_ name: String, _ post: Post) {
      let value = name.lowercased()
      if let old = bySlug[value], old.path != post.path { ambiguous.insert(value) }
      bySlug[value] = post
    }
    for p in blog {
      register(p.path, p)
      groups[Self.topic(p, generic: !site.legacy), default: []].append(p)
      let file = (p.path as NSString).deletingPathExtension
      let slug = file.hasSuffix("/index") ? String(file.dropLast(6)) : file
      register(slug, p)
      register((slug as NSString).lastPathComponent, p)
      register(String(slug.dropFirst(site.root.count)), p)
      if let line = p.meta.components(separatedBy: .newlines).first(where: {
        $0.lowercased().hasPrefix("slug ") || $0.hasPrefix("slug:")
      }) {
        let s = line.dropFirst(4).trimmingCharacters(in: CharacterSet(charactersIn: " =:\"'\t/"))
        register(s, p)
      }
    }
    for key in ambiguous { bySlug[key] = nil }
    names = groups.keys.sorted { a, b in
      groups[a]!.count == groups[b]!.count ? a < b : groups[a]!.count > groups[b]!.count
    }
    if names.count > 9 {
      let keep = Array(names.filter { $0 != "Other" }.prefix(8))
      for name in names where !keep.contains(name) && name != "Other" {
        let removed = groups.removeValue(forKey: name) ?? []
        groups["Other", default: []] += removed
      }
      names = keep + ["Other"]
    }
    let membership = Dictionary(
      uniqueKeysWithValues: groups.flatMap { name, list in list.map { ($0.path, name) } })
    self.posts = blog
    topics = membership
    let regex = try! NSRegularExpression(
      pattern:
        #"(?i)(?:\]\(\s*|href=["'])(?:https?://(?:www\.)?([^/]+))?((?!https?:|//|mailto:)[^\s)"'?#]+)"#
    )
    for p in blog {
      let body = p.body as NSString
      for match in regex.matches(in: p.body, range: NSRange(location: 0, length: body.length)) {
        if match.range(at: 1).location != NSNotFound {
          let host = body.substring(with: match.range(at: 1)).lowercased()
          if !site.legacy
            || host != (site.slug == Site.all[0].slug ? "nicklafferty.com" : "growthcircuit.club")
          {
            continue
          }
        }
        if match.range.location > 0 && body.character(at: match.range.location - 1) == 33 {
          continue
        }
        let raw = body.substring(with: match.range(at: 2))
        let slug = raw.trimmingCharacters(
          in: CharacterSet(charactersIn: "/")
        ).lowercased()
        let key = slug.removingPercentEncoding ?? slug
        let relative = ((p.path as NSString).deletingLastPathComponent as NSString)
          .appendingPathComponent(key)
        let local =
          raw.hasPrefix("/")
          ? nil : bySlug[("/" + relative as NSString).standardizingPath.dropFirst().description]
        let leaf = (key as NSString).lastPathComponent
        guard
          let dest = local ?? bySlug[key] ?? bySlug[leaf]
            ?? bySlug[(leaf as NSString).deletingPathExtension],
          dest.path != p.path,
          let a = membership[p.path], let b = membership[dest.path]
        else { continue }
        incoming[dest.path, default: []].insert(p.path)
        links[p.path, default: []].insert(dest.path)
        if a != b {
          edges[[a, b].sorted().joined(separator: "|"), default: []].insert(
            p.path + ">" + dest.path)
        }
      }
    }
  }
}

struct SkylineBlock {
  let post: Post
  let top, left, right: Path
  let gap: Bool
  func contains(_ point: CGPoint) -> Bool {
    top.contains(point) || left.contains(point) || right.contains(point)
  }
  static func layout(_ posts: [Post], _ index: TopicIndex, _ size: CGSize) -> [Self] {
    guard !posts.isEmpty else { return [] }
    let cols = Int(ceil(sqrt(Double(posts.count))))
    let rows = (posts.count + cols - 1) / cols
    let step = min(
      15, size.width * 0.91 / Double(cols + rows), size.height / (Double(cols + rows) * 0.5 + 5.8))
    let slots = (0..<posts.count).sorted { a, b in
      let l = a % cols + a / cols
      let r = b % cols + b / cols
      return l == r ? a < b : l < r
    }
    let ordered = posts.sorted {
      (index.incoming[$0.path]?.count ?? 0) > (index.incoming[$1.path]?.count ?? 0)
    }
    return zip(slots, ordered).map { j, p in
      let u = Double(j % cols) - Double(cols - 1) / 2
      let v = Double(j / cols) - Double(rows - 1) / 2
      let x = size.width / 2 + (u - v) * step
      let y = size.height * 0.65 + (u + v) * step * 0.5
      let n = index.incoming[p.path]?.count ?? 0
      let h = step * (n == 0 ? 0.43 : min(5.0, 1 + sqrt(Double(n)) * 0.86))
      let w = step * 0.94
      let d = w / 2
      func face(_ points: [(Double, Double)]) -> Path {
        var path = Path()
        path.addLines(points.map { CGPoint(x: x + $0.0, y: y + $0.1) })
        path.closeSubpath()
        return path
      }
      return Self(
        post: p, top: face([(-w, -h), (0, -h - d), (w, -h), (0, d - h)]),
        left: face([(-w, -h), (0, d - h), (0, d), (-w, 0)]),
        right: face([(0, d - h), (w, -h), (w, 0), (0, d)]), gap: n == 0)
    }
  }
}

private struct District: View {
  let index: TopicIndex
  let name: String
  let look: Look
  let selected: String
  @Binding var hover: Post?
  let choose: (Post) -> Void
  var body: some View {
    let posts = index.groups[name] ?? []
    let gaps = posts.filter { index.incoming[$0.id] == nil }.count
    VStack(spacing: 1) {
      GeometryReader { geo in
        let blocks = SkylineBlock.layout(posts, index, geo.size)
        Canvas { ctx, _ in
          for b in blocks {
            let active = selected == b.post.id
            let top = Color(red: 1, green: 0.72, blue: 0.51)
            let teal = Color(red: 0.55, green: 0.86, blue: 0.83)
            ctx.fill(
              b.left,
              with: .color(
                b.gap
                  ? Color(red: 0.8, green: 0.45, blue: 0.29)
                  : Color(red: 0.33, green: 0.62, blue: 0.67)))
            ctx.fill(
              b.right,
              with: .color(
                b.gap
                  ? Color(red: 0.64, green: 0.31, blue: 0.23)
                  : Color(red: 0.20, green: 0.39, blue: 0.49)))
            ctx.fill(b.top, with: .color(active ? .white : b.gap ? top : teal))
            if active { ctx.stroke(b.top, with: .color(look.text), lineWidth: 2) }
          }
        }.contentShape(Rectangle()).onContinuousHover { phase in
          if case .active(let point) = phase {
            if let b = blocks.last(where: { $0.contains(point) }), b.post.id != hover?.id {
              hover = b.post
            }
          }
        }.onTapGesture { point in
          if let b = blocks.last(where: { $0.contains(point) }) { choose(b.post) }
        }
      }
      HStack(spacing: 7) {
        Menu {
          ForEach(posts) { p in
            Button(p.title + " · " + String(index.incoming[p.path]?.count ?? 0) + " in") {
              choose(p)
            }
          }
        } label: {
          Text(name).lineLimit(1).fontWeight(.semibold)
        }.menuStyle(.borderlessButton).fixedSize().help("Choose any post in " + name)
        Text(gaps == 1 ? "1 gap" : "\(gaps) gaps").font(.caption).foregroundStyle(
          look.tone(0xa44020, 0xa44020, 0xffb381))
      }
    }.padding(.bottom, 10)
  }
}

extension TopicIndex {
  func queue(_ target: Post, topic: String?) -> [Post] {
    let list = incoming[target.id] == nil ? isolated : posts.filter { incoming[$0.id] != nil }
    return list.filter { topic == nil || topics[$0.id] == topic }
  }
}
struct Topics: View {
  @ObservedObject var m: Model
  let look: Look
  @State var index = TopicIndex([], .empty)
  @State var hover: Post?
  @State var pinned: Post?
  @State var topic: String?
  @State var loaded = false
  @State var review: LinkPlan?
  @State var lastApplied: Post?
  @State var refresh = UUID()
  func openOriginal(_ path: String) {
    if let post = m.posts.first(where: { $0.path == path }) { m.open(post) }
  }
  func propose(_ source: Post, _ target: Post) {
    do {
      let a = try m.linkDraft(source.path)
      let b = try m.linkDraft(target.path)
      review = LinkPlan(
        site: m.site, source: Post(source.path, a.text), target: Post(target.path, b.text))
    } catch { m.error = error.localizedDescription }
  }
  var amber: Color { look.tone(0x993920, 0x993920, 0xffb381) }
  var teal: Color { look.tone(0x006864, 0x006864, 0x90e1d9) }
  var body: some View {
    Group {
      if !loaded {
        ProgressView()
      } else if let path = m.linkTarget, let post = index.posts.first(where: { $0.id == path }) {
        paths(post)
      } else if let post = hover ?? pinned ?? index.isolated.first ?? index.posts.first {
        skyline(post)
      } else {
        Text("No posts in these folders.")
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.canvas).buttonStyle(.plain)
      .sheet(item: $review) { plan in
        LinkReview(m: m, plan: plan, look: look) { source in
          lastApplied = source
          refresh = UUID()
        }
      }
      .id(m.site)
      .task(id: refresh) {
        let list = m.posts
        let site = m.site
        let store = m.store
        let dirty = m.dirty
        let built = await Task.detached {
          let effective = list.map { p -> Post in
            guard dirty.contains(p.id), let d = try? store.draft(site, p.id), d.base == p.text
            else { return p }
            return Post(p.path, d.text)
          }
          return TopicIndex(effective, site)
        }.value
        guard !Task.isCancelled else { return }
        index = built
        loaded = true
      }
  }
  func select(_ post: Post) {
    lastApplied = nil
    pinned = post
    hover = nil
    m.linkTarget = post.id
  }
  func controls(_ list: [Post], _ p: Post, open: Bool) -> some View {
    HStack(spacing: 6) {
      ForEach([-1, 1], id: \.self) { delta in
        Button {
          guard let pos = list.firstIndex(where: { $0.id == p.id }) else { return }
          let q = list[(pos + delta + list.count) % list.count]
          if open {
            select(q)
          } else {
            pinned = q
            hover = nil
          }
        } label: {
          Image(systemName: delta < 0 ? "chevron.left" : "chevron.right").frame(
            width: 34, height: 30
          ).contentShape(Rectangle()).overlay(
            RoundedRectangle(cornerRadius: 7).stroke(look.text.opacity(0.17)))
        }.help(delta < 0 ? "Previous post" : "Next post").disabled(list.count < 2)
      }
    }
  }
  func skyline(_ post: Post) -> some View {
    HStack(spacing: 0) {
      VStack(spacing: 10) {
        HStack {
          VStack(alignment: .leading, spacing: 6) {
            Text("Topic skyline").font(.custom("InterVariable", size: 26).weight(.semibold))
            Text("Each building is a post. Height reflects incoming links.").foregroundStyle(
              look.subtle)
          }
          Spacer()
          HStack(spacing: 7) {
            RoundedRectangle(cornerRadius: 2).fill(amber).frame(width: 11, height: 11)
            Text("No incoming")
            RoundedRectangle(cornerRadius: 2).fill(teal).frame(width: 11, height: 11).padding(
              .leading, 6)
            Text("Linked")
          }.font(.caption)
        }
        GeometryReader { geo in
          let cols = min(3, index.names.count)
          let rows = (index.names.count + cols - 1) / cols
          ZStack {
            Canvas { ctx, size in
              var path = Path()
              for x in stride(from: -size.height * 2, through: size.width + size.height * 2, by: 24)
              {
                for side in [-2.0, 2.0] {
                  path.move(to: CGPoint(x: x, y: 0))
                  path.addLine(to: CGPoint(x: x + size.height * side, y: size.height))
                }
              }
              ctx.stroke(path, with: .color(look.text.opacity(0.043)), lineWidth: 0.7)
            }
            ForEach(Array(index.names.enumerated()), id: \.element) { i, name in
              let w = geo.size.width / Double(cols)
              let h = geo.size.height / Double(rows)
              District(index: index, name: name, look: look, selected: post.id, hover: $hover) {
                p in
                topic = nil
                select(p)
              }
              .frame(width: w, height: h).position(
                x: w * (Double(i % cols) + 0.5), y: h * (Double(i / cols) + 0.5))
            }
          }
        }
        Text(
          "\(index.isolated.count) of \(index.posts.count) posts have no detected incoming links. Select a building to see link paths."
        ).font(.caption).foregroundStyle(look.subtle).frame(
          maxWidth: .infinity, alignment: .leading)
      }.padding(24)
      Divider()
      VStack(alignment: .leading, spacing: 18) {
        HStack {
          Text(index.topics[post.id] ?? "").foregroundStyle(teal)
          Spacer()
          controls(index.queue(post, topic: nil), post, open: false)
        }
        Button {
          topic = nil
          select(post)
        } label: {
          Text(post.title).font(.system(size: 20, weight: .semibold)).lineSpacing(3)
            .multilineTextAlignment(.leading).lineLimit(4)
        }
        counts(post)
        Button {
          topic = nil
          select(post)
        } label: {
          Label("View link paths", systemImage: "arrow.triangle.branch").foregroundStyle(teal)
        }
        Divider()
        Text("Consider linking from").font(.headline)
        ScrollView {
          VStack(alignment: .leading, spacing: 12) {
            let sources = index.suggestions(post)
            if sources.isEmpty { Text("No related sources found.").foregroundStyle(look.subtle) }
            ForEach(sources) { source in
              Button {
                topic = nil
                select(source)
              } label: {
                sourceLabel(source)
              }
              Divider()
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }.padding(24).frame(width: 333).background(look.rail)
    }
  }
  func counts(_ p: Post) -> some View {
    HStack(spacing: 12) {
      Text("\(index.incoming[p.id]?.count ?? 0) incoming").foregroundStyle(
        index.incoming[p.id] == nil ? amber : look.subtle)
      Text("·")
      Text("\(index.links[p.id]?.count ?? 0) outgoing")
    }.foregroundStyle(look.subtle)
  }
  func sourceLabel(_ p: Post) -> some View {
    HStack {
      VStack(alignment: .leading, spacing: 6) {
        Text((index.topics[p.id] ?? "") + "   ·   \(index.incoming[p.id]?.count ?? 0) incoming")
          .font(.caption).foregroundStyle(look.subtle)
        Text(p.title).font(.system(size: 14, weight: .medium)).lineLimit(3).multilineTextAlignment(
          .leading)
      }
      Spacer()
      Image(systemName: "arrow.up.right").foregroundStyle(look.accent)
    }.contentShape(Rectangle()).help(p.title)
  }
  func paths(_ p: Post) -> some View {
    let pool = index.queue(p, topic: nil)
    let list = index.queue(p, topic: topic)
    let pos = list.firstIndex { $0.id == p.id } ?? 0
    let sources = index.suggestions(p)
    let next = Array((list.dropFirst(pos + 1) + list.prefix(pos)).prefix(3))
    return VStack(alignment: .leading, spacing: 17) {
      HStack {
        Button {
          hover = nil
          m.linkTarget = nil
          topic = nil
        } label: {
          Label("Skyline", systemImage: "chevron.left")
        }.foregroundStyle(look.accent).keyboardShortcut(.cancelAction)
        Spacer()
        Menu {
          Button("All topics") { topic = nil }
          ForEach(index.names, id: \.self) { name in
            if let first = pool.first(where: { index.topics[$0.id] == name }) {
              Button(name) {
                topic = name
                select(first)
              }
            }
          }
        } label: { Text(topic ?? "All topics") }.foldMenu()
        controls(list, p, open: true)
      }
      Text("Link paths").font(.custom("InterVariable", size: 27).weight(.semibold))
      if let lastApplied {
        HStack {
          Label("Link saved locally", systemImage: "checkmark.circle.fill").foregroundStyle(teal)
          Button("Review source →") { openOriginal(lastApplied.path) }.foregroundStyle(look.accent)
          Text(lastApplied.title).lineLimit(1).foregroundStyle(look.subtle)
        }
      } else {
        Text("Select Suggest to preview an exact anchor. Click a source title to edit it yourself.")
          .foregroundStyle(look.subtle)
      }
      GeometryReader { geo in
        let w = geo.size.width
        let h = geo.size.height
        HStack(alignment: .top, spacing: 0) {
          VStack(alignment: .leading, spacing: 0) {
            Text("Suggested sources").font(.headline).frame(height: 32)
            if sources.isEmpty {
              Text("No related sources found.").foregroundStyle(look.subtle).padding(.vertical)
            }
            ForEach(sources) { source in
              HStack(spacing: 8) {
                Button {
                  openOriginal(source.id)
                } label: {
                  VStack(alignment: .leading, spacing: 4) {
                    Text(index.topics[source.id] ?? "").font(.caption).foregroundStyle(look.subtle)
                    Text(source.title).font(.system(size: 14, weight: .medium)).lineLimit(3)
                      .multilineTextAlignment(.leading)
                  }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.help(source.title)
                Button {
                  propose(source, p)
                } label: {
                  Text("Suggest").font(.system(size: 12, weight: .semibold)).padding(
                    .horizontal, 10
                  ).padding(.vertical, 7).foregroundStyle(look.accent).background(
                    look.accent.opacity(0.13), in: RoundedRectangle(cornerRadius: 7))
                }.help("Choose an anchor in " + source.title)
              }.frame(height: (h - 32) / 3).overlay(alignment: .top) { Divider() }
            }
          }.frame(width: w * 0.36, alignment: .leading)
          Canvas { ctx, size in
            for i in sources.indices {
              let y = (Double(i) + 0.5) * size.height / 3
              let t = size.height * 0.5 + (Double(i) - Double(sources.count - 1) / 2) * 25
              let end = size.width - 8
              var path = Path()
              path.move(to: CGPoint(x: 5, y: y))
              path.addCurve(
                to: CGPoint(x: end, y: t), control1: CGPoint(x: end * 0.53, y: y),
                control2: CGPoint(x: end * 0.56, y: t))
              ctx.stroke(path, with: .color(look.accent.opacity(0.8)), lineWidth: 2)
              ctx.fill(
                Path(ellipseIn: CGRect(x: 2, y: y - 3, width: 6, height: 6)),
                with: .color(look.accent))
              var arrow = Path()
              arrow.move(to: CGPoint(x: end - 7, y: t - 5))
              arrow.addLine(to: CGPoint(x: end + 2, y: t))
              arrow.addLine(to: CGPoint(x: end - 7, y: t + 5))
              ctx.fill(arrow, with: .color(look.accent))
            }
          }.padding(.top, 32).padding(.leading, 10).frame(width: w * 0.25)
          VStack(alignment: .leading, spacing: 0) {
            Text("Post to link to").font(.headline).frame(height: 32)
            VStack(alignment: .leading, spacing: 12) {
              HStack {
                Text(index.topics[p.id] ?? "").foregroundStyle(look.accent)
                Spacer()
                Text("\(pos+1) / \(list.count)").foregroundStyle(look.subtle)
              }
              Text(p.title).font(.custom("Georgia", size: h < 300 ? 22 : 28)).lineLimit(4)
                .minimumScaleFactor(0.68).help(p.title)
              counts(p)
              Spacer(minLength: 0)
              Button("Open post") { openOriginal(p.id) }.buttonStyle(.foldSecondary)
            }.padding(21).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
              .background(look.selection, in: RoundedRectangle(cornerRadius: 11)).overlay(
                alignment: .leading
              ) { Rectangle().fill(look.accent).frame(width: 3) }
          }.frame(width: w * 0.39)
        }
      }.frame(minHeight: 256)
      Divider()
      Text("Up next").font(.headline)
      HStack(alignment: .top, spacing: 24) {
        if next.isEmpty { Text("No other posts in this selection.").foregroundStyle(look.subtle) }
        ForEach(next) { q in
          Button {
            select(q)
          } label: {
            sourceLabel(q)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }
      }.frame(height: 74, alignment: .top)
    }.padding(.horizontal, 42).padding(.vertical, 20)
  }
}
