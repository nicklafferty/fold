import Foundation

enum PassageContext: String, CaseIterable {
  case selection = "Selection"
  case nearby = "Nearby"
  case full = "Full post"

  var guidance: String {
    switch self {
    case .selection: return "For typos or precise fixes. Only the quoted passages from the draft."
    case .nearby: return "For edits and Evals. Adds a nearby heading and up to 500 characters on each side of the first selection."
    case .full: return "For structure or consistency across sections. Sends the entire post body."
    }
  }
}

extension PromptSettings {
  // Retain the existing Full post preference when opening older settings.
  var passageContext: PassageContext {
    get { full ? .full : nearby == false ? .selection : .nearby }
    set { full = newValue == .full; nearby = newValue == .nearby }
  }
}

extension Quote {
  // Never relocate a stale selection by searching for similar words.
  func surroundings(in body: String) -> String? {
    guard !text.isEmpty, matches(body), let span = Range(range, in: body) else { return nil }
    let left = body[..<span.lowerBound]
    let right = body[span.upperBound...]
    func paragraph(_ fragment: Substring, before: Bool) -> String {
      let sample = before ? fragment.suffix(500) : fragment.prefix(500)
      let trimmed = sample.trimmingCharacters(in: .whitespacesAndNewlines)
      let lines = trimmed.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
      func prose(_ line: Substring) -> Bool {
        let s = line.trimmingCharacters(in: .whitespaces)
        return !s.isEmpty && !s.hasPrefix("#") && !s.hasPrefix("```") && !s.hasPrefix("~~~")
      }
      if before { return lines.reversed().prefix(while: prose).reversed().joined(separator: "\n") }
      return lines.prefix(while: prose).joined(separator: "\n")
    }
    var parts = [String]()
    let window = left.suffix(8000)
    let lines = window.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    let heading = lines.dropLast().dropFirst(window.startIndex == left.startIndex ? 0 : 1).last { line in
      let hashes = line.prefix { $0 == "#" }.count
      return (1...6).contains(hashes) && line.dropFirst(hashes).first == " "
    }
    if let heading { parts.append("Section: " + heading.prefix(120)) }
    let before = paragraph(left, before: true)
    let after = paragraph(right, before: false)
    if !before.isEmpty { parts.append("Before: " + before) }
    if !after.isEmpty { parts.append("After: " + after) }
    return parts.isEmpty ? nil : parts.joined(separator: "\n")
  }
}
