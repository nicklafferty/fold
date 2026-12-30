import SwiftUI

struct Shelf: Codable, Equatable {
  var pins: [String] = []
  var recent: [String] = []
  var tabs: [String]? // Older shelves only stored pins and recents.

  static func file(_ site: Site) -> String { "Shelves/" + site.folder + ".json" }
  static func read(_ store: Store, _ site: Site) throws -> Shelf {
    let url = store.root.appendingPathComponent(file(site))
    guard FileManager.default.fileExists(atPath: url.path) else { return Shelf() }
    return try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
  }
  func opening(_ path: String) -> Shelf {
    Shelf(pins: pins, recent: [path] + recent.filter { $0 != path }.prefix(30), tabs: tabs)
  }
  func toggling(_ path: String) -> Shelf {
    Shelf(pins: pins.contains(path) ? pins.filter { $0 != path } : [path] + pins, recent: recent, tabs: tabs)
  }
}

enum LibraryMode: String, CaseIterable {
  case working = "Working Set", topics = "Topic Folders", dates = "Chronological"
}

struct LibraryItem: Identifiable {
  let path, title, date, displayDate, topic: String
  var id: String { path }
  init(_ p: Post, _ site: Site, topics: Bool = false) {
    path = p.path
    title = p.title
    date = p.date
    displayDate = p.displayDate
    topic = topics ? TopicIndex.topic(p, generic: !site.legacy) : ""
  }
  func matches(_ words: [Substring]) -> Bool {
    words.allSatisfy { title.localizedCaseInsensitiveContains(String($0)) || path.localizedCaseInsensitiveContains(String($0)) }
  }
  var month: String {
    let parts = date.split(separator: "-")
    guard parts.count == 3, let n = Int(parts[1]), (1...12).contains(n) else { return "Undated" }
    return Calendar.current.monthSymbols[n-1] + " " + parts[0]
  }
}

struct LibraryGroup: Identifiable {
  let title, icon: String
  let rows: [LibraryItem]
  var id: String { title }
  static func make(_ mode: LibraryMode, _ rows: [LibraryItem], _ shelf: Shelf, _ dirty: Set<String>) -> [Self] {
    switch mode {
    case .working:
      var remaining = Dictionary(uniqueKeysWithValues: rows.map { ($0.path, $0) })
      func take(_ paths: [String]) -> [LibraryItem] {
        paths.compactMap { remaining.removeValue(forKey: $0) }
      }
      let pins = take(shelf.pins)
      let drafts = take(rows.map(\.path).filter(dirty.contains))
      let recent = take(Array(shelf.recent.lazy.filter { remaining[$0] != nil }.prefix(6)))
      return [
        Self(title: "Drafts", icon: "circle.fill", rows: drafts),
        Self(title: "Pinned", icon: "pin", rows: pins),
        Self(title: "Recently opened", icon: "clock", rows: recent),
        Self(title: "Library", icon: "books.vertical", rows: rows.filter { remaining[$0.path] != nil })
      ].filter { !$0.rows.isEmpty || $0.icon == "pin" }
    case .topics:
      let groups = Dictionary(grouping: rows) { $0.topic.isEmpty ? "Other" : $0.topic }
      return groups.keys.sorted().map { Self(title: $0, icon: "folder", rows: groups[$0]!) }
    case .dates:
      let groups = Dictionary(grouping: rows.sorted { $0.date > $1.date }, by: \.month)
      return groups.map { Self(title: $0.key, icon: "calendar", rows: $0.value) }
        .sorted { $0.rows[0].date > $1.rows[0].date }
    }
  }
}

struct LibraryDivider: View {
  @Binding var width: Double
  let look: Look
  @State private var start: Double?
  @State private var hovering = false
  var body: some View {
    Divider().overlay {
      Rectangle().fill(hovering || start != nil ? look.accent : .clear)
        .frame(width: 2).frame(width: 9).contentShape(Rectangle())
        .onHover { inside in
          hovering = inside
          if inside { NSCursor.resizeLeftRight.set() } else { NSCursor.arrow.set() }
        }
        .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .global)
          .onChanged { value in
            if start == nil { start = width }
            width = min(420, max(220, (start ?? width) + value.translation.width))
          }.onEnded { _ in start = nil })
        .onTapGesture(count: 2) { width = 276 }
        .help("Drag to resize. Double-click to reset.")
    }.zIndex(1)
  }
}

