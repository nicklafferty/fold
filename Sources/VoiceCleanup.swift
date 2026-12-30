import CryptoKit
import SwiftUI

/// English editing cues, never an authorship score. Offsets use TextKit's UTF-16 coordinates.
struct VoiceCleanup: Identifiable, Sendable {
  let id = UUID()
  let session: UUID
  let body: String
  let lines: [Line]
  let originals: [Int: String]

  struct Hit: Sendable {
    let range: NSRange
    let replacement: String?
    let why: String
  }

  // Match whole constructions. Single words like "significant" and "robust" have precise uses.
  private static let plain = [
    "delve into": "explore", "delves into": "explores", "delving into": "exploring",
    "delve deeper into": "look more closely at", "take a deep dive into": "explore",
    "dive deep into": "explore",
    "in the realm of": "in",
    "a myriad of": "many", "a plethora of": "many", "a multitude of": "many",
    "a diverse array of": "a range of", "a wide array of": "a range of",
    "a comprehensive overview of": "an overview of",
    "harness the power of": "use", "harnessing the power of": "using",
    "leverage the power of": "use", "leveraging the power of": "using",
    "in an effort to": "to", "in a bid to": "to",
    "in the ever-evolving world of": "in",
    "in the ever-changing landscape of": "in", "in the ever-evolving landscape of": "in",
    "in today's fast-paced world of": "in", "in today's digital landscape of": "in",
    "has the capacity to": "can", "in order to": "to", "due to the fact that": "because",
    "in the event that": "if", "at this point in time": "now",
    "in spite of the fact that": "although", "for the purpose of": "for",
    "each and every": "each", "make use of": "use", "utilize": "use",
    "utilizing": "using", "utilizes": "uses", "facilitate the creation of": "help create",
  ]
  private static let lead = #"(?:(?:It(?: is|['’]s) (?:worth (?:noting|mentioning|remembering|pointing out)|(?:important|essential|crucial|interesting) to (?:note|remember|mention|understand|recognize))|The (?:fact of the matter|reality|truth) is|It goes without saying) that|(?:In today['’]s (?:digital age|(?:fast[- ]paced|ever[- ]evolving|rapidly changing|ever[- ]changing) (?:digital )?(?:world|landscape))|At the end of the day|In conclusion|To sum (?:it |things )?up|In summary|In a nutshell|Without further ado|As we all know|Needless to say|Put simply|To put it simply|When all is said and done|As a matter of fact|First and foremost|At its core|In essence|All things considered),) +(?=[A-Za-z0-9])"#
  private static let notes = Preflight.notes.map { ($0.0.pattern, $0.1) } + [
    (#"\b(?:an unwavering commitment|a stark reminder|an indelible mark|a (?:deeper|nuanced) understanding|(?:the )?complex interplay|(?:provides?|offers?) valuable insights?|a (?:significant|key) role in shaping)\b"#,
     "What did you learn or see firsthand? Give one detail."),
    (#"\b(?:a rich tapestry of|a testament to|a beacon of|a shining example of|a paradigm shift|a pivotal role|a cornerstone of|at the forefront of|redefines? what['’]s possible|ushers? in a new era|a new era of)\b"#,
     "Name the change. What could someone do afterward?"),
    (#"\b(?:seamlessly (?:integrates?|blends?|combines?)|frictionless experience|unlock(?:ing)? (?:new possibilities|the power of|your (?:full )?potential)|(?:cutting[- ]edge|state[- ]of[- ]the[- ]art|next[- ]generation|innovative|scalable|holistic) (?:tools?|solutions?|approach|technology|platforms?)|drive meaningful (?:impact|change)|actionable insights|empower(?:s|ing)? (?:businesses|teams|users) to)\b"#,
     "Show what the tool does with an example."),
    (#"\b(?:research (?:shows|suggests)|(?:some|many) experts (?:believe|say|suggest)|according to (?:recent studies|industry experts)|it is widely (?:believed|accepted))\b"#,
     "Which source? Give readers a name, date or link."),
    (#"\b(?:under(?:score|line)s?|highlights?|showcases?|emphasizes?|underscoring|highlighting|showcasing) (?:the |its )?(?:critical |growing )?(?:importance|significance|need|potential|power) of\b"#,
     "Let the evidence speak or explain the consequence."),
    (#"\b(?:here['’]s (?:the kicker|the thing|where it gets interesting)|let['’]s (?:unpack (?:this|that)|break (?:it|this) down|dive right in)|buckle up|look no further|the bottom line is|now more than ever|in an increasingly digital world|in the grand scheme of things)\b"#,
     "Try opening with the next concrete detail."),
    (#"\b(?:as an ai (?:language model|assistant)|as of my (?:last update|knowledge cutoff)|i hope this helps|let me know if you['’]d like me to)\b"#,
     "This sounds like a chat response. Does it belong in the post?"),
  ]
  // A single compiled pass with non-overlapping alternatives, most actionable first.
  private static let matcher: NSRegularExpression = {
    let phrases = plain.keys.sorted { $0.count > $1.count }.joined(separator: "|")
      .replacingOccurrences(of: "'", with: "['’]")
    let patterns = [#"(?:(?<=^)|(?<=[.!?] ))"# + lead, #"\b(?:"# + phrases + #")\b"#] + notes.map(\.0)
    // Test the word start once, before trying all alternatives. A comma can
    // also introduce a trailing editorial aside.
    let choices = patterns.map { pattern in
      let inner = pattern.hasPrefix(#"\b"#) ? String(pattern.dropFirst(2)) : pattern
      return "(" + inner + ")"
    }.joined(separator: "|")
    let prefix = #"(?:\b(?=[a-z])|(?=,))"#
    return try! NSRegularExpression(pattern: prefix + "(?:" + choices + ")",
                                    options: [.caseInsensitive, .anchorsMatchLines])
  }()

  // Skip structural lines and literal spans before generating any edits.
  private static let protected = try! NSRegularExpression(pattern:
    #"(?m)<!--(?s:.*?)(?:-->|\z)|^(?:[ \t]*(?:[#>]|\[|\||<(?!\!--)|\{\{|:::)|    |\t).*|\[[^\]\r\n]*\](?:\([^\r\n]*?\))?|`+[^`\r\n]*`+|“[^”]*”|"[^"]*"|‘[^’\r\n]*’|(?<!\w)'[^'\r\n]+'(?!\w)|<[^>\r\n]*>|\{\{.*?\}\}|(?i:https?://|www\.)\S+|(?<!\w)/\S+"#)
  private static let fence = try! NSRegularExpression(pattern: #"(?m)^[ \t]*(`{3,}|~{3,})(.*)$"#)

  static func phrase(_ value: String) -> String {
    value.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: .whitespaces)
  }

  static func filtered(_ hits: [Hit], in body: String, keeping kept: Set<String>?) -> [Hit] {
    guard let kept, !kept.isEmpty else { return hits }
    let text = body as NSString
    return hits.filter { !kept.contains(phrase(text.substring(with: $0.range))) }
  }

  // A named possessive already answers "which source?" for this particular cue.
  private static let namedSource = try! NSRegularExpression(
    pattern: #"\b\p{Lu}[\p{L}\p{M}\d.-]*['’]s[ \t]+\z"#)

  static let commonPhrases = (Array(plain.keys) + [
    "research shows", "research suggests", "studies show", "experts agree",
    "game-changer", "a testament to", "actionable insights", "in conclusion,",
    "at the end of the day,", "it's worth noting that", "here's the kicker",
  ]).sorted()

  // Compile once per library pass. User input is literal, even for C++ or a.b.
  static func customMatcher(_ phrases: Set<String>?) -> NSRegularExpression? {
    guard let phrases, !phrases.isEmpty else { return nil }
    let options = phrases.filter { !$0.isEmpty }.sorted { $0.count > $1.count }.map {
      NSRegularExpression.escapedPattern(for: $0).replacingOccurrences(of: "'", with: "['’]")
    }
    guard !options.isEmpty else { return nil }
    let custom = #"(?<!\w)(?:"# + options.joined(separator: "|") + #")(?!\w)"#
    return try? NSRegularExpression(pattern: "(" + custom + ")|" + matcher.pattern, options: matcher.options)
  }

  static func protectedRanges(_ body: String) -> [NSRange] {
    let text = body as NSString
    let full = NSRange(location: 0, length: text.length)
    var skip = protected.matches(in: body, range: full).map(\.range)
    var open: (String, Int)?
    for match in fence.matches(in: body, range: full) {
      let marker = text.substring(with: match.range(at: 1))
      if let (start, offset) = open {
        if marker.hasPrefix(start), text.substring(with: match.range(at: 2)).trimmingCharacters(in: .whitespaces).isEmpty {
          skip.append(NSRange(location: offset, length: NSMaxRange(match.range) - offset))
          open = nil
        }
      } else { open = (marker, match.range.location) }
    }
    if let (_, offset) = open { skip.append(NSRange(location: offset, length: text.length - offset)) }
    skip.sort { $0.location < $1.location }
    return skip
  }

  static func scan(_ body: String, custom: NSRegularExpression? = nil, excluding ranges: [NSRange]? = nil) -> [Hit] {
    let text = body as NSString
    let full = NSRange(location: 0, length: text.length)
    let matches = (custom ?? matcher).matches(in: body, range: full)
    guard !matches.isEmpty else { return [] }
    let skip = ranges ?? protectedRanges(body)
    var cursor = 0
    return matches.compactMap { match in
      let range = match.range
      guard text.rangeOfCharacter(from: .newlines, options: [], range: range).location == NSNotFound else { return nil }
      while cursor < skip.count && NSMaxRange(skip[cursor]) <= range.location { cursor += 1 }
      guard cursor == skip.count || skip[cursor].location >= NSMaxRange(range),
            Range(range, in: body) != nil else { return nil }
      let offset = custom == nil ? 0 : 1
      if custom != nil && match.range(at: 1).location != NSNotFound {
        return Hit(range: range, replacement: nil, why: "You added this phrase to your AI tells.")
      }
      if match.range(at: offset + 1).location != NSNotFound {
        return Hit(range: range, replacement: "", why: "Start with the point.")
      }
      if match.range(at: offset + 2).location != NSNotFound {
        let original = text.substring(with: range)
        guard original != original.uppercased(),
              let simple = plain[original.lowercased().replacingOccurrences(of: "’", with: "'")] else { return nil }
        return Hit(range: range, replacement: original.first?.isUppercase == true ? capitalized(simple) : simple,
                   why: "Use simpler wording.")
      }
      guard let index = notes.indices.first(where: { match.range(at: offset + $0 + 3).location != NSNotFound }) else { return nil }
      if text.substring(with: range).lowercased().hasPrefix("research ") {
        let length = min(100, range.location)
        let prefix = NSRange(location: range.location - length, length: length)
        if namedSource.firstMatch(in: body, range: prefix) != nil { return nil }
      }
      return Hit(range: range, replacement: nil, why: notes[index].1)
    }
  }

  static func capitalized(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

  struct Line: Identifiable, Sendable {
    var id: Int { range.location }
    let range: NSRange
    let original: String
    let hits: [Hit]
    func approved(_ edit: String, port: Int, client: Decider = .shared) async throws -> Bool {
      let answer = try await client.reviewChoice(port,
        "Original: \(original)\nRevision: \(edit)",
        "Choose accept only if the revision preserves facts, qualifiers, grammar, meaning and voice. When unsure choose keep.",
        ["accept", "keep"])
      return answer.label == "accept"
    }
    var proposed: String {
      let result = NSMutableString(string: original)
      for hit in hits.reversed() {
        guard let replacement = hit.replacement else { continue }
        let local = NSRange(location: hit.range.location - id, length: hit.range.length)
        result.replaceCharacters(in: local, with: replacement)
        if replacement.isEmpty && local.location < result.length {
          let next = result.rangeOfComposedCharacterSequence(at: local.location)
          result.replaceCharacters(in: next, with: result.substring(with: next).uppercased())
        }
      }
      return result as String
    }
  }

  init(session: UUID, body: String, hits: [Hit]) {
    self.session = session
    self.body = body
    let text = body as NSString
    var rows = [Line]()
    var i = 0
    while i < hits.count {
      var end = 0
      text.getLineStart(nil, end: nil, contentsEnd: &end, for: hits[i].range)
      let start = text.lineRange(for: hits[i].range).location
      let range = NSRange(location: start, length: end - start)
      let first = i
      while i < hits.count && hits[i].range.location < end { i += 1 }
      rows.append(Line(range: range, original: text.substring(with: range), hits: Array(hits[first..<i])))
    }
    lines = rows
    originals = Dictionary(uniqueKeysWithValues: rows.map { ($0.id, $0.original) })
  }

  func applying(_ edits: [Int: String]) -> String {
    let result = NSMutableString(string: body)
    for line in lines.reversed() {
      if let value = edits[line.id], !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        result.replaceCharacters(in: line.range, with: value)
      }
    }
    return result as String
  }
}

// Only final, explicit choices count. Keep counters separate from HighlightStyle
// so completing a review doesn't invalidate the library's scan cache.
struct TellHistory {
  static let threshold = 3
  private static let key = "fold.tellSkips.v1"
  let defaults: UserDefaults
  init(_ defaults: UserDefaults = .standard) { self.defaults = defaults }

  private func identifier(_ phrase: String) -> String {
    Data(SHA256.hash(data: Data(phrase.utf8))).base64EncodedString()
  }

  func reset(_ phrases: Set<String>) {
    guard !phrases.isEmpty, var counts = defaults.dictionary(forKey: Self.key) as? [String: Int] else { return }
    for phrase in phrases { counts.removeValue(forKey: identifier(phrase)) }
    defaults.set(counts, forKey: Self.key)
  }

  func finish(_ plan: VoiceCleanup, skipped: Set<Int>, applied: [Int: String]) -> [String] {
    let text = plan.body as NSString
    var kept = Set<String>()
    var changed = Set<String>()
    for line in plan.lines where skipped.contains(line.id) || applied[line.id] != nil {
      let revision = applied[line.id].map(VoiceCleanup.phrase)
      let adviceOnly = line.hits.allSatisfy { $0.replacement == nil }
      for hit in line.hits {
        let phrase = VoiceCleanup.phrase(text.substring(with: hit.range))
        if let revision {
          if !revision.contains(phrase) { changed.insert(phrase) }
        } else if hit.replacement != nil || adviceOnly {
          // Unchecking an edit says nothing about unrelated advice on that line.
          kept.insert(phrase)
        }
      }
    }
    var counts = defaults.dictionary(forKey: Self.key) as? [String: Int] ?? [:]
    let before = counts
    for phrase in changed { counts.removeValue(forKey: identifier(phrase)) }
    var suggestions = [String]()
    for phrase in kept.subtracting(changed).sorted() {
      let id = identifier(phrase)
      counts[id, default: 0] += 1
      if counts[id] == Self.threshold {
        suggestions.append(phrase)
        counts.removeValue(forKey: id)
      }
    }
    // Limit history even when a draft contains many unique variable-length cues.
    if counts.count > 512 {
      for key in counts.keys.sorted().prefix(counts.count - 512) { counts.removeValue(forKey: key) }
    }
    if counts != before { defaults.set(counts, forKey: Self.key) }
    return suggestions
  }
}

struct TellSuggestions: View {
  let phrases: [String]
  let look: Look
  let accept: (String) -> Void
  let close: () -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Add to Always keep?").font(.title2.bold())
      Text("You kept \(phrases.count == 1 ? "this phrase" : "these phrases") in \(TellHistory.threshold) reviews. Fold can stop flagging \(phrases.count == 1 ? "it" : "them") across all sites on this Mac.")
        .foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      ScrollView {
        VStack(spacing: 8) {
          ForEach(phrases, id: \.self) { phrase in
            HStack {
              Text("“\(phrase)”").fixedSize(horizontal: false, vertical: true)
              Spacer()
              Button("Always keep") { accept(phrase) }.buttonStyle(.foldPrimary)
                .accessibilityLabel("Always keep \(phrase)")
            }.padding(12).background(look.rail, in: RoundedRectangle(cornerRadius: 10))
          }
        }
      }.frame(height: min(238, CGFloat(phrases.count) * 72)).scrollBounceBehavior(.basedOnSize)
      Button("Not now", action: close).buttonStyle(.foldSecondary).keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 480).background(look.canvas).foregroundStyle(look.text)
  }
}

extension Model {
  func applyCleanup(_ plan: VoiceCleanup, edits: [Int: String]) -> Bool {
    guard session == plan.session, selected != nil, !busy, mode.writing,
          post.body.utf8.elementsEqual(plan.body.utf8),
          let view = editor, view.window != nil, !view.hasMarkedText(),
          view.string.utf8.elementsEqual(plan.body.utf8) else { return false }
    let result = plan.applying(edits)
    guard result != plan.body, save(true) else { return false }
    let oldScope = scope
    defer { scope = oldScope }
    prefix = post.meta
    scope = NSRange(location: 0, length: plan.body.utf16.count)
    let origin = view.enclosingScrollView?.contentView.bounds.origin
    let selection = view.selectedRange()
    guard applyAI(result, author: "Remove AI tells") else { return false }
    var caret = selection.location
    for line in plan.lines where line.id < selection.location {
      guard let edit = edits[line.id] else { continue }
      let offset = selection.location - line.id
      caret += offset >= line.range.length ? edit.utf16.count - line.range.length : min(offset, edit.utf16.count) - offset
    }
    view.setSelectedRange(NSRange(location: min(caret, result.utf16.count), length: 0))
    if let origin { view.enclosingScrollView?.contentView.scroll(to: origin) }
    return true
  }
}

struct VoiceCleanupSheet: View {
  @ObservedObject var m: Model
  let look: Look
  @State private var plan: VoiceCleanup
  @Environment(\.dismiss) private var dismiss
  @State private var edits: [Int: String]
  @State private var customized = Set<Int>()
  @State private var suggestions = [String]()
  @State private var patterns = [PhraseLearning.Pattern]()
  @State private var browsing = false
  @State private var manualSkips = Set<Int>()
  @State private var held = Set<Int>()
  @State private var checking = false
  @State private var checked = 0
  @State private var message = ""

  init(m: Model, look: Look, plan: VoiceCleanup) {
    self.m = m
    self.look = look
    _plan = State(initialValue: plan)
    _edits = State(initialValue: Dictionary(uniqueKeysWithValues: plan.lines.compactMap { line in
      let suggestion = line.proposed
      return suggestion == line.original ? nil : (line.id, suggestion)
    }))
  }

  private func isSkipped(_ id: Int) -> Bool {
    manualSkips.contains(id) || held.contains(id)
  }

  private var selected: [Int: String] {
    edits.filter { !isSkipped($0.key) && plan.originals[$0.key] != $0.value && !$0.value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  }

  private func original(_ line: VoiceCleanup.Line) -> AttributedString {
    var text = AttributedString(line.original)
    for hit in line.hits {
      let local = NSRange(location: hit.range.location - line.id, length: hit.range.length)
      if let span = Range(local, in: line.original), let r = Range(span, in: text) {
        text[r].backgroundColor = Color(nsColor: m.highlightStyle.color(.tells)).opacity(0.33)
        if hit.replacement != nil { text[r].strikethroughStyle = .single }
      }
    }
    return text
  }

  private func keep(_ phrase: String) {
    var kept = m.highlightStyle.keptPhrases ?? []
    kept.insert(VoiceCleanup.phrase(phrase))
    let hits = VoiceCleanup.filtered(plan.lines.flatMap(\.hits), in: plan.body, keeping: kept)
    let next = VoiceCleanup(session: plan.session, body: plan.body, hits: hits)
    let previous = Dictionary(uniqueKeysWithValues: plan.lines.map { ($0.id, $0) })
    for line in next.lines where line.hits.count != previous[line.id]?.hits.count {
      edits[line.id] = line.proposed == line.original ? nil : line.proposed
    }
    edits = edits.filter { next.originals[$0.key] != nil }
    manualSkips.formIntersection(next.originals.keys)
    held.formIntersection(edits.keys)
    message = "Fold will keep “\(phrase)” across posts. Change this in Settings → Highlights."
    plan = next
    m.highlightStyle.keptPhrases = kept
  }

  private func row(_ line: VoiceCleanup.Line) -> some View {
    let id = line.id
    let advice = line.hits.filter { $0.replacement == nil }.map(\.why)
    return VStack(alignment: .leading, spacing: 10) {
      HStack {
        if edits[id] != nil {
          Toggle("Use edit", isOn: Binding(get: { !isSkipped(id) }, set: { use in
            held.remove(id)
            if use { manualSkips.remove(id) } else { manualSkips.insert(id) }
            message = ""
          })).toggleStyle(FoldToggle())
        } else { Label("Your call", systemImage: "pencil") }
        if held.contains(id) { Text("Decider suggests keeping the original").foregroundStyle(look.subtle) }
        Spacer()
        Menu {
          ForEach(line.hits, id: \.range.location) { hit in
            let phrase = (plan.body as NSString).substring(with: hit.range).trimmingCharacters(in: .whitespaces)
            Button("Always keep “\(phrase)”") { keep(phrase) }
          }
        } label: { Image(systemName: "ellipsis.circle") }
          .accessibilityLabel("Always keep a phrase")
          .disabled(!customized.isEmpty)
          .help(customized.isEmpty ? "Always keep a phrase" : "Finish custom edits before changing phrase preferences.")
          .menuStyle(.borderlessButton).fixedSize()
        if edits[id] == nil {
          Button(manualSkips.contains(id) ? "Undo skip" : "Keep this time") {
            if !manualSkips.insert(id).inserted { manualSkips.remove(id) }
          }
          Button("Rewrite") { manualSkips.remove(id); edits[id] = line.original }
        } else {
          Button("Reset") {
            edits[id] = line.proposed == line.original ? nil : line.proposed
            manualSkips.remove(id)
            customized.remove(id)
            held.remove(id)
            message = ""
          }.buttonStyle(.plain).foregroundStyle(look.accent)
        }
      }.font(.callout.weight(.medium))
      Text(original(line)).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      if edits[id] != nil {
        TextField("Write your version", text: Binding(get: { edits[id] ?? "" }, set: { value in
          edits[id] = value
          customized.insert(id)
          held.remove(id)
          manualSkips.remove(id)
          message = ""
        }), axis: .vertical).textFieldStyle(.plain).padding(10)
          .background(look.canvas, in: RoundedRectangle(cornerRadius: 7))
          .accessibilityLabel("Suggested wording")
      }
      ForEach(Array(Set(advice)).sorted(), id: \.self) { note in
        Text(note).font(.callout).foregroundStyle(look.accent)
      }
    }.font(.system(size: 15)).padding(16).background(look.rail, in: RoundedRectangle(cornerRadius: 12))
  }

  static let examples = [
    ("Generic openings", "In today’s fast-paced world,"),
    ("Vague sources", "Research shows"),
    ("Inflated claims", "A game-changer"),
    ("Extra words", "In order to"),
  ]

  private var summary: some View {
    let words = plan.body.split(whereSeparator: { $0.isWhitespace }).count
    return VStack(alignment: .leading, spacing: 18) {
      HStack(spacing: 12) {
        Image(systemName: words == 0 ? "doc.text" : "checkmark.circle.fill")
          .font(.system(size: 32)).foregroundStyle(look.accent).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text(words == 0 ? "Start with a draft" : "No AI tells to review").font(.title2.bold())
          Text(words == 0 ? "Add some text to check your writing." :
            "Scanned locally · \(words.formatted()) \(words == 1 ? "word" : "words") in this draft")
            .foregroundStyle(look.subtle)
        }
      }
      if patterns.contains(where: { $0.direct > 0 }) {
        learnedCard
      } else {
        VStack(alignment: .leading, spacing: 10) {
          let examples = Self.examples.filter { m.highlightStyle.keptPhrases?.contains(VoiceCleanup.phrase($0.1)) != true }
          Text(examples.isEmpty ? "Manage phrases in Settings → Highlights" : "Examples Fold checks for").font(.headline)
          ForEach(examples, id: \.0) { category, example in
            HStack {
              Text(category).foregroundStyle(look.subtle)
              Spacer()
              Text("“\(example)”")
            }
          }
        }.padding(16).background(look.rail, in: RoundedRectangle(cornerRadius: 10))
      }
      Text(message.isEmpty ? "Fold skips quotes, code and links. Other highlights, like long sentences, are separate." : message)
        .foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      HStack {
        Spacer()
        Button("Done") { dismiss() }.buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction)
      }
    }.padding(24).frame(width: 480).background(look.canvas).foregroundStyle(look.text)
      .onExitCommand { dismiss() }
  }

  private func resolve(_ pattern: PhraseLearning.Pattern, add: Bool) {
    let phrase = pattern.phrase
    PhraseLearning().dismiss(phrase)
    patterns.removeAll { $0.id == phrase }
    guard add else { return }
    m.highlightStyle.setCustom(phrase, true)
    let hits = VoiceCleanup.scan(plan.body, custom: VoiceCleanup.customMatcher(m.highlightStyle.customPhrases))
    plan = VoiceCleanup(session: plan.session, body: plan.body,
      hits: VoiceCleanup.filtered(hits, in: plan.body, keeping: m.highlightStyle.keptPhrases))
    message = "Added “\(phrase)” to My phrases. You can remove it in Settings → Highlights."
  }

  @ViewBuilder private var learnedCard: some View {
    if let pattern = patterns.first(where: { $0.direct > 0 }) {
      let phrase = pattern.phrase
      VStack(alignment: .leading, spacing: 8) {
        Text("Flag “\(phrase)” next time?").font(.headline)
        Text("You cut this in \(pattern.count) sessions, including \(pattern.direct) direct \(pattern.direct == 1 ? "edit" : "edits"). Add it to AI tells across all sites on this Mac?")
          .foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
        HStack {
          Button("Add to My phrases") {
            resolve(pattern, add: true)
          }.buttonStyle(.foldPrimary)
          Button("Don’t suggest again") {
            resolve(pattern, add: false)
          }.buttonStyle(.foldSecondary)
          if patterns.count > 1 {
            Button("See all (\(patterns.count))") { browsing = true }.buttonStyle(.foldSecondary)
          }
        }
      }.frame(maxWidth: .infinity, alignment: .leading).padding(14)
        .background(look.rail, in: RoundedRectangle(cornerRadius: 10))
        .disabled(checking)
    }
  }

  var body: some View {
    content.task {
      let store = m.store, site = m.site, style = m.highlightStyle
      let patterns = try? await PhraseLearning.scan(store: store, sites: m.sites, current: m.revision, style: style)
      guard !Task.isCancelled, m.site == site, m.highlightStyle == style else { return }
      self.patterns = patterns ?? []
    }.sheet(isPresented: $browsing) {
      LearnedPhrases(look: look, patterns: patterns, resolve: resolve)
    }
  }

  @ViewBuilder private var content: some View {
    if !suggestions.isEmpty {
      TellSuggestions(phrases: suggestions, look: look, accept: { phrase in
        m.highlightStyle.setKept(phrase, true)
        if suggestions.count == 1 { dismiss() }
        else { suggestions.removeAll { $0 == phrase } }
      }, close: { dismiss() })
    } else if plan.lines.isEmpty {
      summary
    } else {
      review
    }
  }

  private func finish() {
    let changes = selected
    guard m.session == plan.session, m.post.body.utf8.elementsEqual(plan.body.utf8),
          changes.isEmpty || m.applyCleanup(plan, edits: changes) else {
      message = "Couldn’t finish this review. Close this window and check the current draft."
      return
    }
    suggestions = TellHistory().finish(plan, skipped: manualSkips, applied: changes)
    if suggestions.isEmpty { dismiss() }
  }

  private var review: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text("Remove AI tells").font(.title.bold())
      learnedCard
      Group {
        Text("Edit the suggestions or uncheck any you want to keep. Only checked changes go into your draft.")
          .foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
        ScrollView {
          LazyVStack(spacing: 12) {
            ForEach(plan.lines) { line in row(line) }
          }.padding(.trailing, 6)
        }.disabled(checking)
      }
      if !message.isEmpty { Text(message).foregroundStyle(look.subtle) }
      Divider()
      HStack {
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        if checking {
          ProgressView().controlSize(.small)
          Text("Checking \(checked) of \(selected.count)…")
        } else {
          if Decider.port(m.site) != nil {
            Button("Check with Decider") { checking = true }.disabled(selected.isEmpty)
              .help("Check selected changes on this Mac. Set aside edits that might change the meaning.")
          }
          if selected.isEmpty && !manualSkips.isEmpty {
            Button("Done", action: finish).buttonStyle(.foldPrimary)
          } else {
            Button(manualSkips.isEmpty && held.isEmpty ? "Apply all edits" : "Apply selected", action: finish)
              .buttonStyle(.foldPrimary).disabled(selected.isEmpty)
          }
        }
      }
    }.padding(22).buttonStyle(.foldSecondary).tint(look.accent)
      .frame(width: min(720, (NSScreen.main?.visibleFrame.width ?? 900) - 80),
             height: min(620, (NSScreen.main?.visibleFrame.height ?? 840) - 120))
      .background(look.canvas).foregroundStyle(look.text)
      .task(id: checking) {
        guard checking, let port = Decider.port(m.site) else { return }
        defer { checking = false }
        checked = 0
        message = ""
        let choices = selected
        var rejected = Set<Int>()
        do {
          for line in plan.lines {
            guard let edit = choices[line.id] else { continue }
            try Task.checkCancellation()
            if try await !line.approved(edit, port: port) { rejected.insert(line.id) }
            checked += 1
          }
          try Task.checkCancellation()
          held.formUnion(rejected)
          message = "Decider checked \(checked) on this Mac. Set aside \(held.count)."
        } catch {
          message = "Decider couldn’t finish. Your selections are unchanged."
        }
      }
  }
}
