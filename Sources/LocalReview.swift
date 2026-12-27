import NaturalLanguage
import SwiftUI

enum ReviewKind: String, Identifiable, CaseIterable {
  case cut = "What would I cut?"
  case lead = "Find my opening"
  case voice = "Where do I sound different?"
  case evidence = "Check my receipts"
  case meaning = "Did I change the meaning?"
  case skip = "What can I skip?"
  case title = "Does the headline pay off?"
  case card = "Check the share card"
  var id: String { rawValue }
  var description: String {
    switch self {
    case .cut: return "Find sentences you could cut without losing the point."
    case .lead: return "Compare the first five paragraphs for the earliest concrete hook."
    case .voice: return "Compare passages with your site voice and human revisions."
    case .evidence: return "Look for claims missing nearby evidence. This does not verify facts."
    case .meaning:
      return
        "Compare the latest proposed rewrite with the original, or the draft with the repository copy."
    case .skip: return "Find paragraphs that repeat an earlier point without adding detail."
    case .title: return "Match your headline to passages in this draft."
    case .card: return "Review the social image at feed size, including readability and crop."
    }
  }
}

struct ReviewFinding: Identifiable {
  let id = UUID()
  let reason: String
  let quote: Quote?
  var related: Quote? = nil
  var example: String? = nil
  var proposed: String? = nil
  var probability: Double = 1
}

struct ReviewPassage {
  let quote: Quote
  let terms: Set<String>
  init(_ text: String, _ range: NSRange) {
    quote = Quote(text: text, range: range)
    terms = Self.words(text)
  }
  static func words(_ s: String) -> Set<String> {
    Set(
      s.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).filter {
        $0.count > 3 || $0.first?.isNumber == true
      }.map(String.init))
  }
  static func extract(_ body: String, sentences: Bool) -> [Self] {
    var result: [Self] = []
    let ns = body as NSString
    var position = 0
    var fence: String?
    let tokenizer = NLTokenizer(unit: .sentence)
    while position < ns.length {
      let line = ns.lineRange(for: NSRange(location: position, length: 0))
      position = NSMaxRange(line)
      let raw = ns.substring(with: line)
      let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
      if s.hasPrefix("```") || s.hasPrefix("~~~") {
        let key = String(s.prefix(3))
        if fence == key { fence = nil } else if fence == nil { fence = key }
        continue
      }
      guard fence == nil, s.count >= 10, !raw.hasPrefix("    "),
        !["#", "<", "!", "|", ">", "{{", "- ", "* ", "+ "].contains(where: s.hasPrefix),
        s.range(of: #"^\d+[.)]\s"#, options: .regularExpression) == nil
      else { continue }
      let start = line.location + (raw as NSString).range(of: s).location
      if !sentences {
        // Keep soft-wrapped prose together so a move never splits a paragraph.
        if let prior = result.last?.quote {
          let gap = ns.substring(
            with: NSRange(
              location: NSMaxRange(prior.range), length: start - NSMaxRange(prior.range)))
          if gap.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && gap.filter({ $0.isNewline }).count == 1
          {
            let span = NSRange(
              location: prior.range.location, length: start + s.utf16.count - prior.range.location)
            result[result.count - 1] = Self(ns.substring(with: span), span)
            continue
          }
        }
        result.append(Self(s, NSRange(location: start, length: s.utf16.count)))
        continue
      }
      tokenizer.string = s
      tokenizer.enumerateTokens(in: s.startIndex..<s.endIndex) { range, _ in
        let value = String(s[range]).trimmingCharacters(in: .whitespacesAndNewlines)
        if value.count > 9 {
          let loc =
            NSRange(range, in: s).location
            + (String(s[range]) as NSString).range(of: value).location
          result.append(Self(value, NSRange(location: start + loc, length: value.utf16.count)))
        }
        return true
      }
    }
    return result
  }
}