// Identify this as a search control so macOS doesn't offer contact AutoFill
// when the library is the first view to load.
private struct LibrarySearch: NSViewRepresentable {
  let look: Look
  @Binding var query: String

  final class Coordinator: NSObject, NSSearchFieldDelegate {
    var query: Binding<String>
    init(_ query: Binding<String>) { self.query = query }
    func controlTextDidChange(_ notification: Notification) {
      if let field = notification.object as? NSSearchField { query.wrappedValue = field.stringValue }
    }
    func control(_ control: NSControl, textView: NSTextView, doCommandBy command: Selector) -> Bool {
      guard command == #selector(NSResponder.cancelOperation(_:)), !textView.hasMarkedText() else { return false }
      query.wrappedValue = ""
      return true
    }
  }
  func makeCoordinator() -> Coordinator { Coordinator($query) }
  func makeNSView(context: Context) -> NSSearchField {
    let field = NSSearchField()
    field.placeholderString = "Search all sites"
    field.setAccessibilityLabel("Search all sites")
    field.isBordered = false
    field.drawsBackground = false
    field.focusRingType = .none
    field.font = .systemFont(ofSize: 13)
    field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    let cell = field.cell as? NSSearchFieldCell
    cell?.searchButtonCell = nil
    cell?.cancelButtonCell = nil
    field.delegate = context.coordinator
    return field
  }
  func updateNSView(_ field: NSSearchField, context: Context) {
    context.coordinator.query = $query
    field.isEnabled = context.environment.isEnabled
    field.textColor = NSColor(look.text)
    if field.stringValue != query { field.stringValue = query }
  }
}

// Keep one site's results in memory. Unchanged String storage is shared with
// the library. Reopening the sidebar or saving a draft reuses prior summaries.
actor TellIndex {
  struct Summary: Equatable, Sendable {
    let count: Int
    let help: String
  }
  private var cache = [String: (body: String, summary: Summary)]()
  private var previousKept, previousCustom: Set<String>?

  func scan(posts: [Post], site: Site, store: Store, dirty: Set<String>, kept: Set<String>?, custom: Set<String>? = nil) throws -> [String: TellIndex.Summary] {
    if kept != previousKept || custom != previousCustom {
      cache.removeAll()
      previousKept = kept
      previousCustom = custom
    }
    let matcher = VoiceCleanup.customMatcher(custom)
    var summaries = [String: TellIndex.Summary]()
    for post in posts {
      try Task.checkCancellation()
      var body = post.body
      if dirty.contains(post.path), let draft = try? store.draft(site, post.path) {
        body = Post(post.path, draft.text).body
      }
      if cache[post.path]?.body.utf8.elementsEqual(body.utf8) != true {
        let hits = VoiceCleanup.filtered(VoiceCleanup.scan(body, custom: matcher), in: body, keeping: kept)
        cache[post.path] = (body, Self.summarize(hits, in: body))
      }
      summaries[post.path] = cache[post.path]?.summary
    }
    cache = cache.filter { summaries[$0.key] != nil }
    return summaries
  }

  // A count of phrases to review, never an authorship probability.
  static func fill(_ count: Int) -> Double { count < 2 ? 0 : min(1, Double(count) / 8) }

  private static func summarize(_ hits: [VoiceCleanup.Hit], in body: String) -> Summary {
    guard !hits.isEmpty else { return Summary(count: 0, help: "") }
    let text = body as NSString
    var frequencies = [String: Int]()
    var examples = [(key: String, phrase: String)]()
    for hit in hits {
      let phrase = text.substring(with: hit.range).trimmingCharacters(in: .whitespaces)
      let key = VoiceCleanup.phrase(phrase)
      if frequencies[key] == nil && examples.count < 8 {
        examples.append((key, phrase))
      }
      frequencies[key, default: 0] += 1
    }
    var lines = examples.map { key, phrase in
      let n = frequencies[key, default: 1]
      return "• “\(phrase)”" + (n > 1 ? " ×\(n)" : "")
    }
    let more = frequencies.count - lines.count
    if more > 0 { lines.append("+ \(more) more \(more == 1 ? "phrase" : "phrases")") }
    let help = """
      \(hits.count.formatted()) AI \(hits.count == 1 ? "tell" : "tells") in this post
      \(lines.joined(separator: "\n"))

      The tint starts at 2 matches and fills the row at 8.
      These phrases don’t tell you who wrote the post.
      Open the post and press ⌘K → Remove AI writing.
      """
    return Summary(count: hits.count, help: help)
  }
}

