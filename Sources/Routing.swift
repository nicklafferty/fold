import Foundation

enum WritingTask: String, CaseIterable, Codable {
  case general = "Question"
  case proof = "Proofread"
  case edit = "Polish"
  case voice = "Voice"
  case review = "Review"
  case seo = "Search"
  case social = "Social"
  static func detect(_ request: String, rewrite: Bool) -> Self {
    let s = request.lowercased()
    func has(_ pattern: String) -> Bool {
      s.range(of: "\\b(" + pattern + ")\\b", options: .regularExpression) != nil
    }
    if has("typos?|spelling|grammar|proofread(ing)?|punctuation|commas?|misspellings?") {
      return .proof
    }
    if has("passive voice|active voice") { return .edit }
    if has("seo|aeo|slug|meta description|search intent|internal links?|title tag") { return .seo }
    if has("linkedin|tweet|social post|twitter") { return .social }
    if has(
      "voice|sound(s)? like (me|us)|personal essay|newsletter|in my style|first person|my tone")
    {
      return .voice
    }
    if has(
      "review|critique|feedback|repeat each other|next step clear|main point|evidence|claims?|structure|audit|lose the reader|fact.check|what.s missing|flow"
    ) {
      return .review
    }
    if rewrite
      || has(
        "write|rewrite|draft|edit|tighten|improve|cut|trim|clearer|clarify|polish|shorten|rephrase|simplify|slop|less ai|clean up|punchier"
      )
    {
      return .edit
    }
    return .general
  }
  var advice: String {
    switch self {
    case .general: return "Ask a specific question. Quote a passage with ⌘K for a closer read."
    case .proof:
      return "Keep changes limited to spelling, grammar and punctuation unless asked otherwise."
    case .edit:
      return "Keep strong lines intact. Edit for clarity and preserve the author’s meaning."
    case .voice: return "Match the author’s cadence using the supplied writing as evidence."
    case .review: return "Point to exact passages and explain the smallest useful change."
    case .seo: return "Consider search intent and evidence. Never invent links or rankings."
    case .social:
      return "Adapt the format for the requested channel while keeping factual claims intact."
    }
  }
}

