import SwiftUI

struct PushItem: Identifiable {
  let post: Post
  var draft: Draft
  let images: [String: UUID]
  var conflict: Bool
  var id: String { post.path }
  var sent: Bool { draft.sent == draft.text && draft.review != nil }

  func change(_ store: Store) throws -> Git.Change {
    Git.Change(post: post, base: draft.base, creating: draft.isNew == true,
      images: try images.mapValues { try Data(contentsOf: store.artURL($0)) })
  }
}

extension Model {
  func pushItems() throws -> [PushItem] {
    try posts.filter { dirty.contains($0.path) }.map { original in
      guard let saved = try store.draft(site, original.path) else {
        throw Failure("Missing draft for " + original.path)
      }
      let post = Post(original.path, saved.text)
      return PushItem(post: post, draft: saved, images: approvedArtwork(saved, post),
        conflict: !saved.base.utf8.elementsEqual(original.text.utf8) || (saved.isNew == true) != original.localOnly)
    }
  }

  func remember(_ items: [PushItem], _ url: URL, title: String, body: String) throws {
    for item in items {
      guard var saved = try store.draft(site, item.id), saved.text == item.post.text else {
        throw Failure("Draft changed while pushing " + item.id)
      }
      saved.review = url.absoluteString
      saved.sent = item.post.text
      saved.reviewTitle = title
      saved.reviewBody = body
      try store.save(saved, site.folder + "/" + item.id + ".json")
      pendingReviews[site, default: [:]][item.id] = saved.review
      unpushed[site]?.remove(item.id)
      if selected?.path == item.id { draft = saved }
    }
  }
}

struct PullRequest {
  let site: Site
  let compare: URL
  let title, body: String

  var branch: String? {
    let prefix = site.remote + "/compare/"
    guard compare.absoluteString.hasPrefix(prefix),
      let head = compare.path.components(separatedBy: "...").last,
      head.range(of: #"^folio/[a-f0-9-]+$"#, options: .regularExpression) != nil
    else { return nil }
    return head
  }

  var web: URL {
    var parts = URLComponents(url: compare, resolvingAgainstBaseURL: false)!
    parts.queryItems = [URLQueryItem(name: "expand", value: "1"), URLQueryItem(name: "title", value: title),
                        URLQueryItem(name: "body", value: body)]
    parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
    return parts.url ?? compare
  }

  // gh owns the credentials. Pass Markdown as JSON on stdin, never as shell arguments.
  static func api(_ endpoint: String, _ payload: [String: String]? = nil) throws -> Data {
    guard let gh = Site.gh else { throw Failure("GitHub CLI is unavailable.") }
    let process = Process(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: gh)
    process.arguments = ["api", "--hostname", "github.com", endpoint]
      + (payload == nil ? [] : ["--method", "POST", "--input", "-"])
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    var env = ProcessInfo.processInfo.environment
    env["GH_PROMPT_DISABLED"] = "1"
    process.environment = env
    let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { if payload != nil { try? FileManager.default.removeItem(at: file) } }
    if let payload {
      let data = try JSONEncoder().encode(payload)
      guard FileManager.default.createFile(atPath: file.path, contents: data, attributes: [.posixPermissions: 0o600])
      else { throw Failure("Couldn’t prepare the pull request.") }
      process.standardInput = try FileHandle(forReadingFrom: file)
    }
    try process.run()
    let data = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      struct Problem: Decodable { let message: String }
      throw Failure((try? JSONDecoder().decode(Problem.self, from: data).message)
        ?? "Check your GitHub sign-in and repository access.")
    }
    return data
  }

  static func account() -> String? {
    struct User: Decodable { let login: String }
    return try? JSONDecoder().decode(User.self, from: api("user")).login
  }

  struct Response: Decodable { let number: Int }
  var endpoint: String { "repos/" + site.slug + "/pulls" }
  func existing(request: (String, [String: String]?) throws -> Data = Self.api) throws -> URL? {
    guard let head = branch, let owner = site.slug.split(separator: "/").first else {
      throw Failure("Invalid review branch.")
    }
    let data = try request(endpoint + "?state=all&head=" + owner + ":" + head, nil)
    guard let prior = try JSONDecoder().decode([Response].self, from: data).first else { return nil }
    return URL(string: site.remote + "/pull/" + String(prior.number))
  }

  func create(retry: Bool, request: (String, [String: String]?) throws -> Data = Self.api) throws -> URL {
    guard let head = branch else { throw Failure("Invalid review branch.") }
    if retry, let prior = try existing(request: request) { return prior }
    let data = try request(endpoint, ["base": site.branch, "head": head, "title": title, "body": body])
    let pr = try JSONDecoder().decode(Response.self, from: data)
    return URL(string: site.remote + "/pull/" + String(pr.number))!
  }
}

