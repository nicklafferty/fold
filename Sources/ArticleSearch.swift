import Foundation

// Keep just navigation metadata in the palette, never a second set of article bodies.
struct ArticleHit: Hashable {
  let site: Site
  let path, title, route: String
  private let terms, slug, host: String

  init(_ post: Post, site: Site) {
    self.site = site
    path = post.path
    title = post.title
    var file = (post.path as NSString).deletingPathExtension
    if file.hasPrefix(site.root) { file.removeFirst(site.root.count) }
    if file.hasSuffix("/index") { file.removeLast(6) }
    if let custom = LinkPlan.field("slug", post), !custom.isEmpty {
      file = ((file as NSString).deletingLastPathComponent as NSString).appendingPathComponent(
        custom)
    }
    let address = LinkPlan.field("url", post) ?? LinkPlan.field("permalink", post) ?? file
    let url = URLComponents(string: address)
    let route = "/" + (url?.path ?? address).trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    self.route = route
    slug = (route as NSString).lastPathComponent.lowercased()
    host = (url?.host ?? (site.growth ? "growthcircuit.club" : site.name)).lowercased()
    terms = Self.normalized(post.title + " " + route + " " + post.path + " " + site.name)
  }

  private static func normalized(_ s: String) -> String {
    s.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
      .replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "_", with: " ")
  }

  static func matches(_ query: String, in articles: [Self]) -> [Self] {
    let raw = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty else { return [] }
    let bareDomain =
      raw.split(separator: "/").first?.contains(".") == true && !raw.hasPrefix("/")
      && raw.contains("/")
    let url = URLComponents(string: bareDomain ? "//" + raw : raw)
    let link = raw.contains("://") || (url?.host?.contains(".") == true && raw.contains("/"))
    let needle = (link || raw.hasPrefix("/") ? url?.path ?? raw : raw)
      .trimmingCharacters(in: CharacterSet(charactersIn: "/")).lowercased()
    let words = normalized(needle).split(whereSeparator: { $0.isWhitespace })
    guard !words.isEmpty else { return [] }
    let domain = link ? url?.host?.lowercased().replacingOccurrences(of: "www.", with: "") : nil
    var exact = [Self]()
    var prefix = [Self]()
    var partial = [Self]()
    for hit in articles {
      let route = hit.route.dropFirst().lowercased()
      if link || raw.hasPrefix("/") {
        guard route == needle || hit.slug == (needle as NSString).lastPathComponent else {
          continue
        }
        if route == needle { exact.append(hit) } else { partial.append(hit) }
      } else if hit.slug == needle || hit.title.lowercased() == needle || route == needle {
        exact.append(hit)
      } else if hit.slug.hasPrefix(needle) || hit.title.lowercased().hasPrefix(needle) {
        prefix.append(hit)
      } else if words.allSatisfy({ hit.terms.contains($0) }) {
        partial.append(hit)
      }
    }
    let results = exact + prefix + partial
    if let domain {
      let local = results.filter { $0.host == domain }
      if !local.isEmpty { return local }
    }
    return results
  }
}

extension Model {
  func commandArticles(for target: Site) async throws -> [ArticleHit] {
    let version = libraryVersion
    let background = backgroundLibraryVersion
    if let rows = articleIndex[target] { return rows }
    let active = target == site
    let list = active ? posts : try await repositories.posts(target)
    let store = store
    let edited = active ? dirty : nil
    let rows = try await Task.detached(priority: .userInitiated) {
      let drafts = active ? [] : try store.localPosts(target, excluding: Set(list.map(\.path)))
      return (drafts + list).map { post in
        if edited?.contains(post.path) != false, let draft = try? store.draft(target, post.path),
          draft.text != draft.base, draft.text != post.text
        {
          return ArticleHit(Post(post.path, draft.text), site: target)
        }
        return ArticleHit(post, site: target)
      }
    }.value
    try Task.checkCancellation()
    if version == libraryVersion && background == backgroundLibraryVersion {
      articleIndex[target] = rows
    }
    return rows
  }

  func jump(to hit: ArticleHit, inNewTab: Bool = false) {
    guard !busy else { return }
    if hit.site != site {
      guard sites.contains(hit.site) else { return }
      load(hit.site, path: hit.path)
    } else if let post = posts.first(where: { $0.path == hit.path }) {
      if !site.isArticle(post.path) { blogs = false }
      query = ""
      open(post, inNewTab: inNewTab)
    } else {
      error = "That post is no longer in the library."
    }
  }
}
