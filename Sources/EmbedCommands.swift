import SwiftUI

// Recognize known formats only. Never evaluate template or repository code.
struct EmbedCatalog: Equatable {
  var tweet: String?
  var youtube = false
  var clip = false
  var spotify = false

  static func detect(paths: [String], posts: [Post], folder: String) -> Self {
    guard let project = SiteFramework.project(paths, near: folder), project.name == "Hugo" else {
      return Self()
    }
    let root = project.root
    let files = Set(paths)
    func template(_ name: String) -> Bool {
      files.contains(root + "layouts/shortcodes/" + name + ".html")
    }
    var result = Self(
      youtube: template("youtube"), clip: template("youtube-clip"), spotify: template("spotify"))
    for post in posts where post.path.hasPrefix(root) {
      if result.tweet != nil && result.youtube { break }
      let body = post.body as NSString
      guard
        ["{{< tweet ", "{{< x ", result.youtube ? "" : "{{< youtube "].contains(where: {
          !$0.isEmpty && body.range(of: $0, options: .literal).location != NSNotFound
        })
      else { continue }
      var fence: Character?
      for rawLine in post.body.split(whereSeparator: \.isNewline) {
        let line = rawLine.drop(while: { $0 == " " })
        if rawLine.count - line.count >= 4 { continue }
        if line.hasPrefix("```") || line.hasPrefix("~~~") {
          if fence == nil { fence = line.first } else if fence == line.first { fence = nil }
          continue
        }
        guard fence == nil, line.hasPrefix("{{< ") else { continue }
        if line.range(
          of: #"^\{\{< (tweet|x) user="[A-Za-z0-9_]+" id="[0-9]+" >\}\}"#,
          options: .regularExpression) != nil
        {
          result.tweet = line.hasPrefix("{{< x ") ? "x" : "tweet"
        }
        if line.range(of: #"^\{\{< youtube "?[\w-]{11}"? >\}\}"#, options: .regularExpression)
          != nil
        {
          result.youtube = true
        }
      }
    }
    return result
  }

  func supports(_ action: DeskAction) -> Bool {
    switch action {
    case .topics,.voice,.reviewLead,.reviewVoice,.reviewSkip,.reviewTitle,.reviewCard: return false
    case .embedTweet: return tweet != nil
    case .embedVideo: return youtube || clip
    case .embedPodcast: return spotify
    default: return true
    }
  }

  func markup(_ action: DeskAction, _ input: String) -> String? {
    let raw = input.trimmingCharacters(in: .whitespacesAndNewlines)
    guard supports(action), let url = URLComponents(string: raw), url.scheme == "https",
      url.user == nil, url.password == nil, url.port == nil
    else { return nil }
    let parts = url.path.split(separator: "/")
    if action == .embedPodcast, url.host == "open.spotify.com", parts.count == 2,
      parts[0] == "episode", parts[1].wholeMatch(of: #/[A-Za-z0-9]{22}/#) != nil
    {
      return "{{< spotify \"\(parts[1])\" >}}"
    }
    guard let item = PreviewEmbed.parse(raw) else { return nil }
    if action == .embedTweet, !item.video, let tweet, let user = parts.first,
      user.wholeMatch(of: #/[A-Za-z0-9_]{1,15}/#) != nil, user != "i",
      item.key.wholeMatch(of: #/[0-9]{1,20}/#) != nil
    {
      return "{{< \(tweet) user=\"\(user)\" id=\"\(item.key)\" >}}"
    }
    guard action == .embedVideo, item.video, item.key.wholeMatch(of: #/[A-Za-z0-9_-]{11}/#) != nil
    else { return nil }
    if item.start > 0 || !youtube {
      guard clip else { return nil }
      return "{{< youtube-clip id=\"\(item.key)\" start=\"\(item.start)\" >}}"
    }
    return "{{< youtube \"\(item.key)\" >}}"
  }

  static func needsIntro(_ text: String, at offset: Int, hasHeader: Bool) -> Bool {
    !hasHeader
      && (text as NSString).substring(to: offset).trimmingCharacters(in: .whitespacesAndNewlines)
        .isEmpty
  }

  static func block(_ markup: String, in text: String, at offset: Int) -> String {
    let ns = text as NSString
    let newline = text.contains("\r\n") ? "\r\n" : "\n"
    func gap(_ part: String) -> String {
      if part.isEmpty || part.hasSuffix(newline + newline) { return "" }
      return part.hasSuffix(newline) ? newline : newline + newline
    }
    let left = ns.substring(to: offset)
    let right = ns.substring(from: offset)
    let after =
      right.isEmpty || right.hasPrefix(newline + newline)
      ? "" : right.hasPrefix(newline) ? newline : newline + newline
    return gap(left) + markup + after
  }
}

struct EmbedPrompt: View {
  let action: DeskAction
  let catalog: EmbedCatalog
  let back: () -> Void
  let insert: (String) -> Void
  @State private var link = ""
  @FocusState private var focus: Bool
  var body: some View {
    let code = catalog.markup(action, link)
    VStack(alignment: .leading, spacing: 16) {
      Text(action.rawValue).font(.title2.bold())
      TextField(
        action == .embedTweet
          ? "Paste an X or Twitter post URL"
          : action == .embedVideo ? "Paste a YouTube URL" : "Paste a Spotify episode URL",
        text: $link
      )
      .textFieldStyle(.roundedBorder).focused($focus)
      if let code {
        Text(verbatim: code).font(.body.monospaced()).textSelection(.enabled)
      } else {
        Text(
          link.isEmpty
            ? "Fold will show the Hugo shortcode before inserting it."
            : action == .embedVideo && !catalog.clip && (PreviewEmbed.parse(link)?.start ?? 0) > 0
              ? "This site has no clip shortcode. Paste a link without a start time."
              : "Check the link and paste the full URL."
        ).foregroundStyle(.secondary)
      }
      HStack {
        Button("Back", action: back).buttonStyle(.foldSecondary)
        Spacer()
        Button("Insert") { if let code { insert(code) } }.buttonStyle(.foldPrimary)
          .keyboardShortcut(.defaultAction).disabled(code == nil)
      }
    }.padding(22).onAppear { focus = true }
  }
}
