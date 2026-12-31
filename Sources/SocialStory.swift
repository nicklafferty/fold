import Foundation

struct SocialPick: Codable, Identifiable, Equatable {
  var id = UUID()
  var date = Date()
  let angle: String
  let model: String
  let compared: [String]
  let blind: Bool
}

extension SocialPlan {
  static func markReviewed(_ store: Store, _ site: Site, _ post: Post) throws {
    var plan = try load(store, site, post)
    plan.reviewed = true
    plan.inferredReview = nil
    plan.manualReview = nil
    try store.save(plan, file(site, post))
  }

  func canCheckAutomatically(_ site: Site, _ post: Post) -> Bool {
    guard let url = Self.web(link), url.port == nil, url.query == nil else { return false }
    if checkedLink == link { return true }
    guard site.personal || site.growth else { return false }
    return url.host == (site.personal ? "nicklafferty.com" : "growthcircuit.club")
      && url == PostTitle.address(post, site: site)
  }

  mutating func publication(_ found: Bool, unchanged: Bool) {
    guard manualLive == nil else { return }
    live = found
    if found && unchanged && !reviewed && manualReview == nil {
      reviewed = true
      inferredReview = true
    } else if !found && inferredReview == true {
      reviewed = false
      inferredReview = nil
    }
  }

  // A route alone may point at a draft, a login page, or a site's catch-all.
  static func matchesPage(_ html: String, title: String) -> Bool {
    func words(_ text: String) -> [String] {
      text.replacingOccurrences(of: #"<[^>]+>|&(?:#?\w+);"#, with: " ", options: .regularExpression)
        .lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }
    let target = words(title)
    guard !target.isEmpty else { return false }
    for match in html.matches(of: #/(?is)<(title|h1)\b[^>]*>(.*?)<\/\1>/#) {
      let heading = words(String(match.2))
      if heading == target || (target.count >= 3 && heading.starts(with: target)) { return true }
    }
    return false
  }

  static func checkPage(_ url: URL, title: String) async throws -> Bool {
    let config = URLSessionConfiguration.ephemeral
    config.httpShouldSetCookies = false
    config.urlCredentialStorage = nil
    config.timeoutIntervalForResource = 10
    let session = URLSession(configuration: config, delegate: ArticleRedirect(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    let (bytes, response) = try await session.bytes(from: url)
    guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
    if [404, 410].contains(http.statusCode) { return false }
    guard http.statusCode == 200, http.mimeType == "text/html" else {
      throw URLError(.badServerResponse)
    }
    var data = Data()
    for try await byte in bytes {
      data.append(byte)
      if data.count >= 256 * 1024 { break }
    }
    guard matchesPage(String(decoding: data, as: UTF8.self), title: title) else {
      throw Failure("Couldn’t match the public title. Check the page manually.")
    }
    return true
  }

  static let defaultGoal = "Get readers to try the idea in this article"
  var objective: String {
    guard let goal, !goal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      return Self.defaultGoal
    }
    return goal
  }

  func request(_ item: ShareDraft, post: Post, instruction: String) -> String {
    let format =
      item.isThread
      ? "Write a connected three-part X thread. Hook, evidence, practical next step. Separate posts with a line containing exactly ---. Each part under 245 characters. No numbering."
      : "Write one \(item.network.rawValue) post under \(item.network == .x ? 245 : 1200) characters."
    let context = items.filter { $0.id != item.id }.suffix(5).map {
      $0.angle + ": " + String(($0.sentText ?? $0.copy).prefix(240))
    }.joined(separator: "\n")
    return """
      \(format) Match the author's voice, rhythm and vocabulary. Goal: \(objective).
      Angle: \(item.angle). \(instruction)
      Use only this article for facts, quotes and personal experience. Keep the denominator and dates with any numbers. Open with a specific detail. Make the post useful on its own. End with one action suited to the goal. No generic hooks, hashtags, em dashes, links or preamble. Fold appends any link. Return only publishable text.
      Other angles to avoid repeating:
      \(context)
      \(item.previous ?? "")
      Working copy: \(item.copy)
      Chart: \(item.attach ? item.chart : "")
      Article: \(post.title)
      \(post.body)
      """
  }

  static func storyRequest(_ post: Post, goal: String, count: Int) -> String {
    """
    Plan \(count) distinct posts for one week. Goal: \(goal).
    Day 1 X: open with the strongest finding and why it matters.
    Day 2 LinkedIn: tell the story behind the result and one tradeoff.
    Day 4 X: teach a reader how to do it in three linked posts separated by a line containing exactly ---.
    \(count == 4 ? "Day 7 LinkedIn: address one objection and ask a focused question." : "")
    Write in the author's own voice. Make each entry useful alone. Use only details supported by this article. Preserve context, dates and denominators. No invented experience, links, hashtags, preamble or em dashes. Keep each X part under 245 characters and LinkedIn posts under 1200.
    Return only a JSON array of \(count) objects in order with string fields "angle" (a specific short title) and "copy" (complete post text).
    Article: \(post.title)
    \(post.body)
    """
  }

  static func story(_ response: String, post: Post, count: Int) throws -> [ShareDraft] {
    struct Entry: Decodable { let angle, copy: String }
    guard (3...4).contains(count), let start = response.firstIndex(of: "["),
      let end = response.lastIndex(of: "]"), start < end,
      let entries = try? JSONDecoder().decode([Entry].self, from: Data(response[start...end].utf8)),
      entries.count == count, Set(entries.map(\.copy)).count == count
    else { throw Failure("Couldn’t read a complete week. Your drafts are unchanged. Try again.") }
    var drafts = Array(scaffold(post).prefix(count))
    for (i, entry) in entries.enumerated() {
      drafts[i].angle = entry.angle.trimmingCharacters(in: .whitespacesAndNewlines)
      drafts[i].copy = entry.copy.trimmingCharacters(in: .whitespacesAndNewlines)
      drafts[i].thread = i == 2
      drafts[i].attach = false
      drafts[i].includeLink = i == 0 || i == 2
      guard !drafts[i].angle.isEmpty, !drafts[i].parts.contains(""),
        i != 2 || drafts[i].parts.count == 3
      else {
        throw Failure("The plan was incomplete. Try again to build the thread.")
      }
    }
    return drafts
  }
}

private final class ArticleRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(
    _ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void
  ) {
    guard let from = task.originalRequest?.url, let to = request.url,
      to.scheme == "https", to.host == from.host, to.port == from.port,
      to.path == from.path, to.query == from.query
    else {
      completionHandler(nil)
      return
    }
    completionHandler(request)
  }
}