struct ReviewInput {
  let site: Site
  let post: Post
  let voice: String
  let examples: [EditExample]
  let before: String
  let after: String
  let ignored: Set<String>
  @MainActor init(_ m: Model, rewrite: Turn? = nil) throws {
    site = m.site
    post = m.post
    voice = String(VoiceVersion(m.settings.rules(m.site)).text.prefix(1800))
    examples = EditExample.collect(try m.store.history(), site: m.site).filter {
      $0.path != m.post.path
    }
    let turn =
      rewrite ?? m.chat.turns.last { $0.complete && $0.target != nil && $0.snapshot == m.post.body }
    before = turn?.target?.text ?? Post(m.post.path, m.draft.base).body
    after = turn?.replacement ?? m.post.body
    ignored = m.reviewKeeps.union(ReviewLog.load(m.store, m.site).kept?[m.post.path] ?? [])
  }

  static func changes(_ before: String, _ after: String) -> [String] {
    func matches(_ text: String, _ pattern: String) -> [String] {
      let ns = text as NSString
      let re = try! NSRegularExpression(pattern: pattern)
      return re.matches(in: text, range: NSRange(location: 0, length: ns.length)).map {
        ns.substring(with: $0.range)
      }.sorted()
    }
    var reasons: [String] = []
    for (label, regex) in [
      ("Numbers", #"\d[\d,]*(?:\.\d+)?%?"#), ("Links", #"https?://[^\s)]+|\]\(/[^)]*\)"#),
    ] {
      let a = matches(before, regex)
      let b = matches(after, regex)
      if a != b {
        let dropped = a.difference(from: b).insertions.compactMap { c -> String? in
          if case .insert(_, let s, _) = c { return s }
          return nil
        }
        let added = b.difference(from: a).insertions.compactMap { c -> String? in
          if case .insert(_, let s, _) = c { return s }
          return nil
        }
        reasons.append(
          label + " changed. " + dropped.prefix(4).joined(separator: ", ") + " → "
            + added.prefix(4).joined(separator: ", "))
      }
    }
    return reasons
  }

  func run(
    _ kind: ReviewKind, port: Int, client: Decider = .shared,
    progress: @escaping @Sendable (Int, Int) async -> Void
  ) async throws -> [ReviewFinding] {
    let body = post.body
    let state = "Site " + site.slug + "\nTitle " + post.title + "\n"
    if kind == .meaning {
      guard before != after else {
        throw Failure("No changes yet. Request a rewrite or edit this draft first.")
      }
      var changes = Self.changes(before, after).map { ReviewFinding(reason: $0, quote: nil) }
      let edits = Revision(
        time: Date(), site: site.name, path: post.path, before: before, after: after
      ).changes
      let removed = edits.filter { $0.hasPrefix("- ") }.joined(separator: "\n")
      let added = edits.filter { $0.hasPrefix("+ ") }.joined(separator: "\n")
      let parts = max(1, (max(removed.count, added.count) + 3999) / 4000)
      for i in 0..<parts {
        await progress(i + 1, parts)
        let old = removed.dropFirst(i * 4000).prefix(4000)
        let new = added.dropFirst(i * 4000).prefix(4000)
        let answer = try await client.choose(
          port, state + "Original\n" + old + "\nRevision\n" + new,
          "Which material change is most apparent? Ignore rewording that preserves the claim.",
          ["unchanged", "attribution", "certainty", "scope", "facts"])
        if answer.label != "unchanged" {
          changes.append(
            ReviewFinding(
              reason: "Check the change in " + answer.label + ".", quote: nil,
              example: String(old) + "\n" + String(new), probability: answer.probability))
        }
      }
      return Array(changes.prefix(3))
    }
    let rows = ReviewPassage.extract(body, sentences: kind == .cut || kind == .evidence)
    guard !rows.isEmpty else { throw Failure("Add some prose to review first.") }
    if kind == .lead || kind == .title {
      let labels = rows.indices.map { "passage_\($0+1)" }
      let choices = kind == .lead ? Array(rows.indices.prefix(5)) : Array(rows.indices)
      func strongest(_ promise: String?) async throws -> (Int, Double)? {
        var candidates = choices

        while !candidates.isEmpty {
          var winners = [(Int, Double)]()
          for start in stride(from: 0, to: candidates.count, by: 8) {
            try Task.checkCancellation()
            let slice = candidates.dropFirst(start).prefix(8)
            let packet = slice.map { labels[$0] + " " + rows[$0].quote.text.prefix(800) }.joined(
              separator: "\n")
            let focus = promise.map { "Headline fragment: " + $0 + "\n" } ?? ""
            let question =
              promise != nil
              ? "Which passage most directly supports the specified headline fragment? Choose none if unsupported."
              : "Which passage would make the strongest self-contained opening with specific stakes, a result or a story? Choose none if no strong lead."
            let answer = try await client.choose(
              port, state + focus + packet, question, slice.map { labels[$0] } + ["none"])
            if let index = labels.firstIndex(of: answer.label) {
              winners.append((index, answer.probability))
            }
          }
          if winners.count <= 1 { return winners.first }
          candidates = winners.map { $0.0 }
        }
        return nil
      }
      if kind == .title {
        let fragments = post.title.replacingOccurrences(
          of: #"[?!:;]\s+|\.\s+|\s+(?:and|but)\s+"#, with: "\n",
          options: [.regularExpression, .caseInsensitive]
        )
        .components(separatedBy: "\n").filter { $0.split(separator: " ").count >= 3 }
        let promises = fragments.count > 1 ? Array(fragments.prefix(3)) : [post.title]
        var matches = [ReviewFinding]()
        for (i, promise) in promises.enumerated() {
          await progress(i + 1, promises.count)
          if let (idx, p) = try await strongest(promise) {
            let q = rows[idx].quote
            if !ignored.contains(kind.rawValue + q.text) {
              matches.append(
                ReviewFinding(
                  reason: "Closest support for “" + promise + "”", quote: q, probability: p))
            }
          } else {
            matches.append(
              ReviewFinding(reason: "No clear support for “" + promise + "”", quote: nil))
          }
        }
        return matches
      }
      guard let (index, p) = try await strongest(nil) else {
        return [ReviewFinding(reason: "No clear opening stood out.", quote: nil)]
      }
      let q = rows[index].quote
      if ignored.contains(kind.rawValue + q.text) { return [] }
      let first = rows[0].quote
      var proposed: String?
      if index > 0 {
        let span = NSRange(
          location: first.range.location, length: q.range.location - first.range.location)
        let between = (body as NSString).substring(with: span)
        if !between.contains("\n#") && !between.contains("```") && !between.contains("<") {
          let ns = body as NSString
          let line = ns.lineRange(for: q.range)
          let end = NSMaxRange(line)
          let drop = (end < ns.length && ns.character(at: end) == 10) ? 1 : 0
          let remainder = ns.replacingCharacters(
            in: NSRange(location: line.location, length: line.length + drop), with: "")
          proposed = (remainder as NSString).replacingCharacters(
            in: NSRange(location: first.range.location, length: 0), with: q.text + "\n\n")
        }
      }
      return [
        ReviewFinding(
          reason: index == 0
            ? "The current opening is the strongest."
            : "Consider opening with paragraph \(index+1).",
          quote: q, related: index == 0 ? nil : first, proposed: proposed, probability: p)
      ]
    }
    if kind == .voice && voice.isEmpty && examples.isEmpty {
      throw Failure("Build a voice profile or save a rewrite in another post on this site first.")
    }
    let training = examples.prefix(12).map { ($0, ReviewPassage.words($0.diff)) }
    var findings: [ReviewFinding] = []
    for i in rows.indices {
      try Task.checkCancellation()
      let row = rows[i]
      let q = row.quote
      if ignored.contains(kind.rawValue + q.text) || (kind == .skip && i == 0) { continue }
      await progress(i + 1, rows.count)
      let candidates =
        kind == .skip
        ? Array(max(0, i - 80)..<i)
        : Array(max(0, i - 4)..<min(rows.count, i + 5)).filter { $0 != i }
      let pair = candidates.max {
        row.terms.intersection(rows[$0].terms).count < row.terms.intersection(rows[$1].terms).count
      }
      let related = pair.map { rows[$0].quote }
      let sample = training.max {
        row.terms.intersection($0.1).count < row.terms.intersection($1.1).count
      }
      let relevant = sample.flatMap { row.terms.isDisjoint(with: $0.1) ? nil : $0.0.diff }
      let previous = i > 0 ? String(rows[i - 1].quote.text.suffix(650)) : ""
      let next = i + 1 < rows.count ? String(rows[i + 1].quote.text.prefix(650)) : ""
      var packet = state + "Before: " + previous + "\nTarget: " + q.text + "\nAfter: " + next
      if let related { packet += "\nComparison: " + related.text.prefix(1100) }
      var reasons: [String: String]
      let question: String
      switch kind {
      case .cut, .voice:
        packet +=
          "\nAuthor guidance: " + voice + "\nPast edits (- removed, + kept):\n"
          + (relevant ?? examples.first?.diff ?? "")
        if kind == .cut {
          question =
            "Can the target sentence be deleted with no loss of facts, personality, context or transitions? Prefer keep. Exempt deliberate refrains and summaries."
          reasons = [
            "repeat": "The same point appears elsewhere.",
            "filler": "This sentence may add no new information.",
            "preface": "This sets up a point the next sentence already makes.",
          ]
        } else {
          question =
            "Does the target depart from this author's guidance and editing history? Choose keep if the difference is intentional or uncertain."
          reasons = [
            "register": "The tone may have shifted.",
            "wording": "Check this phrasing against earlier edits.",
            "rhythm": "The sentence rhythm may differ from your examples.",
          ]
        }
      case .evidence:
        question =
          "Does the target make a concrete claim without nearby evidence, attribution, example or source? Choose keep for opinions or supported claims."
        reasons = [
          "source": "This claim may need a source.", "number": "Check the source of this number.",
          "example": "Consider adding a concrete example.",
        ]
      case .skip:
        question =
          "Does the target repeat the comparison passage without adding an example, qualification, fact or implication? Keep deliberate summaries, refrains and new ideas."
        reasons = ["duplicate": "This paragraph may repeat the earlier passage."]
      default: continue
      }
      let result = try await client.choose(port, packet, question, reasons.keys.sorted() + ["keep"])
      let score = kind == .cut ? result.cutScore : result.probability
      guard let reason = reasons[result.label], score >= (kind == .cut ? 0.75 : 0.55) else {
        continue
      }
      var replacement: String?
      if kind == .cut || kind == .skip {
        let ns = body as NSString
        var r = q.range
        let line = ns.lineRange(for: r)
        if ns.substring(with: line).trimmingCharacters(in: .whitespacesAndNewlines) == q.text {
          r = line
          if NSMaxRange(r) < ns.length && ns.character(at: NSMaxRange(r)) == 10 { r.length += 1 }
        } else if NSMaxRange(r) < ns.length && ns.character(at: NSMaxRange(r)) == 32 {
          r.length += 1
        }
        let updated = ns.replacingCharacters(in: r, with: "")
        if !updated.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          replacement = updated
        }
      }
      findings.append(
        ReviewFinding(
          reason: reason, quote: q,
          related: result.label == "duplicate" || result.label == "repeat" ? related : nil,
          example: kind == .cut || kind == .voice ? relevant : nil, proposed: replacement,
          probability: score))
    }
    return Array(findings.sorted { $0.probability > $1.probability }.prefix(3))
  }
}

