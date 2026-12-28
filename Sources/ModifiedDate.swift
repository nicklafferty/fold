import Foundation

enum ModifiedDate {
  static func today(_ now: Date = Date()) -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.dateFormat = "yyyy-MM-dd"
    return format.string(from: now)
  }

  // Only the two known blog schemas. Never serialize the entire front matter.
  static func stamp(_ text: String, base: String, site: Site, path: String,
                    day: String = today()) -> String {
    guard site.personal || site.growth, path.hasPrefix(site.root + "blog/"),
          !path.hasSuffix("/_index.md"), text != base else { return text }
    let key = site.personal ? "lastmod" : "updatedDate"
    let published = site.personal ? "date" : "publishDate"
    func stamped(_ input: String) -> String {
      let post = Post(path, input)
      let toml = post.meta.hasPrefix("+++")
      guard !post.meta.isEmpty, !site.growth || !toml else { return input }
      let newline = post.meta.hasPrefix("+++\r\n") || post.meta.hasPrefix("---\r\n") ? "\r\n" : "\n"
      var lines = post.meta.components(separatedBy: newline)
      let separator: Character = toml ? "=" : ":"
      func field(_ name: String) -> Int? {
        for i in lines.indices.dropFirst() {
          let line = lines[i]
          if toml && line.hasPrefix("[") { break }
          guard let split = line.firstIndex(of: separator), line.hasPrefix(name),
            line[..<split].trimmingCharacters(in: .whitespaces) == name else { continue }
          return i
        }
        return nil
      }
      let date = max(day, post.date)
      if let i = field(key), let split = lines[i].firstIndex(of: separator) {
        let line = lines[i]
        let start = line.index(after: split)
        let value = line[start...].prefix { $0 != "#" }.trimmingCharacters(in: .whitespaces)
        let quote = value.hasPrefix("\"") ? "\"" : value.hasPrefix("'") ? "'" : ""
        let replacement = quote + date + quote
        if !value.isEmpty, let range = line.range(of: value, range: start..<line.endIndex) {
          lines[i].replaceSubrange(range, with: replacement)
        } else {
          lines[i].insert(contentsOf: " " + replacement + " ", at: start)
        }
      } else if let i = field(published) {
        lines.insert(toml ? "\(key) = \"\(date)\"" : "\(key): \(date)", at: i + 1)
      } else { return input }
      return lines.joined(separator: newline) + post.body
    }
    let result = stamped(text)
    // Undoing the last substantive edit should also remove the automatic date change.
    if !base.isEmpty, result.utf8.elementsEqual(stamped(base).utf8) { return base }
    return result
  }
}