struct LibraryList: View, Equatable {
  let m: Model
  let look: Look
  // Capture values, not references, for the equality check. Streaming replies,
  // typing and highlight updates do not change the library.
  private struct Inputs: Equatable {
    let site: Site
    let sites: [Site]
    let version, background, saved: Int
    let style: HighlightStyle
    let selection: String?
    let names: [String: String]
    let query: String
    let blogs, allSites, busy: Bool
    let dirty: Set<String>
    let unpushed: [Site:Set<String>]
    let shelf: Shelf
  }
  private let inputs: Inputs
  init(m:Model, look:Look) {
    self.m = m
    self.look = look
    inputs = Inputs(site:m.site,sites:m.sites,version:m.libraryVersion,background:m.backgroundLibraryVersion,
      saved:m.savedDraftVersion,style:m.highlightStyle,
      selection:m.selected?.path,names:m.siteNames,query:m.query,blogs:m.blogs,allSites:m.allSites,busy:m.busy,
      dirty:m.dirty,unpushed:m.unpushed,shelf:m.shelf)
  }
  nonisolated static func == (lhs:Self,rhs:Self) -> Bool {
    lhs.m === rhs.m && lhs.look == rhs.look && lhs.inputs == rhs.inputs
  }
  @AppStorage("fold.library.mode") private var mode = LibraryMode.working
  @AppStorage("fold.library.scanTells") private var scanTells = true
  @State private var tellIndex = TellIndex()
  @State private var tellSummaries = [String: TellIndex.Summary]()
  @State private var ranked = false
  private struct ScanKey: Equatable {
    let site: Site
    let version, saved: Int
    let dirty: Set<String>
    let kept, custom: Set<String>?
    let enabled: Bool
  }
  private var scanKey: ScanKey {
    ScanKey(site: inputs.site, version: inputs.version, saved: inputs.saved, dirty: inputs.dirty,
      kept: inputs.style.keptPhrases, custom: inputs.style.customPhrases, enabled: scanTells && inputs.style.shows(.tells))
  }
  @State private var collapsed = Set<String>()
  @State private var groups: [LibraryGroup] = []
  @State private var local: [LibraryItem] = []
  @State private var others: [Site: [LibraryItem]] = [:]
  @State private var failures = Set<Site>()
  @State private var closedSites = Set<Site>()
  @State private var targeted = false
  @State private var topTarget = false
  @State private var token = UUID().uuidString
  private var words: [Substring] { m.query.split(whereSeparator: \.isWhitespace) }

  private func pin(_ values: [String], _ location: CGPoint) -> Bool {
    guard let value = values.first, value.hasPrefix(token) else { return false }
    let path = String(value.dropFirst(token.count))
    guard local.contains(where: { $0.path == path }) else { return false }
    if !m.shelf.pins.contains(path) { m.updateShelf(m.shelf.toggling(path)) }
    collapsed.remove("Pinned")
    return m.shelf.pins.contains(path)
  }
  private func rebuild() {
    local = m.posts.map { LibraryItem($0, m.site, topics: mode == .topics) }
    regroup()
  }
  private func regroup() {
    let rows = local.filter { !m.blogs || m.site.isArticle($0.path) || m.dirty.contains($0.path) }
    groups = LibraryGroup.make(mode, rows, m.shelf, m.dirty)
  }
  private func resetGroups() {
    rebuild()
    collapsed = []
    if mode == .topics {
      let active = groups.first { group in group.rows.contains { $0.path == m.selected?.path } }
      collapsed = Set(groups.dropFirst(active == nil ? 1 : 0).map(\.id))
      if let active { collapsed.remove(active.id) }
    }
  }