struct ShareCheck {
  let jpeg: Data
  let dimensions: String
  let warning: String
  init(_ data: Data) throws {
    guard let src = CGImageSourceCreateWithData(data as CFData, nil),
      let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
      let w = props[kCGImagePropertyPixelWidth] as? Int,
      let h = props[kCGImagePropertyPixelHeight] as? Int,
      w > 0, h > 0,
      let thumb = CGImageSourceCreateThumbnailAtIndex(
        src, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceCreateThumbnailWithTransform: true,
          kCGImageSourceThumbnailMaxPixelSize: 600,
        ] as CFDictionary),
      let bytes = NSBitmapImageRep(cgImage: thumb).representation(
        using: .jpeg, properties: [.compressionFactor: 0.92])
    else { throw Failure("Choose a readable image.") }
    jpeg = bytes
    dimensions = "\(w) × \(h)"
    var warnings = [String]()
    if w < 1200 || h < 630 { warnings.append("Below 1200 × 630.") }
    if abs(Double(w) / Double(h) - 1200.0 / 630) > 0.025 {
      warnings.append(
        "A 1.91:1 feed may crop the "
          + (Double(w) / Double(h) > 1.91 ? "sides." : "top and bottom."))
    }
    warning = warnings.joined(separator: " ")
  }
  @MainActor static func load(_ m: Model) throws -> Self {
    for kind in [ArtKind.social, .hero] {
      if let path = PostArt.path(m.post, kind) {
        let local = m.pendingArtwork[(m.site.personal ? "static" : "public") + path].map(
          m.store.artURL)
        if let file = local ?? PostArt.local(path, site: m.site) {
          return try Self(Data(contentsOf: file))
        }
      }
    }
    throw Failure("No local card or cover found. Choose a file to check.")
  }
  func evaluate(_ title: String, port: Int, client: Decider = .shared) async throws
    -> [ReviewFinding]
  {
    var rows = [ReviewFinding]()
    for (question, options, labels) in [
      (
        "Can the main headline be read at feed size?", ["legible", "difficult", "no_text"],
        ["Title looks legible.", "Text may be too small or low contrast.", "No headline detected."]
      ),
      (
        "Does the image visually represent this article title?", ["yes", "unclear", "no"],
        [
          "The image appears relevant.", "The connection to the title is unclear.",
          "The subject may not match the title.",
        ]
      ),
      (
        "Is important text or the main subject cut off at an edge?", ["yes", "no"],
        ["Check the edges for clipped content.", "No obvious clipping detected."]
      ),
    ] {
      let choice = try await client.choose(port, title, question, options, image: jpeg)
      guard let index = options.firstIndex(of: choice.label) else { continue }
      rows.append(ReviewFinding(reason: labels[index], quote: nil))
    }
    return rows
  }
}