struct PushSheet: View {
  @ObservedObject var m: Model
  let look: Look
  @Environment(\.dismiss) private var dismiss
  #if VISUAL_TESTS
  var previewCompleted = false
  #endif
  @State private var items: [PushItem] = []
  @State private var checked = Set<String>()
  @State private var customTitle: String?
  @State private var notes = ""
  @State private var login: String?
  @State private var checking = true
  @State private var working = false
  @State private var issue = ""
  @State private var pending: URL?
  @State private var completed: URL?
  @State private var comparing: (item: PushItem, latest: Post)?
  @State private var expanded: String?
  @State private var unsubmitted = Set<String>()

  var chosen: [PushItem] { items.filter { checked.contains($0.id) } }
  var available: Set<String> { Set(items.filter { !$0.conflict && (!$0.sent || unsubmitted.contains($0.id)) }.map(\.id)) }
  var title: String {
    if let customTitle { return customTitle }
    if chosen.count == 1, let item = chosen.first {
      return (item.draft.isNew == true ? "Add " : "Update ") + item.post.title
    }
    return chosen.isEmpty ? "" : "Update \(chosen.count) posts on \(m.site.name)"
  }

  func load() async {
    do { items = try m.pushItems() } catch { issue = error.localizedDescription }
    checked = available
    let site = m.site
    let branches = Dictionary(grouping: items.filter {
      $0.sent && !$0.conflict && $0.draft.review?.hasPrefix(site.remote + "/compare/") == true
    }, by: { $0.draft.review ?? "" })
    #if VISUAL_TESTS
    login = "writer"
    if previewCompleted { completed = URL(string: site.remote + "/pull/42") }
    #else
    login = await Task.detached { PullRequest.account() }.value
    if login != nil {
      for (link, group) in branches {
        guard !Task.isCancelled, let url = URL(string: link) else { continue }
        let pr = PullRequest(site: site, compare: url, title: "", body: "")
        do {
          let existing = try await Task.detached { try pr.existing() }.value
          if let existing {
            for i in items.indices where items[i].draft.review == link {
              items[i].draft.review = existing.absoluteString
            }
          } else {
            unsubmitted.formUnion(group.map(\.id))
          }
        } catch { continue } // An unknown result stays unchecked.
      }
    }
    #endif
    if checked.isEmpty, branches.count == 1, let link = branches.keys.first,
       let url = URL(string: link), items.contains(where: { $0.sent && $0.draft.review == link }) {
      resume(url)
    } else {
      checked = available
    }
    checking = false
  }

  func resume(_ url: URL) {
    let group = items.filter { !$0.conflict && $0.sent && $0.draft.review == url.absoluteString }
    checked = Set(group.map(\.id))
    pending = url
    customTitle = group.first?.draft.reviewTitle
    notes = group.first?.draft.reviewBody ?? ""
  }

  func submit(web: Bool) {
    let selected = chosen, site = m.site, storage = m.store, retry = pending != nil
    let subject = title.trimmingCharacters(in: .whitespacesAndNewlines), message = notes
    guard !working, comparing == nil, !selected.contains(where: { $0.conflict }), !selected.isEmpty, !subject.isEmpty else { return }
    working = true
    m.busy = true
    issue = ""
    Task {
      defer { working = false; m.busy = false }
      do {
        if pending == nil {
          let url = try await Task.detached {
            let changes = try selected.map { try $0.change(storage) }
            return try Git(site).pushBatch(changes, title: subject)
          }.value
          pending = url
          m.status = "Pushed to review branch"
        }
        guard let pending else { return }
        try m.remember(selected, pending, title: subject, body: message)
        let pr = PullRequest(site: site, compare: pending, title: subject, body: message)
        if web {
          if !NSWorkspace.shared.open(pr.web) { issue = "Couldn’t open GitHub." }
          return
        }
        let url = try await Task.detached { try pr.create(retry: retry) }.value
        completed = url
        m.status = "Pull request #" + url.lastPathComponent
        try m.remember(selected, url, title: subject, body: message)
      } catch let change as Git.UpstreamChange {
        let path = change.latest.path
        guard let index = items.firstIndex(where: { $0.id == path }) else {
          issue = change.localizedDescription
          return
        }
        items[index].conflict = true
        checked.remove(path)
        comparing = (items[index], change.latest)
      } catch { issue = error.localizedDescription }
    }
  }

  func compare(_ item: PushItem) {
    issue = ""
    let git = Git(m.site)
    working = true
    m.busy = true
    Task {
      defer { working = false; m.busy = false }
      do {
        let latest = try await Task.detached {
          try git.fetch()
          return try git.reviewPost(item.id, at: git.ref)
        }.value
        comparing = (item, latest)
      } catch { issue = error.localizedDescription }
    }
  }

