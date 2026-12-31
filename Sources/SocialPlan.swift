import Foundation

enum ShareNetwork: String, Codable, CaseIterable {
  case x = "X"
  case linkedin = "LinkedIn"
  var limit: Int { self == .x ? 280 : 3000 }
  init?(service: String) {
    switch service.lowercased() {
    case "twitter", "x": self = .x
    case "linkedin": self = .linkedin
    default: return nil
    }
  }
}

struct SocialChart: Codable, Equatable {
  struct Bar: Codable, Equatable {
    var name: String
    var value: Double
  }
  var title: String
  var bars: [Bar]
  var percent: Bool
  var description: String {
    title + ". "
      + bars.map { $0.name + " " + $0.value.formatted() + (percent ? "%" : "") }.joined(
        separator: ", ")
  }

  // Accept one consistent unit and never silently drop rows or guess a denominator.
  static func parse(_ text: String) -> Self? {
    let lines = text.split(whereSeparator: \.isNewline).map {
      String($0).trimmingCharacters(in: .whitespaces)
    }
    guard let title = lines.first, !title.isEmpty, (3...7).contains(lines.count) else { return nil }
    var bars: [Bar] = []
    let percent = lines[1].hasSuffix("%")
    for line in lines.dropFirst() {
      guard let split = line.lastIndex(of: "|") else { return nil }
      let name = line[..<split].trimmingCharacters(in: .whitespaces)
      var number = line[line.index(after: split)...].trimmingCharacters(in: .whitespaces)
      guard !name.isEmpty, number.hasSuffix("%") == percent else { return nil }
      if percent { number.removeLast() }
      guard let value = Double(number), value.isFinite, value >= 0 else { return nil }
      bars.append(Bar(name: name, value: value))
    }
    guard bars.contains(where: { $0.value > 0 }) else { return nil }
    return Self(title: title, bars: bars, percent: percent)
  }

  static func table(_ body: String) -> String {
    let lines = body.components(separatedBy: .newlines)
    func cells(_ line: String) -> [String] {
      line.trimmingCharacters(in: CharacterSet(charactersIn: " |\t")).components(separatedBy: "|")
        .map { $0.trimmingCharacters(in: .whitespaces) }
    }
    for i in lines.indices where lines[i].contains("|") && i + 3 < lines.count {
      let header = cells(lines[i])
      let separator = cells(lines[i + 1])
      guard header.count == 2, separator.count == 2,
        separator.allSatisfy({ $0.range(of: "^:?-{3,}:?$", options: .regularExpression) != nil })
      else { continue }
      let rows = lines.dropFirst(i + 2).prefix(7).prefix(while: { $0.contains("|") }).map(cells)
      guard rows.allSatisfy({ $0.count == 2 }) else { continue }
      let text = ([header[1] + " by " + header[0]] + rows.map { $0.joined(separator: " | ") })
        .joined(separator: "\n")
      if parse(text) != nil { return text }
    }
    return ""
  }
}

