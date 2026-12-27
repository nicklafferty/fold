import Foundation

@main struct Connection {
  static func main() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    for sample in [
      "https://github.com/owner/repo.git/", "git@github.com:owner/repo.git", "owner/repo",
    ] {
      let id = try Connect.slug(sample)
      precondition(id == "owner/repo")
    }
    for bad in [
      "owner/..", "file:///tmp/repo", "https://github.com/foo/bar/tree/main",
      "https://token@github.com/foo/bar",
    ] {
      precondition((try? Connect.slug(bad)) == nil)
    }
    var (site, options) = try Connect.inspect(
      "Growth-Circuit/growth-circuit", sites: [], storage: url)
    print(site.slug, site.branch, options.map { $0.label })
    site.folders = [options[0].id]
    let git = Git(site)
    let posts = try git.posts()
    print("Downloaded", posts.count, "posts from", options[0].label)
    precondition(!posts.isEmpty && posts.count == options[0].paths.count)
    try git.fetch()
    let cached = try git.posts()
    precondition(cached.map { $0.path } == posts.map { $0.path })
  }
}
