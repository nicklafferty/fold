import Foundation

struct Subheading {
  let text: String
  private let range: NSRange

  // Only accept single-line top-level scalars. Leave nested fields and block syntax to Source.
  private static let fields = try! NSRegularExpression(
    pattern: #"(?m)^(layout|description|subtitle|subheading|dek)[ \t]*([:=])[ \t]*("(?:[^"\\\r\n]|\\.)*"|'(?:[^'\r\n]|'')*'|[^\s"'#>|\[\{&*!][^\r\n]*?)[ \t]*(?:[ \t]+#[^\r\n]*)?\r?$"#)

  init?(_ post: Post, site: Site) {
    guard !site.personal, !post.meta.isEmpty else { return nil }
    let toml = post.meta.hasPrefix("+++")
    let ns = post.meta as NSString
    var values: [String: (String, NSRange)] = [:]
    var end = ns.length
    if toml, let table = post.meta.range(of: #"(?m)^\s*\["#, options: .regularExpression) {
      end = NSRange(table, in: post.meta).location
    }
    for match in Self.fields.matches(in: post.meta, range: NSRange(location: 0, length: end)) {
      guard ns.substring(with: match.range(at: 2)) == (toml ? "=" : ":") else { continue }
      let key = ns.substring(with: match.range(at: 1))
      let r = match.range(at: 3)
      let raw = ns.substring(with: r)
      let value: String
      if raw.hasPrefix("\"") {
        guard let decoded = try? JSONDecoder().decode(String.self, from: Data(raw.utf8)) else { continue }
        value = decoded
      } else if raw.hasPrefix("'") {
        value = String(raw.dropFirst().dropLast()).replacingOccurrences(of: "''", with: "'")
      } else {
        let rest = ns.substring(from: NSMaxRange(match.range))
        if rest.hasPrefix("\n ") || rest.hasPrefix("\r\n ") { continue }
        value = raw
      }
      values[key] = (value, r)
    }
    let field: (String, NSRange)?
    if site.growth {
      guard site.isArticle(post.path), values["layout"]?.0 == "river" else { return nil }
      field = values["description"]
    } else {
      field = values["subtitle"] ?? values["subheading"] ?? values["dek"]
    }
    guard let field else { return nil }
    text = field.0
    range = field.1
  }

  func replacing(in post: Post, with value: String) -> String {
    let quoted = String(decoding: try! JSONEncoder().encode(value), as: UTF8.self)
      .replacingOccurrences(of: "\\/", with: "/")
    return (post.meta as NSString).replacingCharacters(in: range, with: quoted) + post.body
  }
}

extension Model {
  func editSubheading(_ value: String) {
    let current = post
    guard let field = Subheading(current, site: site), field.text != value else { return }
    let text = field.replacing(in: current, with: value)
    prefix = Post(current.path, text).meta
    edit(text)
  }
}
