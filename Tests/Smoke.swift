import Foundation

@main struct Smoke {
  static func main() throws {
    for site in Site.all where !CommandLine.arguments.contains("--isolated") {
      let start = Date()
      let list = try Git(site).posts()
      print(site.name, list.count, Date().timeIntervalSince(start), list.first?.title ?? "")
      precondition(
        list.count > 5 && list.allSatisfy { ($0.meta + $0.body).utf8.elementsEqual($0.text.utf8) })
    }
    let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: tmp) }
    let git = Git(
      Site.all[1], dir: tmp, destination: tmp.appendingPathComponent("upstream.git").path)
    try git.run(["init", "-b", "main"])
    try git.run(["init", "--bare", git.destination])
    try git.run(["config", "user.email", "test@example.com"])
    try git.run(["config", "user.name", "Test"])
    let path = "src/content/blog/one 'two'.md"
    try FileManager.default.createDirectory(
      at: tmp.appendingPathComponent("src/content/blog"), withIntermediateDirectories: true)
    let old = "---\ntitle: Hello\n---\n\nreally nice 🌻\n"
    let new = old.replacingOccurrences(of: "really ", with: "")
    try old.write(to: tmp.appendingPathComponent(path), atomically: true, encoding: .utf8)
    try git.run(["add", path])
    try git.run(["commit", "-m", "base"])
    try git.run(["push", git.destination, "main"])
    try "unrelated".write(
      to: tmp.appendingPathComponent("local"), atomically: true, encoding: .utf8)
    try git.run(["add", "local"])
    let link = try git.push(Post(path, new), base: old)
    let branch = "folio/" + link.lastPathComponent
    let diff = try git.run(["--git-dir=" + git.destination, "diff", "--name-only", "main", branch])
    let staged = try git.run(["diff", "--cached", "--name-only"])
    precondition(diff == path + "\n" && staged == "local\n")
    do {
      _ = try git.push(Post(path, new), base: "stale")
      fatalError()
    } catch { precondition(error.localizedDescription.contains("changed")) }
    let fresh = Post("src/content/blog/new-post.md", new)
    let create = try git.push(fresh, base: "", creating: true)
    let created = try git.run([
      "--git-dir=" + git.destination, "show",
      "folio/" + create.lastPathComponent + ":" + fresh.path,
    ])
    precondition(created == new)
    do {
      _ = try git.push(Post(path, new), base: "", creating: true)
      fatalError("Overwrote a file")
    } catch { precondition(error.localizedDescription.contains("already exists")) }
    let imagePath = "public/blog/sample/img/fold-" + UUID().uuidString.lowercased() + ".jpg"
    let image = Data([0xff, 0xd8, 0x00, 0x80, 0xff, 0xd9])
    let withImage = Post(path, "---\nheroImage: " + imagePath.dropFirst(6) + "\n---\nImage test")
    let review = try git.push(withImage, base: old, images: [imagePath: image])
    let files = try git.run(["--git-dir=" + git.destination, "diff", "--name-only", "main",
      "folio/" + review.lastPathComponent])
    precondition(Set(files.split(separator: "\n").map(String.init)) == [path, imagePath])
    let inline = Post(path, "---\ntitle: Chart\n---\n![Results](" + imagePath.dropFirst(6) + ")")
    let edit = Git.Change(post: inline, base: old, creating: false, images: [imagePath: image])
    let add = Git.Change(post: fresh, base: "", creating: true, images: [:])
    let batch = try git.pushBatch([edit, add], title: "Review two posts")
    let batchBranch = "folio/" + batch.lastPathComponent
    let names = try git.run(["--git-dir=" + git.destination, "diff", "--name-only", "main", batchBranch])
    precondition(Set(names.split(separator: "\n").map(String.init)) == [path, fresh.path, imagePath])
    let refs = ["--git-dir=" + git.destination, "branch", "--list"]
    let prior = try git.run(refs)
    do {
      let stale = Git.Change(post: withImage, base: "stale", creating: false, images: [:])
      _ = try git.pushBatch([add, stale], title: "Block both")
      fatalError("Partial batch")
    } catch let change as Git.UpstreamChange {
      precondition(change.latest.path == path && change.latest.text == old)
    }
    let after = try git.run(refs)
    precondition(prior == after)
    print("Atomic multi-post push, images and stale batch rejection passed")
    let current = try git.run(["diff", "--cached", "--name-only"])
    precondition(current == staged)
    print("Artwork committed with its post in an isolated review branch")
    let store = Store(root: tmp)
    for _ in 0..<2 {
      try store.record(Revision(time: Date(), site: "a", path: path, before: old, after: new))
    }
    let profile = try String(contentsOf: tmp.appendingPathComponent("Voice.md"), encoding: .utf8)
    precondition(profile.contains("really → (delete) (2 edits)"))
    print("Git isolation, stale base and voice passed")
  }
}