struct ShareDraft: Identifiable, Codable, Equatable {
  var id = UUID()
  var network: ShareNetwork
  var angle: String
  var copy: String
  var date: Date
  var thread: Bool?
  var graphic: UUID?
  var alt: String?
  var includeLink = true
  var channel: BufferChannel?
  var chart = ""
  var attach = false
  var imageURL = ""
  var pending = false
  var sentText: String?
  var previous: String?
  var receipt: BufferReceipt?
  var locked: Bool { pending || receipt != nil }
  func message(_ link: String) -> String {
    copy.trimmingCharacters(in: .whitespacesAndNewlines)
      + (includeLink && !link.isEmpty ? "\n\n" + link : "")
  }
  var isThread: Bool { network == .x && thread == true }
  var parts: [String] {
    guard isThread else { return [copy] }
    return copy.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n---\n").map
    { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
  }
  func messages(_ link: String) -> [String] {
    var texts = parts
    if includeLink && !link.isEmpty { texts[texts.count - 1] += "\n\n" + link }
    return texts
  }
  func count(_ link: String) -> Int {
    if network == .linkedin { return message(link).count }
    return messages(link).map {
      $0.replacingOccurrences(
        of: #"https?://\S+"#, with: String(repeating: "x", count: 23), options: .regularExpression
      ).count
    }.max() ?? 0
  }
  func problem(_ plan: SocialPlan) -> String? {
    if locked { return "Check this post in Buffer before sending again." }
    if !plan.live { return "Confirm the article is live first." }
    if includeLink && SocialPlan.web(plan.link) == nil { return "Enter the public article URL." }
    if copy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Write a post first." }
    if isThread {
      if parts.count < 2 || parts.contains("") {
        return "Separate at least two posts with --- on its own line."
      }
      if attach || graphic != nil || !imageURL.isEmpty {
        return "Remove media before scheduling a text thread."
      }
    }
    if count(plan.link) > network.limit { return "Shorten the post before scheduling." }
    if attach && SocialChart.parse(chart) == nil { return "Check the chart data." }
    if !attach && !imageURL.isEmpty && SocialPlan.web(imageURL) == nil {
      return "Enter a public HTTPS image URL."
    }
    if channel?.network != network { return "Choose a Buffer channel." }
    return nil
  }
}

struct SocialPlan: Codable, Equatable {
  var link: String
  var source: String
  var reviewed = false
  var live = false
  var goal: String?
  var graphicStyle: String?
  var picks: [SocialPick]?
  var checkedLink: String?
  var manualLive: Bool?
  var manualReview: Bool?
  var inferredReview: Bool?
  var items: [ShareDraft] = []
  var totals: String {
    let metrics = items.compactMap { $0.receipt?.metrics }
    return ["impressions", "clicks", "comments"].compactMap { key -> String? in
      let values = metrics.compactMap { $0[key] }
      return values.isEmpty ? nil : values.reduce(0, +).formatted() + " " + key
    }.joined(separator: " · ")
  }
  static func web(_ string: String) -> URL? {
    guard let url = URL(string: string), url.scheme == "https", url.host?.isEmpty == false,
      url.user == nil, url.password == nil, !string.contains(where: \.isWhitespace)
    else { return nil }
    return url
  }
  static func file(_ site: Site, _ post: Post) -> String {
    "Social/"
      + AuditDB.key(
        [site.repo.standardizedFileURL.path, site.slug, site.branch, post.path].joined(
          separator: "\u{0}")) + ".json"
  }
  static func load(_ store: Store, _ site: Site, _ post: Post) throws -> SocialPlan {
    let url = store.root.appendingPathComponent(file(site, post))
    let hash = AuditDB.key(post.text)
    guard FileManager.default.fileExists(atPath: url.path) else {
      return Self(link: PostTitle.address(post, site: site)?.absoluteString ?? "", source: hash)
    }
    var plan = try JSONDecoder().decode(Self.self, from: Data(contentsOf: url))
    if plan.source != hash {
      plan.source = hash
      plan.reviewed = false
      plan.live = false
      plan.manualLive = nil
      plan.manualReview = nil
      plan.inferredReview = nil
    }
    return plan
  }
  static func suggestions(_ post: Post) -> [String] {
    var fenced = false
    var lines: [String] = []
    for raw in post.body.components(separatedBy: .newlines) {
      let line = raw.trimmingCharacters(in: .whitespaces)
      if line.hasPrefix("```") || line.hasPrefix("~~~") {
        fenced.toggle()
        continue
      }
      guard !fenced, let first = line.first, !"#!<|{".contains(first), !line.contains("|") else {
        continue
      }
      let clean = line.replacingOccurrences(
        of: #"\[([^\]]+)\]\([^)]+\)"#, with: "$1", options: .regularExpression
      )
      .replacingOccurrences(of: "**", with: "")
      if clean.count > 24 { lines.append(clean) }
    }
    return lines
  }
  static func images(_ body: String) -> [String] {
    body.matches(of: #/!\[[^\]]*\]\((https:\/\/[^\s)]+)/#).map { String($0.1) }
  }
  static func scaffold(_ post: Post, now: Date = Date(), calendar: Calendar = .current)
    -> [ShareDraft]
  {
    let lines = suggestions(post)
    let lead = lines.first ?? post.title
    var finding =
      lines.first(where: {
        $0.contains("%") || $0.contains(" of ") && $0.contains(where: \.isNumber)
      }) ?? lines.first(where: { $0.contains(where: \.isNumber) }) ?? lead
    if let i = lines.firstIndex(of: finding), i > 0,
      finding.range(
        of: #"(?i)^(?:they|this|that|these|those|it)\b|\bof (?:them|those)\b"#,
        options: .regularExpression) != nil
    {
      finding = lines[i - 1] + " " + finding
    }
    let takeaway = lines.last ?? post.title
    let start =
      calendar.nextDate(
        after: now, matching: DateComponents(hour: 9, minute: 0), matchingPolicy: .nextTime)
      ?? now.addingTimeInterval(86400)
    func slot(_ days: Int) -> Date {
      calendar.date(byAdding: .day, value: days, to: start) ?? start
    }
    let chart = SocialChart.table(post.body)
    return [
      ShareDraft(network: .x, angle: "Lead with the finding", copy: finding, date: start),
      ShareDraft(
        network: .linkedin, angle: "Tell the story",
        copy: lead + (lead == takeaway ? "" : "\n\n" + takeaway), date: slot(1)),
      ShareDraft(
        network: .x, angle: chart.isEmpty ? "Share a takeaway" : "Share one chart",
        copy: chart.isEmpty ? takeaway : (SocialChart.parse(chart)?.description ?? finding),
        date: slot(3), chart: chart, attach: !chart.isEmpty),
      ShareDraft(
        network: .linkedin, angle: "Start a discussion",
        copy: takeaway + "\n\nWhat’s worked for you?", date: slot(6)),
    ]
  }
}

enum SocialSection: String, CaseIterable {
  case drafts = "Drafts"
  case queue = "Queue"
  case sent = "Sent"
  case attention = "Check"
  case insights = "Insights"
}

extension ShareDraft {
  var section: SocialSection {
    switch receipt?.status.lowercased() {
    case "sent": return .sent
    case "scheduled", "sending": return .queue
    case nil where !pending: return .drafts
    default: return .attention
    }
  }
}

extension SocialPlan {
  func stages(written: Bool) -> [Bool] {
    [
      written, reviewed, live,
      items.contains { !$0.copy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty },
      items.contains { $0.section == .sent },
    ]
  }
}

struct SocialInsights {
  struct Entry: Identifiable {
    let title: String
    let draft: ShareDraft
    var id: String { draft.receipt!.id }
  }
  let entries: [Entry]
  init(_ articles: [(String, [ShareDraft])], network: ShareNetwork? = nil) {
    var seen = Set<String>()
    entries = articles.flatMap { title, drafts in
      drafts.compactMap { draft -> Entry? in
        guard draft.section == .sent, let id = draft.receipt?.id,
          network == nil || network == draft.network, seen.insert(id).inserted
        else { return nil }
        return Entry(title: title, draft: draft)
      }
    }
  }
  func ranked(_ key: String) -> [(Entry, Double)] {
    entries.compactMap { entry in
      entry.draft.receipt?.metrics[key].map { (entry, $0) }
    }.sorted { $0.1 > $1.1 }
  }
  func total(_ key: String) -> Double? {
    let rows = ranked(key)
    return rows.isEmpty ? nil : rows.reduce(0) { $0 + $1.1 }
  }
}