  func resolve(_ item: PushItem, latest: Post, keep: Bool) {
    guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
    do {
      let next = try m.resolvePushConflict(item, latest: latest, keepDraft: keep)
      issue = ""
      comparing = nil
      if next.text == next.base {
        items.remove(at: index)
        checked.remove(item.id)
        expanded = nil
        if items.isEmpty { dismiss() }
      } else {
        items[index].draft = next
        items[index].conflict = false
        checked.insert(item.id)
        expanded = item.id
      }
    } catch { issue = error.localizedDescription }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Image(systemName: "arrow.triangle.pull").font(.title3).foregroundStyle(look.accent)
        Text(comparing != nil ? "Review GitHub changes" : completed == nil ? "New pull request" : "Pull request ready").font(.title3.bold())
        Spacer()
        if let login { Text("@" + login).foregroundStyle(look.subtle) }
      }
      HStack(spacing: 6) {
        Text(m.site.slug).lineLimit(1).truncationMode(.middle)
        Image(systemName: "arrow.right")
        Text(m.site.branch).font(.system(.callout, design: .monospaced))
      }.foregroundStyle(look.subtle)
      if let comparison = comparing {
        PushComparison(item: comparison.item, latest: comparison.latest, look: look) {
          self.comparing = nil
          issue = ""
        } choose: { keep in
          resolve(comparison.item, latest: comparison.latest, keep: keep)
        }
      } else if let completed {
        Divider()
        Label("Pull request #\(completed.lastPathComponent) · \(chosen.count) " +
          (chosen.count == 1 ? "post" : "posts"), systemImage: "checkmark.circle.fill")
          .foregroundStyle(look.accent)
        Text(title).font(.headline)
        HStack {
          Spacer()
          Button("View & Merge on GitHub") { if NSWorkspace.shared.open(completed) { dismiss() } }
            .buttonStyle(.foldPrimary)
            .keyboardShortcut(.defaultAction)
        }.onExitCommand { dismiss() }
      } else {
        form.disabled(working || checking)
        Divider()
        if !checking && login == nil {
          Text("Sign in with GitHub CLI to create a PR here, or finish in your browser.")
            .font(.callout).foregroundStyle(look.subtle)
        }
        HStack {
          Button(pending == nil ? "Cancel" : "Close") { dismiss() }.keyboardShortcut(.cancelAction).disabled(working)
          Spacer()
          if working || checking { ProgressView().controlSize(.small) }
          if pending != nil && login != nil {
            Button("Finish on GitHub") { submit(web: true) }.disabled(working)
          }
          Button {
            submit(web: login == nil)
          } label: {
            if login != nil {
              HStack(spacing: 10) {
                Text("Create pull request")
                Text("⌘↩").opacity(0.85).accessibilityHidden(true)
              }
            } else {
              Text(checking ? "Checking GitHub…" : pending == nil ? "Push & open GitHub" : "Finish on GitHub")
            }
          }.keyboardShortcut(login == nil ? .defaultAction : KeyboardShortcut(.return, modifiers: .command))
            .buttonStyle(.foldPrimary)
            .help(login == nil ? "Continue on GitHub" : "Create pull request (⌘Return)")
            .disabled(working || checking || checked.isEmpty ||
              title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
      }
      if !issue.isEmpty {
        Text(issue).foregroundStyle(.orange).font(.callout).lineLimit(4).textSelection(.enabled)
      }
    }.padding(24).frame(width: comparing == nil ? 560 : 880).foregroundStyle(look.text).background(look.rail)
      .interactiveDismissDisabled(working).task { await load() }
  }