struct ReviewLog: Codable {
  var runs = 0, flags = 0, applied = 0, undone = 0, dismissed = 0
  var seconds = 0.0
  var retained = 0
  var pending: [String: String] = [:]
  var kept: [String: [String]]?
  static func path(_ site: Site) -> String { "LocalReview/" + site.folder + ".json" }
  static func load(_ store: Store, _ site: Site) -> Self {
    let url = store.root.appendingPathComponent(path(site))
    guard let data = try? Data(contentsOf: url),
      let log = try? JSONDecoder().decode(Self.self, from: data)
    else { return Self() }
    return log
  }
}

extension Model {
  func reviewEvent(_ change: (inout ReviewLog) -> Void) {
    var log = ReviewLog.load(store, site)
    change(&log)
    do { try store.save(log, ReviewLog.path(site)) } catch {
      self.error = error.localizedDescription
    }
  }
  func applyReview(_ body: String, expected: Post) throws {
    guard post.path == expected.path, post.text == expected.text, !busy, !conflict, save(true)
    else {
      throw Failure("The draft changed. Run the check again.")
    }
    prefix = post.meta
    edit(prefix + body)
    guard save(true) else { throw Failure("Could not save your local revision.") }
    analyze()
  }
  func jumpToReview(_ quote: Quote) {
    guard quote.matches(post.body) else { return }
    if !mode.writing { navigate(.write) }
    let token = session
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { [weak self] in
      guard let self, self.session == token, let view = self.editor, quote.matches(view.string)
      else { return }
      view.window?.makeFirstResponder(view)
      view.setSelectedRange(quote.range)
      view.scrollRangeToVisible(quote.range)
    }
  }
}