  private struct IndexKey: Equatable {
    let active: Site
    let sites: [Site]
    let version: Int
  }

  // Keep only labels and paths in memory for background repositories.
  private func indexOthers() async {
    others = others.filter { m.sites.contains($0.key) && $0.key != m.site }
    failures = []
    let store = m.store
    for site in m.sites where site != m.site {
      if Task.isCancelled { return }
      do {
        let posts = try await m.repositories.posts(site)
        let (rows, changes) = try await Task.detached(priority: .utility) {
          let drafts = try store.localPosts(site, excluding: Set(posts.map(\.path)))
          let list = drafts + posts
          return (list.map { LibraryItem($0, site) }, try store.libraryChanges(site, list))
        }.value
        guard !Task.isCancelled else { return }
        guard site != m.site else { continue }
        others[site] = rows
        m.unpushed[site] = changes.unpushed
        m.pendingReviews[site] = changes.reviews
      } catch {
        guard !Task.isCancelled else { return }
        failures.insert(site)
      }
    }
  }
  var body: some View {
    // Capture the result here so lazy rows refresh when the scan finishes.
    let summaries = tellSummaries
    return VStack(spacing: 8) {
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass").foregroundStyle(look.subtle)
        LibrarySearch(look: look, query: Binding(get:{ m.query },set:{ m.query = $0 }))
        if !m.query.isEmpty {
          Button { m.query = "" } label: { Image(systemName: "xmark.circle.fill") }
            .buttonStyle(.plain).accessibilityLabel("Clear search")
        }
      }.padding(.horizontal, 10).frame(height: 32)
        .background(look.canvas, in: RoundedRectangle(cornerRadius: 7)).padding(.horizontal, 14)
      if words.isEmpty && !m.allSites {
        HStack {
          Menu {
            Picker("View", selection: $mode) {
              ForEach(LibraryMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.inline)
            Divider()
            Toggle("Scan for AI tells", isOn: $scanTells)
            if scanKey.enabled {
              Toggle("Show only posts with AI tells", isOn: $ranked)
            }
          } label: {
            HStack(spacing: 5) {
              Text(ranked && scanKey.enabled ? "AI tells" : mode.rawValue).font(.system(size: 12, weight: .semibold))
              Image(systemName: "chevron.down").font(.system(size: 9, weight: .bold))
            }.foregroundStyle(look.accent)
          }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          Spacer()
          if m.site.folders == nil && m.site != .empty {
            Menu {
              Picker("Show", selection: Binding(get:{ m.blogs },set:{ m.blogs = $0 })) {
                Text("Blog").tag(true)
                Text("All content").tag(false)
              }.pickerStyle(.inline)
            } label: {
              Label(m.blogs ? "Blog" : "All content", systemImage: "line.3.horizontal.decrease")
                .font(.caption).foregroundStyle(look.subtle)
            }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          }
        }.padding(.horizontal, 17).frame(height: 24)
          .overlay {
            if topTarget {
              Label("Drop to pin", systemImage: "pin").foregroundStyle(look.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(look.selection, in: RoundedRectangle(cornerRadius: 6))
            }
          }.contentShape(Rectangle())
          .dropDestination(for: String.self, action: pin) { topTarget = $0 }
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 2) {
          if m.allSites || !words.isEmpty { results(summaries) }
          else if ranked && scanKey.enabled {
            let rows = local.filter { (summaries[$0.path]?.count ?? 0) > 0 && (!m.blogs || m.site.isArticle($0.path) || m.dirty.contains($0.path)) }
              .sorted { (summaries[$0.path]?.count ?? 0) > (summaries[$1.path]?.count ?? 0) }
            HStack {
              Text(summaries.isEmpty && !local.isEmpty ? "Scanning…" : "\(rows.count) posts with AI tells")
              Spacer()
              Button("Clear") { ranked = false }.buttonStyle(.plain).foregroundStyle(look.accent)
            }.font(.caption).padding(9)
            ForEach(rows) { row in item(row, m.site, summary: summaries[row.path], full: false) }
          }
          else if local.isEmpty && !m.busy { Text("No files").padding() }
          else {
            ForEach(groups) { group in
              if group.icon == "pin" {
                VStack(spacing: 2) {
                  heading(group)
                  if group.rows.isEmpty && !collapsed.contains(group.id) {
                    Text("Drag a post here to pin it").font(.caption)
                      .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 30).padding(.bottom, 8)
                  }
                }.contentShape(Rectangle())
                  .background(targeted ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 6))
                  .dropDestination(for: String.self, action: pin) { targeted = $0 }
              } else { heading(group) }
              if !collapsed.contains(group.id) {
                ForEach(group.rows) { row in
                  if group.icon == "pin" {
                    item(row, m.site, summary: summaries[row.path], full: true)
                      .dropDestination(for: String.self, action: pin) { targeted = $0 }
                  } else {
                    item(row, m.site, summary: summaries[row.path], full: group.icon == "circle.fill")
                  }
                }
              }
            }
          }
        }.padding(.horizontal, 8).padding(.bottom, 10).foregroundStyle(look.subtle)
      }.id(!words.isEmpty ? "search" : m.allSites ? "all-sites" : mode.rawValue + m.site.folder)
    }
    .onAppear { resetGroups() }
    .onChange(of: mode) { ranked = false; resetGroups() }
    .task(id: scanKey, priority: .utility) {
      let key = scanKey
      guard key.enabled else { tellSummaries = [:]; ranked = false; return }
      guard let summaries = try? await tellIndex.scan(posts: m.posts, site: key.site, store: m.store,
        dirty: key.dirty, kept: key.kept, custom: key.custom), !Task.isCancelled else { return }
      if summaries != tellSummaries { tellSummaries = summaries }
    }
    .onChange(of: m.site) { old, _ in
      tellSummaries = [:]
      others[old] = local
      token = UUID().uuidString
      resetGroups()
    }
    .onChange(of: m.libraryVersion) { rebuild() }
    .onChange(of: m.blogs) { regroup() }
    .onChange(of: m.dirty) { regroup() }
    .onChange(of: m.shelf) { regroup() }
    .task(id: IndexKey(active: m.site, sites: m.sites, version: m.backgroundLibraryVersion)) {
      await indexOthers()
    }
  }
  @ViewBuilder private func results(_ summaries: [String: TellIndex.Summary]) -> some View {
    let terms = words
    let sites = m.allSites ? m.sites : [m.site] + m.sites.filter { $0 != m.site }
    let matches = sites.map { site in
      let rows = site == m.site ? local : others[site] ?? []
      return terms.isEmpty ? rows : rows.filter { $0.matches(terms) }
    }
    ForEach(sites.indices, id: \.self) { i in
      let site = sites[i]
      if !matches[i].isEmpty {
        if terms.isEmpty {
          Button {
            if closedSites.contains(site) { closedSites.remove(site) } else { closedSites.insert(site) }
          } label: {
            HStack {
              Image(systemName: closedSites.contains(site) ? "chevron.right" : "chevron.down")
              Text(m.displayName(site)).lineLimit(1)
              Spacer()
              Text(String(matches[i].count)).monospacedDigit()
            }.font(.system(size: 12, weight: .semibold)).padding(9).contentShape(Rectangle())
          }.buttonStyle(.plain)
        } else { Text(m.displayName(site)).font(.caption.bold()).padding(9) }
        if !terms.isEmpty || !closedSites.contains(site) {
          ForEach(matches[i]) { row in item(row, site, summary: site == m.site ? summaries[row.path] : nil, full: !terms.isEmpty) }
        }
      } else if failures.contains(site) {
        Text("Couldn’t search " + m.displayName(site)).font(.caption).padding(9)
      } else if site != m.site && others[site] == nil {
        Text("Indexing " + m.displayName(site) + "…").font(.caption).padding(9)
      }
    }
    if matches.allSatisfy(\.isEmpty) && sites.count == others.count + failures.count + 1 {
      Text("No matching files").padding()
    }
  }
  private func heading(_ group: LibraryGroup) -> some View {
    let closed = collapsed.contains(group.id)
    return Button {
      if closed { collapsed.remove(group.id) } else { collapsed.insert(group.id) }
    } label: {
      HStack(spacing: 7) {
        Image(systemName: group.icon).frame(width: 14)
          .foregroundStyle(group.icon == "folder" ? look.accent : look.subtle)
        Text(group.title).lineLimit(1)
        Spacer()
        Text(String(group.rows.count)).font(.caption.monospacedDigit())
        Image(systemName: closed ? "chevron.right" : "chevron.down").font(.system(size: 9))
      }.font(.system(size: 12, weight: .semibold)).padding(.horizontal, 9).frame(height: 32)
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .accessibilityValue(closed ? "Collapsed" : "Expanded")
  }
  @ViewBuilder private func item(_ row: LibraryItem, _ site: Site, summary: TellIndex.Summary?, full: Bool) -> some View {
    let here = site == m.site
    let active = here && row.path == m.selected?.path
    let pinned = m.shelf.pins.contains(row.path)
    let count = summary?.count ?? 0
    let detail = summary?.help ?? ""
    let button = Button {
      if here, let p = m.posts.first(where: { $0.path == row.path }) {
        if !site.isArticle(row.path) { m.blogs = false }
        m.open(p, inNewTab: NSEvent.modifierFlags.contains(.command))
        m.query = ""
      } else if !here { m.load(site, path: row.path) }
    } label: {
      HStack(alignment: .firstTextBaseline, spacing: 7) {
        if !m.allSites && mode == .dates && words.isEmpty {
          Text(row.date.isEmpty ? "" : String(row.date.suffix(2))).font(.caption.monospacedDigit())
            .foregroundStyle(look.subtle).frame(width: 17)
        }
        Text(row.title).font(.custom("InterVariable", size: 13).weight(active ? .semibold : .regular))
          .foregroundStyle(look.text).lineLimit(full || active ? nil : 2)
          .lineSpacing(2).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        if count >= 2 || (ranked && count > 0) {
          Text(count.formatted()).font(.caption.monospacedDigit().weight(.medium))
            .foregroundStyle(look.subtle)
            .help(detail)
            .accessibilityLabel(count == 1 ? "1 AI tell" : "\(count.formatted()) AI tells")
            .accessibilityHint(detail)
        }
        if here ? m.dirty.contains(row.path) : m.unpushed[site]?.contains(row.path) == true {
          Circle().fill(.blue).frame(width: 6, height: 6).accessibilityLabel("Draft")
        }
      }.padding(.horizontal, 10).padding(.vertical, 8)
        .background(alignment: .leading) {
          if count >= 2 {
            GeometryReader { bounds in
              Color(nsColor: inputs.style.color(.tells)).opacity(0.19)
                .frame(width: bounds.size.width * TellIndex.fill(count))
            }.clipShape(RoundedRectangle(cornerRadius: 7)).allowsHitTesting(false)
          }
        }
        .background(active ? look.selection : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }.buttonStyle(.plain)
      .help([row.displayDate, row.title, row.path, detail].filter { !$0.isEmpty }.joined(separator: "\n"))
      .draggable(here ? token + row.path : row.path) { Text(row.title).padding(8) }
    if here {
      button.modifier(PinMenu(look:look, pinned:pinned, openTab: {
        guard site == m.site, !m.busy, let p = m.posts.first(where: { $0.path == row.path }) else { return }
        m.open(p, inNewTab: true)
        m.query = ""
      }) {
        m.updateShelf(m.shelf.toggling(row.path))
        if !pinned { collapsed.remove("Pinned") }
      })
    } else { button }
  }
}

extension Store {
  func libraryChanges(_ site: Site, _ posts: [Post], reconcile: Bool = false) throws
    -> (dirty: Set<String>, unpushed: Set<String>, reviews: [String: String]) {
    var reviews = [String: String]()
    var dirty = Set<String>(), local = Set<String>()
    for p in posts {
      guard var d = try draft(site, p.path) else { continue }
      if let sent = d.sent, let link = d.review {
        if !p.localOnly && sent.utf8.elementsEqual(p.text.utf8) {
          d.acceptPublished(p)
          if reconcile { try save(d, site.folder + "/" + p.path + ".json") }
        } else if d.text != p.text { reviews[p.path] = link }
      }
      guard d.text != p.text, d.text != d.base else { continue }
      dirty.insert(p.path)
      if d.sent != d.text { local.insert(p.path) }
    }
    return (dirty, local, reviews)
  }
}

struct SiteChoices: View {
  @ObservedObject var m: Model
  let choose: (Site?) -> Void
  @State private var editing: Site?
  @State private var name = ""
  @FocusState private var focused: Bool

  private func save(_ site: Site) {
    guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    m.renameSite(site, to: name)
    editing = nil
  }

  var body: some View {
    if m.sites.count > 1 {
      choice(nil, number: 0).padding(.trailing, 28)
      Divider()
    }
    ForEach(Array(m.sites.enumerated()), id: \.element) { index, site in
      if editing == site {
        VStack(alignment: .leading, spacing: 8) {
          Text(site.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
          TextField("Site name", text: $name).focused($focused)
            .onSubmit { save(site) }.onExitCommand { editing = nil }
            .onAppear { focused = true }
          HStack {
            Button("Reset") { m.renameSite(site, to: site.name); editing = nil }.buttonStyle(.foldSecondary)
            Spacer()
            Button("Cancel") { editing = nil }.buttonStyle(.foldSecondary)
            Button("Save") { save(site) }.buttonStyle(.foldPrimary)
              .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
          }
        }.padding(7)
      } else {
        HStack(spacing: 0) {
          choice(site, number: index + 1)
          Button {
            name = m.displayName(site)
            editing = site
          } label: {
            Image(systemName: "pencil").frame(width: 28, height: 28).contentShape(Rectangle())
          }.buttonStyle(.plain).actionPointer().foregroundStyle(.secondary)
            .help("Rename site").accessibilityLabel("Rename " + m.displayName(site))
        }
      }
    }
  }

  private func choice(_ site: Site?, number: Int) -> some View {
    let active = site.map { !m.allSites && $0 == m.site } ?? m.allSites
    let count = site.map { m.changeCount($0) } ?? m.sites.reduce(0) { $0 + m.changeCount($1) }
    return Button { choose(site) } label: {
      HStack(spacing: 8) {
        if let site { SiteBadge(site: site, model: m) }
        else { Image(systemName: "square.grid.2x2").frame(width: 17).accessibilityHidden(true) }
        Text(site.map { m.displayName($0) } ?? "All sites").lineLimit(1).truncationMode(.middle)
          .help(site?.name ?? "All sites")
        Spacer(minLength: 2)
        if count > 0 {
          Text(String(count)).font(.system(size: 11, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white).padding(.horizontal, 5).frame(minWidth: 19, minHeight: 18)
            .background(Color(red: 0.43, green: 0.28, blue: 0.82), in: RoundedRectangle(cornerRadius: 5))
            .help(count == 1 ? "1 post with local changes" : "\(count) posts with local changes")
            .accessibilityLabel(count == 1 ? "1 unpushed post" : "\(count) unpushed posts")
        }
        if number < 10 {
          Text("⌘\(number)").font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
        }
        Image(systemName: "checkmark").frame(width: 14).opacity(active ? 1 : 0)
          .accessibilityHidden(true)
      }.padding(7).contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityAddTraits(active ? .isSelected : [])
  }
}

struct SiteCommands: Commands {
  @ObservedObject var m: Model
  var body: some Commands {
    CommandMenu("Sites") {
      if m.sites.count > 1 {
        Button("All sites") { m.switchLibrary(to: nil) }.keyboardShortcut("0")
          .disabled(!m.canSwitchSite)
        Divider()
      }
      ForEach(Array(m.sites.prefix(9).enumerated()), id: \.element) { index, site in
        Button(m.displayName(site)) { m.switchLibrary(to: site) }
          .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
          .disabled(!m.canSwitchSite)
      }
    }
  }
}

// Only claim secondary clicks. Selection, drag to pin and scrolling stay with the row.
private struct PinTrigger: NSViewRepresentable {
  let show: () -> Void
  final class Target: NSView {
    var show: (() -> Void)?
    override func hitTest(_ point: NSPoint) -> NSView? {
      guard let event = NSApp.currentEvent, event.type == .rightMouseDown ||
        (event.type == .leftMouseDown && event.modifierFlags.contains(.control)) else { return nil }
      return super.hitTest(point)
    }
    override func rightMouseDown(with event: NSEvent) { show?() }
    override func mouseDown(with event: NSEvent) { show?() }
  }
  func makeNSView(context: Context) -> Target { Target() }
  func updateNSView(_ view: Target, context: Context) { view.show = show }
}

struct PinAction: View {
  let look: Look
  let pinned: Bool
  let toggle: () -> Void
  @State private var hover = false
  var body: some View {
    Button(action: toggle) {
      HStack(spacing: 11) {
        Image(systemName: pinned ? "pin.slash" : "pin").frame(width:16).foregroundStyle(look.accent)
        Text(pinned ? "Unpin post" : "Pin post")
        Spacer()
      }.font(.system(size:13, weight:.medium)).foregroundStyle(look.text)
        .padding(.horizontal,10).padding(.vertical,8)
        .background(hover ? look.selection : .clear, in: RoundedRectangle(cornerRadius:7))
        .contentShape(Rectangle())
    }.buttonStyle(.plain).onHover { hover = $0 }.actionPointer()
      .keyboardShortcut(.defaultAction).padding(7).frame(width:152).background(look.canvas)
  }
}

private struct PinMenu: ViewModifier {
  let look: Look
  let pinned: Bool
  let openTab: () -> Void
  let toggle: () -> Void
  @State private var presented = false
  func body(content: Content) -> some View {
    content.overlay { PinTrigger { presented = true } }
      .accessibilityAction(named: Text(pinned ? "Unpin post" : "Pin post"), toggle)
      .accessibilityAction(named: Text("Open in New Tab"), openTab)
      .popover(isPresented: $presented, arrowEdge: .trailing) {
        VStack(alignment: .leading, spacing: 0) {
          Button {
            presented = false
            openTab()
          } label: {
            Label("Open in New Tab", systemImage: "plus.square.on.square")
              .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
          }.buttonStyle(.plain).actionPointer().padding(.horizontal, 17).padding(.top, 14)
          PinAction(look:look, pinned:pinned) {
            presented = false
            toggle()
          }
        }.frame(width: 185).background(look.canvas).foregroundStyle(look.text).onExitCommand { presented = false }
      }
  }
}

struct EditorTabs: View {
  @ObservedObject var m: Model
  let look: Look
  var body: some View {
    ScrollViewReader { proxy in
      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 6) {
          ForEach(m.tabPaths, id: \.self) { path in
            if let post = m.posts.first(where: { $0.path == path }) {
              let active = path == m.selected?.path
              HStack(spacing: 0) {
                Button {
                  if !active { m.open(post) }
                } label: {
                  Text(post.title.isEmpty ? path : post.title)
                    .lineLimit(1).truncationMode(.tail).frame(maxWidth: 184, alignment: .leading)
                    .padding(.leading, 11).frame(height: 30).contentShape(Rectangle())
                }.accessibilityAddTraits(active ? .isSelected : []).help(path)
                Button { m.closeTab(path) } label: {
                  Image(systemName: "xmark").font(.caption).frame(width: 30, height: 30).contentShape(Rectangle())
                }.accessibilityLabel("Close tab for " + post.title).help("Close tab")
              }.buttonStyle(.plain).actionPointer()
                .foregroundStyle(active ? look.accent : look.text)
                .background(active ? look.selection : look.canvas, in: RoundedRectangle(cornerRadius: 7))
                .id(path)
            }
          }
        }.padding(.horizontal, 14).padding(.vertical, 6)
      }.background(look.rail)
        .onChange(of: m.selected?.path, initial: true) { _, path in
          if let path { proxy.scrollTo(path) }
        }
    }
  }
}