  var form: some View {
    VStack(alignment: .leading, spacing: 10) {
      TextField("Pull request title", text: Binding(get: { title }, set: { customTitle = $0 }), axis: .vertical)
        .font(.system(size: 16, weight: .semibold)).lineLimit(1...3).textFieldStyle(.plain)
        .padding(11).background(look.canvas, in: RoundedRectangle(cornerRadius: 8))
      TextField("Describe the changes (optional)", text: $notes, axis: .vertical)
        .lineLimit(3...7).textFieldStyle(.plain).padding(11)
        .background(look.canvas, in: RoundedRectangle(cornerRadius: 8))
      HStack {
        Text(pending == nil ? "\(checked.count) of \(items.count) selected" : "Pushed to a review branch")
          .font(.callout.weight(.medium))
        Spacer()
        if pending == nil && available.count > 1 {
          Button(checked == available ? "Deselect all" : "Select all") {
            checked = checked == available ? [] : available
          }.buttonStyle(.plain).foregroundStyle(look.accent)
        }
      }.padding(.top, 5)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 4) {
          ForEach(items) { item in
            if pending == nil || checked.contains(item.id) { row(item) }
          }
        }
      }.frame(height: expanded == nil ? min(220, max(56, CGFloat(pending == nil ? items.count : checked.count) * 55)) : 216)
    }
  }

  func row(_ item: PushItem) -> some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Toggle("", isOn: Binding(get: { checked.contains(item.id) }, set: { value in
          if value { checked.insert(item.id) } else { checked.remove(item.id) }
        })).toggleStyle(FoldToggle(iconOnly: true)).disabled(item.conflict || pending != nil)
          .accessibilityLabel(item.post.title)
        Button {
          expanded = expanded == item.id ? nil : item.id
        } label: {
          VStack(alignment: .leading, spacing: 3) {
            Text(item.post.title).lineLimit(1).truncationMode(.tail)
            Text(item.conflict ? (item.draft.isNew == true ? "Path taken on GitHub. Choose a new path." : "Changed on GitHub") :
              item.id + (item.images.isEmpty ? "" : item.images.count == 1 ? " · 1 image" : " · \(item.images.count) images"))
              .font(.caption).foregroundStyle(item.conflict ? Color.orange : look.subtle)
              .lineLimit(1).truncationMode(.middle)
          }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Show changes for " + item.id)
        if item.conflict, item.draft.isNew != true {
          Button("Compare") { compare(item) }
        } else if pending == nil, !item.conflict, item.sent, let link = item.draft.review, let url = URL(string: link) {
          if link.hasPrefix(m.site.remote + "/pull/") {
            Link("PR #" + url.lastPathComponent, destination: url)
          } else if link.hasPrefix(m.site.remote + "/compare/") {
            if checked.contains(item.id) {
              Text("On branch").font(.caption).foregroundStyle(look.subtle)
                .help("Include this post in the new branch. The earlier branch stays unchanged.")
            } else {
              Button("Resume") { resume(url) }
            }
          }
        }
        Button {
          expanded = expanded == item.id ? nil : item.id
        } label: {
          Image(systemName: expanded == item.id ? "chevron.up" : "chevron.down")
            .font(.caption).foregroundStyle(look.subtle).frame(width: 20, height: 26)
        }.buttonStyle(.plain).accessibilityLabel("Toggle changes")
      }
      if expanded == item.id {
        ForEach(item.images.keys.sorted(), id: \.self) { path in Text(path).font(.caption) }
        DraftComparison(before: item.draft.base, after: item.post.text, look: look,
          beforeLabel: item.draft.isNew == true ? "Original" : "GitHub").frame(height: 150)
      }
    }.padding(9).background(look.canvas, in: RoundedRectangle(cornerRadius: 7))
  }
}

private struct PushComparison: View {
  let item: PushItem
  let latest: Post
  let look: Look
  let back: () -> Void
  let choose: (Bool) -> Void
  @State private var mode = History.Mode.words
  @State private var diff: RevisionDiff?
  @State private var confirm = false

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(item.id).font(.headline).lineLimit(1).truncationMode(.middle)
      if latest.text == item.draft.text {
        Text("Your draft already matches GitHub. You can leave this post out of the pull request.")
        HStack {
          Button("Back", action: back).keyboardShortcut(.cancelAction)
          Spacer()
          Button("Mark as up to date") { choose(false) }.buttonStyle(.foldPrimary)
        }
      } else {
        HStack {
          Text("This post changed on GitHub. Which version do you want to keep?")
          Spacer()
          FoldSegments("View", selection: $mode, values: [History.Mode.words, .git]) { $0.rawValue }.fixedSize()
        }
        ZStack {
          if let diff {
            RevisionComparison(diff: diff, mode: mode, change: 0, look: look,
              beforeLabel: "GitHub", afterLabel: "Your draft")
          } else { ProgressView("Comparing versions…") }
        }.frame(maxWidth: .infinity).frame(height: 360)
          .background(look.canvas, in: RoundedRectangle(cornerRadius: 8))
          .task {
            let before = latest.text, after = item.draft.text
            diff = await Task.detached(priority: .userInitiated) {
              RevisionDiff(before: before, after: after)
            }.value
          }
        Text("Your choice applies to the whole post. Nothing is pushed until you submit.")
          .foregroundStyle(look.subtle).font(.callout)
        HStack {
          Button("Back", action: back).keyboardShortcut(.cancelAction)
          Spacer()
          Button("Use GitHub version") { confirm = true }.disabled(diff == nil)
            .confirmationDialog("Replace this draft with the GitHub version?", isPresented: $confirm,
              titleVisibility: .visible) {
              Button("Replace draft", role: .destructive) { choose(false) }
            } message: {
              Text("The post will leave this pull request. Your previous text stays in revision history.")
            }
          Button("Keep my draft") { choose(true) }.buttonStyle(.foldPrimary).disabled(diff == nil)
        }
      }
    }
  }
}
