import SwiftUI
import WebKit

// Only normalized provider IDs and clip times cross from the draft into the viewer.
struct PreviewEmbed: Hashable, Identifiable {
  let video: Bool
  let key: String
  let start: Int
  var id: String { (video ? "youtube:" : "x:") + key + ":" + String(start) }
  var name: String { video ? "YouTube" : "X post" }
  var link: String {
    if video { return "https://www.youtube.com/watch?v=" + key + (start > 0 ? "&t=\(start)" : "") }
    return "https://x.com/i/status/" + key
  }
  static func parse(_ raw: String) -> Self? {
    guard let url = URLComponents(string: raw), url.scheme == "https",
      let host = url.host?.lowercased(),
      url.user == nil, url.password == nil, url.port == nil
    else { return nil }
    let parts = url.path.split(separator: "/").map(String.init)
    func query(_ name: String) -> String? { url.queryItems?.first { $0.name == name }?.value }
    if ["twitter.com", "www.twitter.com", "x.com", "www.x.com"].contains(host),
      parts.count >= 3, parts[1] == "status",
      parts[2].range(of: #"^[0-9]{1,20}$"#, options: .regularExpression) != nil
    {
      return Self(video: false, key: parts[2], start: 0)
    }
    let value: String?
    if host == "youtu.be" {
      value = parts.first
    } else if [
      "www.youtube.com", "youtube.com", "m.youtube.com", "www.youtube-nocookie.com",
      "youtube-nocookie.com",
    ].contains(host) {
      if parts.first == "watch" {
        value = query("v")
      } else if parts.count == 2, ["embed", "shorts"].contains(parts[0]) {
        value = parts[1]
      } else {
        return nil
      }
    } else {
      return nil
    }
    guard let value, value.range(of: #"^[a-zA-Z0-9_-]{11}$"#, options: .regularExpression) != nil
    else { return nil }
    let time = query("start") ?? query("t") ?? "0"
    let seconds: Int
    if let n = Int(time), n >= 0 {
      seconds = n
    } else if !time.isEmpty, let match = time.wholeMatch(of: #/(?:(\d{1,5})h)?(?:(\d{1,5})m)?(?:(\d{1,5})s)?/#) {
      let hours = Int(match.1 ?? "0") ?? 0
      let minutes = Int(match.2 ?? "0") ?? 0
      seconds = hours * 3600 + minutes * 60 + (Int(match.3 ?? "0") ?? 0)
    } else { return nil }
    return Self(video: true, key: value, start: seconds)
  }
  static func find(_ body: String) -> [Self] {
    let pattern =
      #"(?s)```.*?```|`[^`\n]+`|\{\{[<%]\s*(tweet|x|youtube(?:-clip)?)\s+([^{}]+?)\s*[>%]\}\}|https://[^\s"'<>)\]]+"#
    guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
    let text = body as NSString
    var seen = Set<Self>()
    var result = [Self]()
    for m in regex.matches(in: body, range: NSRange(location: 0, length: text.length)) {
      var raw = text.substring(with: m.range)
      if raw.hasPrefix("`") { continue }
      if m.range(at: 1).location != NSNotFound {
        let args = text.substring(with: m.range(at: 2))
        func field(_ key: String) -> String? {
          guard
            let range = args.range(
              of: #"(?:^|\s)"# + key + #"\s*=\s*["']?([\w-]+)"#, options: .regularExpression)
          else { return nil }
          return args[range].split(separator: "=").last.map {
            String($0).trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
          }
        }
        let key =
          field("id")
          ?? String(args.prefix { !$0.isWhitespace }).trimmingCharacters(
            in: CharacterSet(charactersIn: "\"'"))
        raw =
          text.substring(with: m.range(at: 1)).hasPrefix("youtube")
          ? "https://youtu.be/" + key + "?start=" + (field("start") ?? "0")
          : "https://x.com/i/status/" + key
      }
      if let embed = parse(raw.replacingOccurrences(of: "&amp;", with: "&")),
        seen.insert(embed).inserted
      {
        result.append(embed)
      }
    }
    return result
  }

  var html: String {
    let content =
      video
      ? #"<iframe width="100%" height="100%" allow="fullscreen; encrypted-media; picture-in-picture" src="https://www.youtube-nocookie.com/embed/\#(key)?start=\#(start)" allowfullscreen></iframe>"#
      : #"<div id="tweet"></div><script src="https://platform.twitter.com/widgets.js"></script><script>twttr.widgets.createTweet('\#(key)',document.getElementById('tweet'),{dnt:true,align:'center',theme:matchMedia('(prefers-color-scheme: dark)').matches?'dark':'light'})</script>"#
    return """
      <!doctype html><meta charset="utf-8"><meta name="color-scheme" content="light dark">
      <style>html,body{height:100%;margin:0}iframe{display:block;border:0}</style>\(content)
      """
  }
}

struct EmbedPlayer: NSViewRepresentable {
  let embed: PreviewEmbed
  final class Delegate: NSObject, WKNavigationDelegate {
    func webView(
      _ web: WKWebView, decidePolicyFor action: WKNavigationAction,
      decisionHandler: @escaping (WKNavigationActionPolicy) -> Void
    ) {
      guard let frame = action.targetFrame, let url = action.request.url,
        action.navigationType == .other
      else {
        decisionHandler(.cancel)
        return
      }
      if frame.isMainFrame {
        decisionHandler(
          url.absoluteString == "https://writewithfold.com/" || url.absoluteString == "about:blank"
            ? .allow : .cancel)
        return
      }
      let hosts = [
        "www.youtube-nocookie.com", "platform.twitter.com", "platform.x.com",
        "syndication.twitter.com",
      ]
      decisionHandler(
        url.absoluteString == "about:blank"
          || (url.scheme == "https" && hosts.contains(url.host ?? "")) ? .allow : .cancel)
    }
  }
  func makeCoordinator() -> Delegate { Delegate() }
  static func makeWeb(_ delegate: Delegate, _ embed: PreviewEmbed) -> WKWebView {
    let config = WKWebViewConfiguration()
    config.websiteDataStore = .nonPersistent()
    let web = WKWebView(frame: NSRect(x: 0, y: 0, width: 560, height: 500), configuration: config)
    web.navigationDelegate = delegate
    web.loadHTMLString(embed.html, baseURL: URL(string: "https://writewithfold.com/"))
    return web
  }
  func makeNSView(context: Context) -> WKWebView { Self.makeWeb(context.coordinator, embed) }
  func updateNSView(_ web: WKWebView, context: Context) {}
  static func dismantleNSView(_ web: WKWebView, coordinator: Delegate) {
    web.pauseAllMediaPlayback()
    web.stopLoading()
  }
}

struct EmbedViewer: View {
  let items: [PreviewEmbed]
  @State private var selected: PreviewEmbed?
  init(items: [PreviewEmbed], initial: PreviewEmbed? = nil) {
    self.items = items
    _selected = State(initialValue: initial)
  }
  @Environment(\.dismiss) private var dismiss
  var body: some View {
    VStack(spacing: 12) {
      HStack {
        Text("Preview embeds").font(.headline)
        Spacer()
        Button("Done") { dismiss() }.buttonStyle(.foldPrimary).keyboardShortcut(.cancelAction)
      }
      if let selected {
        EmbedPlayer(embed: selected).id(selected).frame(maxWidth: .infinity, maxHeight: .infinity)
        HStack {
          Button("All embeds") { self.selected = nil }.buttonStyle(.plain)
          Spacer()
          Link(
            "Open on " + (selected.video ? "YouTube" : "X") + " ↗",
            destination: URL(string: selected.link)!)
        }
      } else {
        Text("Choose an embed to load it from X or YouTube. Fold keeps your draft private.")
          .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
        ScrollView {
          VStack(spacing: 8) {
            ForEach(items) { item in
              Button {
                selected = item
              } label: {
                HStack {
                  Image(systemName: item.video ? "play.rectangle" : "quote.bubble")
                  Text(item.name).bold()
                  Spacer()
                  Text(item.key).foregroundStyle(.secondary)
                  if item.start > 0 { Text("\(item.start)s") }
                  Image(systemName: "chevron.right")
                }.padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 9))
              }.buttonStyle(.plain).actionPointer()
            }
          }
        }
      }
    }.padding(18).frame(
      width: 600, height: selected == nil ? 280 : selected?.video == true ? 430 : 590)
  }
}