struct LocalReviewSheet: View {
  @ObservedObject var m: Model
  let kind: ReviewKind
  var rewrite: Turn? = nil
  var image: Data? = nil
  @Environment(\.dismiss) var dismiss
  @AppStorage("folioLook") var look = Look.midnight
  @State private var setup: Bool
  @State private var contentHeight: CGFloat = 60

  init(m: Model, kind: ReviewKind, rewrite: Turn? = nil, image: Data? = nil) {
    self.m = m
    self.kind = kind
    self.rewrite = rewrite
    self.image = image
    _setup = State(initialValue: Decider.port(m.site) == nil && m.revisit == nil)
  }

  private var sheetHeight: CGFloat? {
    if setup { return nil }
    if preview != nil || applied != nil { return 460 }
    return min(500, max(178, contentHeight + 124 + (message.isEmpty ? 0 : 70)))
  }

  @State private var active: Task<Void, Never>?
  @State private var message = ""
  @State private var status = ""
  @State private var results = [ReviewFinding]()
  @State private var snapshot: Post?
  @State private var preview: ReviewFinding?
  @State private var applied: Post?
  @State private var card: ShareCheck?
  @State private var comparison: ReviewInput?
  @State private var finished = false
  @State private var log = ReviewLog()
  @State private var showStats = false
  @State private var showSettings = false
  @State private var token = UUID()

  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      HStack {
        Text(kind.rawValue).font(.title2.bold())
        Spacer()
        if !setup && active == nil && preview == nil && applied == nil {
          Menu {
            Button("Run again") { run() }
            Button("Review history") {
              log = ReviewLog.load(m.store, m.site)
              showStats = true
            }
            if !m.reviewMarks.isEmpty { Button("Clear marks") { m.reviewMarks.removeAll() } }
            Button("Local review settings…") { showSettings = true }
          } label: {
            Image(systemName: "ellipsis.circle")
          }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel("Review options")
          .popover(isPresented: $showStats) {
            ReviewHistory(log: log, site: m.site, store: m.store)
          }
          .sheet(isPresented: $showSettings) { WritingSettings(m: m, tab: .local) }
        }
      }
      if setup {
        DeciderSetup(site: m.site, action: "Enable & review", cancel: { dismiss() }) { port in
          setup = false
          prepare(verified: port)
        }
      } else if let preview, let snapshot, let proposed = preview.proposed {
        DiffView(before: snapshot.body, after: proposed)
        HStack {
          Button("Back") { self.preview = nil }
          Spacer()
          Button(kind == .lead ? "Move to opening" : "Apply cut") {
            apply(preview, proposed, snapshot)
          }.buttonStyle(.borderedProminent)
        }
      } else if let applied, let snapshot {
        Label("Saved as a local revision", systemImage: "checkmark.circle").foregroundStyle(
          look.accent)
        DiffView(before: snapshot.body, after: applied.body)
        Button("Undo") {
          do {
            try m.applyReview(snapshot.body, expected: applied)
            m.reviewEvent {
              $0.undone += 1
              $0.pending.removeValue(forKey: snapshot.path)
            }
            self.applied = nil
          } catch { message = error.localizedDescription }
        }.keyboardShortcut("z")
      } else {
        ScrollView {
          VStack(alignment: .leading, spacing: 14) {
            if kind == .card {
              if let card, let ns = NSImage(data: card.jpeg) {
                Image(nsImage: ns).resizable().scaledToFill().frame(width: 300, height: 157)
                  .clipped()
                  .clipShape(RoundedRectangle(cornerRadius: 8))
                Text(card.dimensions + "  " + card.warning).font(.callout)
              }
              Button("Choose image…") {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.png, .jpeg, .webP]
                if panel.runModal() == .OK, let file = panel.url {
                  do {
                    card = try ShareCheck(Data(contentsOf: file))
                    run()
                  } catch { message = error.localizedDescription }
                }
              }.disabled(active != nil)
            }
            if active != nil {
              HStack {
                ProgressView().controlSize(.small)
                Text(status)
              }
            } else if finished && results.isEmpty {
              Label("No more suggestions for this draft.", systemImage: "checkmark.circle")
            }
            ForEach(results) { finding in result(finding) }
            if kind == .meaning, let comparison, finished {
              HStack(alignment: .top, spacing: 14) {
                ForEach(["Original", "Revision"], id: \.self) { name in
                  VStack(alignment: .leading, spacing: 8) {
                    Text(name).font(.headline)
                    Text(verbatim: name == "Original" ? comparison.before : comparison.after)
                      .lineSpacing(3).textSelection(.enabled)
                  }.frame(maxWidth: .infinity, alignment: .leading)
                }
              }
            }
          }.frame(maxWidth: .infinity, alignment: .leading)
            .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: { contentHeight = $0 }
        }
      }
      if !message.isEmpty { Text(message).foregroundStyle(.orange).lineLimit(4) }
      if !setup {
        HStack {
          if !message.isEmpty && active == nil { Button("Try again") { prepare() } }
          Spacer()
          Button(active == nil ? "Done" : "Cancel") {
            stop()
            dismiss()
          }.keyboardShortcut(.cancelAction)
        }
      }
    }.padding(24).frame(width: setup ? 440 : 600, height: sheetHeight)
      .fixedSize(horizontal: false, vertical: true).background(look.canvas).foregroundStyle(
        look.text
      )
      .onAppear {
        if let hit = m.revisit, m.lastCheck == kind {
          setup = false
          m.revisit = nil
          snapshot = m.post
          results = [hit] + m.reviewMarks.filter { $0.id != hit.id }
          finished = true
        } else {
          setup = Decider.port(m.site) == nil
          if !setup { prepare() }
        }
      }
      .onDisappear { stop() }
      .onChange(of: m.draft.text) {
        if active != nil {
          stop()
          message = "Draft changed. Run again."
        }
      }
  }

  @ViewBuilder func result(_ f: ReviewFinding) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(f.reason).font(.headline)
      if let q = f.quote {
        Text(q.text).lineSpacing(3).textSelection(.enabled)
        if let pair = f.related {
          DisclosureGroup(kind == .lead ? "Current opening" : "Compare passages") {
            Text(pair.text).frame(maxWidth: .infinity, alignment: .leading)
            Button("Jump to comparison") {
              dismiss()
              m.jumpToReview(pair)
            }
          }
        }
        HStack {
          if f.proposed != nil {
            Button(kind == .lead ? "Preview move" : "Cut") {
              if kind == .lead { preview = f }
              else if let proposed = f.proposed, let snapshot { apply(f, proposed, snapshot) }
            }.buttonStyle(
              .borderedProminent)
          }
          if f.proposed == nil {
            Button("Show in draft") {
              dismiss()
              m.jumpToReview(q)
            }
          }
          Button(kind == .voice ? "Intentional" : "Keep") {
            m.reviewKeeps.formUnion(ReviewLog.load(m.store, m.site).kept?[m.post.path] ?? [])
            m.reviewKeeps.insert(kind.rawValue + q.text)
            results.removeAll { $0.id == f.id }
            m.reviewMarks.removeAll { $0.id == f.id }
            m.reviewEvent { item in
              item.dismissed += 1
              var kept = item.kept ?? [:]
              kept[m.post.path] = Array(m.reviewKeeps.prefix(80))
              item.kept = kept
            }
          }
          Spacer()
          Menu {
            if f.proposed != nil {
              if kind != .lead { Button("Preview cut") { preview = f } }
              Button("Show in draft") {
                dismiss()
                m.jumpToReview(q)
              }
            }
            Button("Quote in chat") {
              dismiss()
              m.attach(q)
            }
          } label: {
            Image(systemName: "ellipsis")
          }
          .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
          .accessibilityLabel("Passage options")
        }
      }
      if let example = f.example {
        DisclosureGroup(kind == .meaning ? "Compare original and revision" : "Show a past edit") {
          Text(verbatim: example).font(.system(.callout, design: .monospaced)).textSelection(
            .enabled)
        }
      }
    }.padding(14).background(look.rail, in: RoundedRectangle(cornerRadius: 10))
  }
  func apply(_ finding: ReviewFinding, _ proposed: String, _ snapshot: Post) {
    preview = nil
    do {
      try m.applyReview(proposed, expected: snapshot)
      applied = m.post
      m.reviewEvent { item in
        item.applied += 1
        if kind != .lead { item.pending[snapshot.path] = finding.quote?.text }
      }
    } catch { message = error.localizedDescription }
  }
  func stop() {
    token = UUID()
    active?.cancel()
    active = nil
  }
  func prepare(verified: Int? = nil) {
    if kind == .card {
      do {
        if let image { card = try ShareCheck(image) } else { card = try ShareCheck.load(m) }
      } catch {
        message = error.localizedDescription
        return
      }
    }
    run(verified: verified)
  }
  func run(verified: Int? = nil) {
    stop()
    let id = token
    let start = Date()
    status = "Checking local connection…"
    message = ""
    finished = false
    results = []
    snapshot = m.post
    active = Task {
      defer { if token == id { active = nil } }
      do {
        let port: Int
        if let verified { port = verified } else { port = try await Decider.shared.connect(m.site) }
        try Task.checkCancellation()
        let found: [ReviewFinding]
        if kind == .card {
          guard let card else { throw Failure("Choose a card first.") }
          found = try await card.evaluate(m.post.title, port: port)
        } else {
          let input = try ReviewInput(m, rewrite: rewrite)
          if kind == .meaning { comparison = input }
          found = try await input.run(kind, port: port) { i, n in
            await MainActor.run { if id == token { status = "Reviewing passage \(i) of \(n)" } }
          }
        }
        guard token == id, !Task.isCancelled, snapshot?.text == m.post.text else { return }
        if kind != .meaning && kind != .card {
          m.lastCheck = kind
          m.reviewMarks = found
        }
        results = found
        finished = true
        m.reviewEvent {
          $0.runs += 1
          $0.flags += found.count
          $0.seconds += Date().timeIntervalSince(start)
        }
      } catch { if id == token { message = error.localizedDescription } }
    }
  }
}