enum Audience: String, CaseIterable, Codable {
  case neutral = "General"
  case personal = "Personal blog"
  case community = "Community"
  case professional = "Professional"
  var brief: String {
    switch self {
    case .neutral: return ""
    case .personal:
      return
        "Write for a personal blog. Keep the author's first-hand experience and specific details."
    case .community:
      return "Write to a fellow community member. Make the benefit, logistics and next step clear."
    case .professional:
      return "Write for a professional reader. Separate evidence, inference and recommendations."
    }
  }
}
struct SiteRules: Codable, Equatable {
  var audience: Audience = .neutral
  var learned: String?
  var ruleSources: [String]?
  var useLearned: Bool?
  func lessons(_ task: WritingTask) -> String? {
    guard useLearned == true, [WritingTask.edit, .voice, .social].contains(task),
      let text = learned, !text.isEmpty
    else { return nil }
    return text
  }
  var voiceProfile: String?
  var useProfile: Bool?
  var voiceSamples: [String]?
  func profile(_ task: WritingTask) -> String? {
    guard useProfile == true, [WritingTask.edit, .voice, .social].contains(task),
      let text = voiceProfile, !text.isEmpty
    else { return nil }
    return text
  }
  var brief = ""
  var assignments: [String: String] = [:]
}
struct GuidePlan {
  var blocks: [String] = []
  var reasons: [String] = []
  var skipped: [String] = []
  var remaining = 4200
}
extension PromptSettings {
  func rules(_ site: Site) -> SiteRules {
    if let saved = profiles?[site.slug] { return saved }
    switch site.slug {
    case "nicklafferty/Lafferty.co-v2": return SiteRules(audience: .personal)
    case "Growth-Circuit/growth-circuit": return SiteRules(audience: .community)
    default: return SiteRules()
    }
  }
  mutating func update(_ site: Site, _ change: (inout SiteRules) -> Void) {
    var profile = rules(site)
    change(&profile)
    if profiles == nil { profiles = [:] }
    profiles?[site.slug] = profile
  }
  func policy(_ file: WritingFile, _ site: Site) -> String {
    if let value = rules(site).assignments[file.id] { return value }
    if !site.legacy || !enabled.contains(file.id) { return "Off" }
    return file.enabled ? "Auto" : "Always"
  }
  func plan(_ site: Site, task: WritingTask, request: String) throws -> GuidePlan {
    var result = GuidePlan()
    let audience = rules(site).audience
    let personal = audience == .personal
    let inputs = files(site)
    let auto = adaptive != false
    let longForm =
      request.range(
        of: #"(?i)\b(essay|newsletter|personal|story|memoir|cadence)\b"#,
        options: .regularExpression) != nil
    for file in inputs {
      let rule = policy(file, site)
      guard rule != "Off" else { continue }
      let automatic = rule == "Auto" && auto
      if rule != "Always" && rule != "Auto" && rule != task.rawValue { continue }
      let id = file.id
      if id == "nick",
        inputs.contains(where: {
          $0.id == "global" && ["Always", task.rawValue].contains(policy($0, site))
        })
      {
        continue
      }
      var reason =
        rule == "Always" || !auto ? "Always included" : "Selected for " + task.rawValue.lowercased()
      var excerpt: (String) -> String = { $0 }
      if automatic {
        switch (id, task) {
        case ("seo", .seo):
          reason = "Search intent and metadata"
          excerpt = { text in
            text.components(separatedBy: "\n").filter {
              $0.hasPrefix("- **Search-intent") || $0.hasPrefix("- **Prevent keyword")
                || $0.hasPrefix("- **Tight, synced")
            }.joined(separator: "\n")
          }
        case ("voice", .voice), ("voice", .edit):
          guard personal && !longForm else { continue }
          reason = "Personal blog openings and voice"
          excerpt = { text in
            let guide = text.components(separatedBy: "## NickLafferty.com blog openings").last ?? ""
            return guide.components(separatedBy: "## After drafting")[0].components(
              separatedBy: "\n"
            ).filter { !$0.hasPrefix("For personal blog posts") }.joined(separator: "\n")
          }
        case ("samples", .voice):
          guard personal else { continue }
          reason = "Cadence examples"
          excerpt = { $0.components(separatedBy: "\n\n").prefix(4).joined(separator: "\n\n") }
        case ("formats", .voice), ("formats", .edit), ("formats", .social), ("formats", .review):
          let key =
            task == .social
            ? "LinkedIn"
            : audience == .community
              ? "Growth Circuit" : audience == .professional ? "Professional articles" : ""
          guard !key.isEmpty else { continue }
          reason = key + " guidance"
          excerpt = { $0.components(separatedBy: "\n").first { $0.hasPrefix("- " + key) } ?? "" }
        case ("nick", .voice), ("nick", .social):
          guard personal || task == .social else { continue }
          reason = "Author’s sentence style"
          excerpt = { text in
            let part = text.components(separatedBy: "## Sentence habits")
            return part.count > 1 ? part[1].components(separatedBy: "\n## ")[0] : ""
          }
        case ("clarity", .edit):
          reason = "Editing principles"
          excerpt = { text in
            text.components(separatedBy: "\n").filter { $0.hasPrefix("- **") }.prefix(4).joined(
              separator: "\n")
          }
        case ("check", .review):
          reason = "Clarity checks"
          excerpt = {
            $0.components(separatedBy: "\n").filter { $0.first?.isNumber == true }.prefix(4).joined(
              separator: "\n")
          }
        case ("review", .review):
          reason = "Editorial review rubric"
          excerpt = {
            $0.components(separatedBy: "\n").filter { $0.first?.isNumber == true }.joined(
              separator: "\n")
          }
        default: continue
        }
      }
      do {
        let text = excerpt(try file.read()).trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty {
          result.skipped.append(file.name + " · no matching section")
          continue
        }
        let block = "## " + file.name + "\n" + text
        if automatic {
          guard block.count <= result.remaining else {
            result.skipped.append(file.name + " · guide limit")
            continue
          }
          result.remaining -= block.count
        }
        result.blocks.append(block)
        result.reasons.append(file.name + " · " + reason)
      } catch {
        if automatic {
          result.skipped.append(file.name + " · unavailable")
          continue
        }
        throw Failure(
          "Could not load " + file.name + ". Check Writing Settings or turn off this file.")
      }
    }
    return result
  }
}

extension GuidePlan {
  func tip(_ task: WritingTask) -> String {
    let chars = blocks.reduce(0) { $0 + $1.count }
    let start =
      "\(task.rawValue) · \(blocks.count) guide\(blocks.count == 1 ? "" : "s") · \(chars.formatted()) characters. "
    if task == .proof || task == .general {
      return start + "Start with just the passage. Usually no skills are needed."
    }
    if chars > 4200 || blocks.count > 2 {
      return start
        + "Try one or two guides under 4,200 characters combined. Turn off extras or assign them to a specific task."
    }
    return start
      + "Start with one short guide. Add a second only for a specific need, like formatting."
  }
}

// This only selects a visible composer mode. Sending still requires a user action.
enum ImageIntent {
  static func matches(_ request: String, imageOnly: Bool) -> Bool {
    let s = request.lowercased().replacingOccurrences(of: "’", with: "'")
    func has(_ pattern: String) -> Bool {
      s.range(of: "\\b(" + pattern + ")\\b", options: .regularExpression) != nil
    }
    guard !has("alt[ -]?text|caption|markdown|file ?name|url|path|paragraph|article|post title|sentence|surrounding|don't|do not|without changing|should i|how (do|can|would) i|suggest|explain|feedback"),
          has("change|replace|edit|update|redraw|redo|regenerate|recreate|remake|resize|crop|remove|swap|fix|rewrite|recolor|make|adjust|rename|move|add|shorten|rotate|rpleace")
    else { return false }
    if has("chart|graph|diagram|image|picture|photo|screenshot|illustration|graphic|plot|infographic|axis|legend") { return true }
    return imageOnly && has("headline|title|background|label|labels|color|colors|font|logo|subtitle|text|this|it")
  }
}
