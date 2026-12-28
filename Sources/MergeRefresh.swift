import Foundation

extension Draft {
  // A fast-forward, squash and rebase can all publish the same Markdown.
  // Advance the base without replacing edits made after the push.
  mutating func acceptPublished(_ post: Post) {
    base = post.text
    isNew = false
    sent = nil
    review = nil
    reviewTitle = nil
    reviewBody = nil
    if text == base { artwork = nil }
  }
}

struct ReviewRefresh {
  let site: Site
  let reviews: [String: String]  // File path to PR or compare URL
  var posts: [Post] = []
  var closed = Set<String>()
  var merged = Set<String>()

  struct State: Decodable {
    let state: String
    let merged_at: String?
  }

  func state(_ link: String, request: (String, [String: String]?) throws -> Data) throws -> State? {
    let prefix = site.remote + "/pull/"
    let endpoint = "repos/" + site.slug + "/pulls"
    if link.hasPrefix(prefix), let number = Int(link.dropFirst(prefix.count)), number > 0 {
      return try JSONDecoder().decode(State.self, from: request(endpoint + "/\(number)", nil))
    }
    guard let url = URL(string: link),
      let head = PullRequest(site: site, compare: url, title: "", body: "").branch,
      let owner = site.slug.split(separator: "/").first
    else { return nil }
    let data = try request(endpoint + "?state=all&head=" + owner + ":" + head, nil)
    return try JSONDecoder().decode([State].self, from: data).first
  }

  func check(git: Git, request: (String, [String: String]?) throws -> Data = PullRequest.api) throws -> Self {
    var result = self
    var refresh = Set<String>()
    for link in Set(reviews.values) {
      // When GitHub CLI is unavailable (including browser-only publishing),
      // only accept an exact match with the submitted snapshot.
      guard let info = try? state(link, request: request) else {
        refresh.insert(link)
        continue
      }
      if info.merged_at != nil { refresh.insert(link); result.merged.insert(link) }
      else if info.state == "closed" { result.closed.insert(link) }
    }
    guard !refresh.isEmpty else { return result }
    try git.fetch()
    let revision = try git.run(["rev-parse", git.ref]).trimmingCharacters(in: .newlines)
    for (path, link) in reviews where refresh.contains(link) && site.contains(path) {
      if let text = try? git.run(["show", revision + ":" + path]) {
        result.posts.append(Post(path, text))
      }
    }
    return result
  }
}

extension Model {
  func checkForMerges() {
    guard !checkingMerges, canSwitchSite else { return }
    let jobs = sites.compactMap { target -> ReviewRefresh? in
      guard let reviews = pendingReviews[target], !reviews.isEmpty else { return nil }
      return ReviewRefresh(site: target, reviews: reviews)
    }
    guard !jobs.isEmpty else { return }
    checkingMerges = true
    Task {
      defer { checkingMerges = false }
      for job in jobs {
        do {
          let update = try await Task.detached(priority: .utility) {
            try job.check(git: Git(job.site))
          }.value
          guard canSwitchSite, sites.contains(job.site) else { continue }
          try applyMerged(update)
        } catch {
          // A failed background check leaves all pending drafts available for the next attempt.
          continue
        }
      }
    }
  }

  func applyMerged(_ update: ReviewRefresh) throws {
    let target = update.site
    for (path, link) in update.reviews where update.closed.contains(link) {
      if pendingReviews[target]?[path] == link { pendingReviews[target]?.removeValue(forKey: path) }
    }
    var replacements: [String: Post] = [:]
    defer {
      if !replacements.isEmpty {
        if target == site { posts = posts.map { replacements[$0.path] ?? $0 } }
        else { backgroundLibraryVersion &+= 1 }
      }
    }
    for post in update.posts {
      let path = post.path
      guard let link = update.reviews[path], pendingReviews[target]?[path] == link else { continue }
      let active = target == site && selected?.path == path
      guard var saved = try store.draft(target, path), saved.review == link,
        let sent = saved.sent else { continue }
      let matches = sent.utf8.elementsEqual(post.text.utf8)
      guard matches || (update.merged.contains(link) && post.text != saved.base) else { continue }
      if active {
        guard draft.review == link, draft.sent == sent else { continue }
        // The user may have typed while Git was fetching. Don't replace the editor or its undo stack.
        if status == "Editing" && !save(false) { continue }
        saved = draft
      }
      if matches || saved.text == post.text {
        saved.acceptPublished(post)
      } else {
        // A reviewer changed this file. Keep both versions for a manual comparison.
        saved.sent = nil
        saved.review = nil
        saved.reviewTitle = nil
        saved.reviewBody = nil
      }
      try store.save(saved, target.folder + "/" + path + ".json")
      pendingReviews[target]?.removeValue(forKey: path)
      let changed = saved.text != post.text
      if changed { unpushed[target, default: []].insert(path) }
      else { unpushed[target]?.remove(path) }
      replacements[path] = post
      if target == site {
        if changed { dirty.insert(path) } else { dirty.remove(path) }
        if active {
          selected = post
          draft = saved
          status = conflict ? "GitHub changed · Review changes" : changed ? "Saved locally" : "On " + target.branch
        }
      }
    }
  }
}