struct CutBenchmark {
  struct Sample {
    let sentence: String
    let context: String
    let cut: Bool
    let duplicate: Bool
    let path: String
  }
  let samples: [Sample]
  let training: String
  init(_ history: [Revision], site: Site) {
    var tests = [Sample]()
    var heldOut = Set<String>()
    for revision in history where revision.site == site.name && revision.author == nil {
      guard !heldOut.contains(revision.path) else { continue }
      let before = ReviewPassage.extract(Post(revision.path, revision.before).body, sentences: true)
      let after = ReviewPassage.extract(Post(revision.path, revision.after).body, sentences: true)
      let kept = Set(after.map { $0.quote.text })
      guard let cut = before.firstIndex(where: { !kept.contains($0.quote.text) }),
        let untouched = before.firstIndex(where: { kept.contains($0.quote.text) })
      else { continue }
      for i in [cut, untouched] {
        let neighbors = before.indices.filter { abs($0 - i) <= 3 && $0 != i }
        let text = neighbors.map { before[$0].quote.text }.joined(separator: " ")
        let match = neighbors.contains { j in
          let a = before[j].terms
          let b = before[i].terms
          return Double(a.intersection(b).count) / Double(max(1, a.union(b).count)) >= 0.65
        }
        tests.append(
          Sample(
            sentence: before[i].quote.text, context: String(text.prefix(1400)),
            cut: i == cut, duplicate: match, path: revision.path))
      }
      heldOut.insert(revision.path)
      if heldOut.count == 6 { break }
    }
    samples = tests
    training = EditExample.collect(history, site: site).filter { !heldOut.contains($0.path) }
      .prefix(3).map(\.diff).joined(separator: "\n")
  }
  func measure(port: Int, client: Decider = .shared) async throws -> String {
    guard !samples.isEmpty else {
      throw Failure("Save a revision that changes one sentence and keeps another first.")
    }
    var hits = 0
    var simple = 0
    var falseAlarms = 0
    for row in samples {
      let choice = try await client.choose(
        port,
        "Examples\n" + training + "\nNearby text\n" + row.context + "\nSentence\n" + row.sentence,
        "Would this author cut or rewrite the sentence? Keep concrete details. Use examples of previous cuts if provided.",
        ["cut", "keep"])
      let cut = choice.label == "cut"
      if cut == row.cut { hits += 1 }
      if !row.cut && cut { falseAlarms += 1 }
      if row.cut == row.duplicate { simple += 1 }
    }
    return
      "Decider matched \(hits)/\(samples.count) decisions. Word overlap matched \(simple)/\(samples.count). Decider flagged \(falseAlarms) of \(samples.count/2) unchanged sentences."
  }
}

struct ReviewHistory: View {
  let log: ReviewLog
  let site: Site
  let store: Store
  @State private var result = ""
  @State private var task: Task<Void, Never>?
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(site.name).font(.headline)
      Text("\(log.runs) checks · \(Int(log.seconds))s total · \(log.flags) results")
      Text("\(log.applied) applied · \(log.undone) undone · \(log.dismissed) dismissed")
      Text("\(log.retained) cuts kept through the next save")
      Divider()
      Text("Can Decider predict your past edits?").font(.headline)
      Text(
        "Compare a changed and an unchanged sentence from each of up to six posts. Examples come from other posts. Changes may include rewrites."
      ).font(.callout)
      if task != nil {
        ProgressView().controlSize(.small)
      } else {
        Button("Test on past edits") {
          task = Task {
            defer { task = nil }
            do {
              let port = try await Decider.shared.connect(site)
              let test = try CutBenchmark(store.history(), site: site)
              result = try await test.measure(port: port)
            } catch { result = error.localizedDescription }
          }
        }
      }
      if !result.isEmpty { Text(result).textSelection(.enabled) }
    }.padding(20).frame(width: 360).fixedSize(horizontal: false, vertical: true).onDisappear {
      task?.cancel()
    }
  }
}
