import SwiftUI

enum PublishCheck: String, CaseIterable {
  case prose = "AI tells"
  case outgoing = "Links to older posts"
  case incoming = "Links from older posts"
}

struct PublishEdit: Identifiable {
  let id = UUID()
  let kind: PublishCheck
  let source: Post
  let line: LinkLine
  let range: NSRange
  let replacement: String
  var target: Post? = nil
  var advice: String? = nil

  var preview: String {
    let local = NSRange(location: range.location - line.offset, length: range.length)
    return (line.text as NSString).replacingCharacters(in: local, with: replacement)
  }

  // The checkbox owns the click. Style the original anchor without creating
  // a navigable URL or changing the Markdown used to apply the edit.
  func displayPreview(_ look: Look) -> AttributedString {
    guard target != nil else { return AttributedString(preview) }
    let local = NSRange(location: range.location - line.offset, length: range.length)
    guard let span = Range(local, in: line.text) else { return AttributedString(line.text) }
    var anchor = AttributedString(String(line.text[span]))
    anchor.foregroundColor = look.accent
    anchor.underlineStyle = .single
    return AttributedString(String(line.text[..<span.lowerBound])) + anchor
      + AttributedString(String(line.text[span.upperBound...]))
  }
}

// Batch-local. Keep only words that occur in the selected titles. Discard
// the source tokens immediately, even on very large sites.
struct IncomingTerms {
  private let matches: [Set<String>]
  init(_ articles: [Post], targets: [Post]) throws {
    let needed = Set(targets.flatMap { LinkPlan.words($0.title) }.filter(LinkPlan.substantial))
    matches = try articles.map { article in
      try Task.checkCancellation()
      return needed.intersection(LinkPlan.words(article.body))
    }
  }
  func hits(_ keys:Set<String>, at index:Int) -> Int {
    keys.intersection(matches[index]).count
  }
}

struct Preflight {
  let site: Site
  let selected: [Post]
  let older: [Post]
  let enabled: Set<PublishCheck>
  let port: Int?
  var client = Decider.shared
  var jevKey: String? = nil
  var history = PolishHistory()

  static func published(_ p: Post) -> Bool {
    !p.localOnly && p.date <= ModifiedDate.today()
      && !["true", "yes", "1"].contains(LinkPlan.field("draft", p)?.lowercased() ?? "")
      && LinkPlan.field("published", p)?.lowercased() != "false"
  }

  // Only remove predictable lead-ins. Keep the subject, claims and all punctuation intact.
  static let opener = try! NSRegularExpression(
    pattern:
      #"^(?:It(?: is|['’]s) (?:(?:important|essential) to (?:note|remember|mention)|worth (?:noting|remembering|mentioning)) that |In conclusion, |At the end of the day, |As a matter of fact, |When all is said and done, |It goes without saying that |In other words, |To put it simply, |Put simply, |The fact of the matter is that |The reality is that |The truth is that |As we all know, |Needless to say, |In today['’]s (?:fast-paced|ever-evolving) (?:digital )?(?:world|landscape), )(?=[a-zA-Z])"#
  )

  static let simpler = [
    "in order to": "to", "due to the fact that": "because",
    "at this point in time": "now", "a wide range of": "a variety of",
    "in order for": "for",
    "a large number of": "many", "a small number of": "a few",
    "in the near future": "soon", "at the present time": "now",
    "for the purpose of": "for", "in spite of the fact that": "although",
    "in the majority of cases": "usually",
    "on a daily basis": "daily", "on a weekly basis": "weekly",
    "on a monthly basis": "monthly", "on a regular basis": "regularly",

    "a number of different": "several", "a variety of different": "a variety of",
    "in the absence of": "without", "in close proximity to": "near",
    "during the course of": "during", "for a period of": "for",
    "at the same exact time": "at the same time", "in the course of": "during",
    "at the end of the month of": "at the end of", "with the exception of": "except",

    "a lot of different": "many", "one of the things that": "one thing that",
    "at this moment in time": "now",
    "in the future ahead": "in the future",
    "the majority of": "most", "take a look at": "look at",
    "allows you to": "lets you", "enables you to": "lets you",
    "the ability to be able to": "the ability to", "you are able to": "you can",
    "are going to be able to": "will be able to",
    "in the case that": "if",
    "provides you with": "gives you", "in a timely manner": "promptly",
    "for the simple reason that": "because", "with regard to": "about",
    "in the middle of the process of": "in the process of",
    "the end result": "the result", "as well as being": "and being",
    "on an annual basis": "annually",
    "make a decision about": "decide on",
    "is able to": "can", "are able to": "can",
    "make use of": "use", "utilize": "use", "utilizing": "using",
    "in addition to the fact that": "besides the fact that",
    "has the potential to": "could", "as a result of": "because of",
    "regardless of whether or not": "regardless of whether", "whether or not": "whether",
    "each and every": "each", "all of the": "all the",
    "the reason why": "the reason", "delve into": "explore",
    "delves into": "explores", "in the event that": "if", "has the ability to": "can",
  ]
  static let wordiness = try! NSRegularExpression(
    pattern: #"\b(?:"# + simpler.keys.sorted().joined(separator: "|") + #")\b"#,
    options: .caseInsensitive)

  static let notes: [(NSRegularExpression, String)] = [
    (
      #"\b(?:experts agree|studies show|many argue|industry reports suggest|widely regarded as)\b"#,
      "Vague attribution. Name the source or link to the evidence."
    ),
    (
      #"\b(?:stands as a testament|marks a pivotal moment|plays a (?:vital|crucial) role|changes everything|game[- ]changer)\b"#,
      "Inflated claim. What changed, for whom, and by how much?"
    ),
    (
      #"\b(?:it['’]s|this is) not (?:just )?[^.!?]{2,90}[,.] (?:it['’]s|this is)\b"#,
      "Formulaic contrast. Try leading with the point."
    ),
    (
      #", (?:highlighting|underscoring|showcasing|demonstrating) (?:the )?(?:importance|power|potential|significance)\b"#,
      "Editorial aside. Does the evidence already make this point?"
    ),
    (
      #"\b(?:robust solution|seamlessly integrate|cutting-edge technology|unlock the full potential|ever-evolving landscape)\b"#,
      "Stock phrasing. Describe what someone can actually do."
    ),
    (
      #"^(?:What if I told you|Let's dive in|Let’s dive in|Imagine a world where|In this article, we['’]ll)\b"#,
      "Generic opening. Try starting with the situation that prompted the piece."
    ),
    (
      #"\b(?:it depends on your (?:specific |individual )?needs|there is no one[- ]size[- ]fits[- ]all (?:answer|solution)|only time will tell|the possibilities are endless|more important than ever|the right tools can make all the difference)\b"#,
      "Generic observation. What specific constraint changes your recommendation?"
    ),
    (
      #"\b(?:not (?:only|just) [^.!?\n]{2,90},? but also |isn['’]t (?:just )?about [^.!?]{2,90}[,.] it['’]s about )"#,
      "Repeated contrast. Could you state the two claims directly?"
    ),
    (
      #"^(?:Before we (?:begin|start|dive in)|Without further ado|Now that we['’]ve covered|In the following sections|Let['’]s take a (?:closer )?look at|In this (?:guide|post|article), (?:I|we)(?: will|['’]ll)|If you['’]re like (?:me|most people))\b"#,
      "Setup. Try starting with the first concrete example or point."
    ),
    (
      #"\b(?:unparalleled|revolutionary|transformative|unprecedented|world-class|industry-leading|best-in-class) (?:experience|technology|approach|capabilities|solutions?|platform|opportunity|growth)\b"#,
      "Promotional language. Give a concrete comparison or result."
    ),
    (
      #"\b(?:in today['’]s (?:digital age|rapidly changing|ever-changing)|unleash (?:the|your) (?:full )?potential|navigate the complexities|take [^.!?]{2,40} to the next level|in the realm of)\b"#,
      "Stock phrase. Name the real situation the reader is facing."
    ),
  ].map { (try! NSRegularExpression(pattern: $0.0, options: .caseInsensitive), $0.1) }

  func prose(_ post: Post) async throws -> [PublishEdit] {
    let lines = LinkPlan(site: site, source: post, target: post, limit: .max).lines
    var edits = [PublishEdit]()
    var seen = [String: Int]()
    for line in lines.sorted(by: { $0.id < $1.id }) {
      let text = line.text as NSString
      try Task.checkCancellation()
      let full = NSRange(location: 0, length: text.length)
      guard !line.text.contains("\""), !line.text.contains("“"), !line.text.contains("”") else {
        continue
      }
      let words = LinkPlan.words(line.text)
      let normalized = words.joined(separator: " ")
      let firstLine = seen.updateValue(line.id, forKey: normalized)
      if let firstLine, words.count >= 8, line.text.rangeOfCharacter(from: .decimalDigits) == nil {
        edits.append(
          PublishEdit(
            kind: .prose, source: post, line: line,
            range: NSRange(location: line.offset, length: 0),
            replacement: "",
            advice: "Repeated passage. Compare line \(firstLine) before keeping both."))
        continue
      }
      if let note = Self.notes.first(where: { $0.0.firstMatch(in: line.text, range: full) != nil })
      {
        edits.append(
          PublishEdit(
            kind: .prose, source: post, line: line,
            range: NSRange(location: line.offset, length: 0), replacement: "", advice: note.1))
      }
      let range: NSRange
      let replacement: String
      if let match = Self.opener.firstMatch(in: line.text, range: full),
        text.length - match.range.length >= 15
      {
        range = NSRange(location: 0, length: match.range.length + 1)
        replacement = text.substring(with: NSRange(location: match.range.length, length: 1))
          .uppercased()
      } else if let phrase = Self.wordiness.firstMatch(in: line.text, range: full) {
        range = phrase.range
        let original = text.substring(with: range)
        guard original != original.uppercased()
        else { continue }
        guard let simpler = Self.simpler[original.lowercased()] else { continue }
        replacement =
          original.first?.isUppercase == true
          ? simpler.prefix(1).uppercased() + simpler.dropFirst() : simpler
      } else {
        continue
      }
      edits.append(
        PublishEdit(
          kind: .prose, source: post, line: line,
          range: NSRange(location: line.offset + range.location, length: range.length),
          replacement: replacement))
    }
    return edits.filter { $0.advice != nil || history.weight($0) > -3 }
      .sorted { history.weight($0) > history.weight($1) }
  }

  func candidates() async throws -> [PublishEdit] {
    var edits = [PublishEdit]()
    let published = enabled.isDisjoint(with:[.incoming,.outgoing]) ? [] :
      older.filter { site.isArticle($0.path) && Self.published($0) }
    let index = enabled.contains(.incoming) && selected.count > 1
      ? try IncomingTerms(published,targets:selected) : nil
    for post in selected {
      try Task.checkCancellation()
      if enabled.contains(.prose) { edits += try await prose(post) }
      guard site.isArticle(post.path), Self.published(post) else { continue }
      for kind in [PublishCheck.outgoing, PublishCheck.incoming] where enabled.contains(kind) {
        edits += try linkOptions(post, older: published, kind: kind, excluding: edits, index:index)
      }
    }
    return edits
  }

  func review(automatic: Bool) async throws -> (edits: [PublishEdit], fallback: Bool, reason: String?) {
    do { return (try await run(), false, nil) }
    catch {
      try Task.checkCancellation()
      guard automatic, port != nil, jevKey == nil else { throw error }
      let local = Preflight(site: site, selected: selected, older: older, enabled: enabled,
                            port: nil, history: history)
      let reason = (error as? Failure)?.localizedDescription ?? "Decider couldn’t finish this review."
      return (try await local.run(), true, reason)
    }
  }

  func run() async throws -> [PublishEdit] {
    var kept = [PublishEdit]()
    for edit in try await candidates() {
      try Task.checkCancellation()
      if edit.kind != .prose && kept.filter({ $0.kind == edit.kind }).count >= 3 { continue }
      if try await approve(edit) { kept.append(edit) }
    }
    return kept
  }
}

extension Model {
  func applyPreflight(_ edits: [PublishEdit], for targetSite: Site) throws {
    guard site == targetSite, !busy, edits.allSatisfy({ $0.advice == nil }) else {
      throw Failure("Reopen Review & Polish for this site.")
    }
    var drafts = [String: Draft]()
    for edit in edits {
      for post in [edit.source, edit.target].compactMap({ $0 }) {
        let d = try linkDraft(post.id)
        guard d.text.utf8.elementsEqual(post.text.utf8) else {
          throw Failure("A post changed. Run the checks again.")
        }
        drafts[post.id] = d
      }
    }
    let groups = Dictionary(grouping: edits, by: { $0.source.id })
    for (path, changes) in groups {
      guard let source = changes.first?.source, let d = drafts[path] else { continue }
      let body = NSMutableString(string: source.body)
      for change in changes.sorted(by: { $0.range.location > $1.range.location }) {
        body.replaceCharacters(in: change.range, with: change.replacement)
      }
      try saveSuggestion(source, draft: d, text: source.meta + (body as String))
    }
  }
}

struct PublishReview: View {
  let look: Look
  let edits: [PublishEdit]
  @Binding var accepted: Set<UUID>

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 12) {
        ForEach(PublishCheck.allCases, id: \.self) { kind in
          let rows = edits.filter { $0.kind == kind }
          if !rows.isEmpty {
            Text(kind.rawValue + " · \(rows.count)").font(.headline).foregroundStyle(look.accent)
            ForEach(rows) { edit in
              if let advice = edit.advice {
                VStack(alignment: .leading, spacing: 5) {
                  Text("Line \(edit.line.id) · Review manually").font(.callout.bold())
                    .foregroundStyle(look.subtle)
                  Text(verbatim: edit.line.text)
                  Text(advice).foregroundStyle(look.accent)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
                  .background(look.canvas, in: RoundedRectangle(cornerRadius: 8))
              } else {
                Toggle(
                  isOn: Binding(
                    get: { accepted.contains(edit.id) },
                    set: { on in
                      if on { accepted.insert(edit.id) } else { accepted.remove(edit.id) }
                    })
                ) {
                  VStack(alignment: .leading, spacing: 5) {
                    Text(edit.source.title + " · Line \(edit.line.id)").font(.callout.bold())
                    if edit.kind == .prose {
                      Text(edit.line.text).strikethrough().foregroundStyle(look.subtle)
                    }
                    Text(edit.displayPreview(look)).fixedSize(horizontal: false, vertical: true)
                    if let target = edit.target {
                      Label(target.title, systemImage: "arrow.turn.down.right").foregroundStyle(
                        look.subtle)
                    }
                  }.frame(maxWidth: .infinity, alignment: .leading)
                }.toggleStyle(FoldToggle()).padding(12)
                  .background(look.canvas, in: RoundedRectangle(cornerRadius: 8))
              }
            }
          }
        }
      }.padding(.trailing, 8)
    }.frame(height: 340)
  }
}

struct PolishSheet: View {
  @ObservedObject var m: Model
  let look: Look
  @Environment(\.dismiss) private var dismiss
  @State private var checks = Set(PublishCheck.allCases)
  @State private var accepted = Set<UUID>()
  @State private var results: [PublishEdit]?
  @State private var issue = ""
  @State private var loaded = false
  @State private var showRules = false
  enum Engine: String {
    case rules = "Local rules"
    case decider = "Decider on this Mac"
    case jev = "Jev"
  }
  @State private var automatic = true
  @State private var fallback: String?
  @State private var engine = Engine.rules
  @State private var history = PolishHistory()
  @State private var confirmJev = false
  @State private var confirmReset = false
  @State private var generation = 0
  private func restart(_ next: Engine, auto: Bool = false) {
    automatic = auto
    fallback = nil
    results = nil
    accepted = []
    issue = ""
    engine = next
    generation += 1
  }
  private func markReviewed() {
    do { try SocialPlan.markReviewed(m.store, m.site, m.post) }
    catch { m.error = "Couldn’t save the review status for Social posts." }
  }
  private var key: String { "fold.polish.disabled." + m.site.slug }
  private var port: Int? { Decider.port(m.site) }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Review & Polish").font(.title3.bold())
        Spacer()
        Button("What gets checked?") { showRules.toggle() }
          .buttonStyle(.plain).foregroundStyle(look.accent)
          .popover(isPresented: $showRules) {
            VStack(alignment: .leading, spacing: 12) {
              Text("AI tells").font(.headline)
              Text(
                "Fold suggests shorter wording for stock openings and wordy phrases. It flags vague sources, inflated claims, formulaic contrasts, editorial asides, clichés and generic openings for you to review. These patterns can appear in anyone’s writing."
              )
              Text("Internal links").font(.headline)
              Text(
                "Fold looks for descriptive phrases already in your posts. It suggests up to three links each way, skipping existing links and older posts with local changes."
              )
              Text(
                "Fold also flags repeated passages, vague claims and unnecessary setup. You decide what to keep."
              )
              Text(
                "Local rules and Decider stay on your Mac.")
              Text("Learning on this site").font(.headline)
              Text(
                "Apply records checked edits as accepted and unchecked edits as skipped. After three more skips than accepts, Fold hides the same wording change or link to that destination. Cancel saves no votes."
              )
              if let totals = history.totals {
                ForEach(totals.keys.sorted(), id: \.self) { name in
                  if let v = totals[name], v.yes + v.no > 0 {
                    Text("\(name) · \(v.yes) accepted · \(v.no) rejected · \(100 * v.yes / (v.yes + v.no))%")
                      .font(.caption.monospacedDigit())
                  }
                }
              }
              if !history.votes.isEmpty {
                Button("Reset this site’s feedback…") {
                  showRules = false
                  confirmReset = true
                }
              }
            }.padding(20).frame(width: 350).fixedSize(horizontal: false, vertical: true)
          }
      }
      Text(fallback.map { "Local rules · \($0)" } ?? m.post.title).lineLimit(fallback == nil ? 1 : 2).foregroundStyle(look.subtle)
      HStack(spacing: 18) {
        ForEach(PublishCheck.allCases, id: \.self) { kind in
          Toggle(
            kind.rawValue,
            isOn: Binding(
              get: { checks.contains(kind) },
              set: { on in
                if on { checks.insert(kind) } else { checks.remove(kind) }
                restart(automatic && port != nil ? .decider : engine == .jev ? .rules : engine, auto: automatic)
                UserDefaults.standard.set(
                  PublishCheck.allCases.filter { !checks.contains($0) }.map(\.rawValue), forKey: key
                )
              })
          ).toggleStyle(FoldToggle())
        }
      }
      Divider()
      Group {
        if checks.isEmpty {
          Text("Choose a check above to review this post.")
        } else if !issue.isEmpty {
          Text(issue).foregroundStyle(.orange).textSelection(.enabled)
        } else if let results {
          if results.isEmpty {
            Text("No suggestions for this post.")
          } else {
            PublishReview(look: look, edits: results, accepted: $accepted)
          }
        } else {
          HStack {
            ProgressView().controlSize(.small)
            Text("Checking this post…")
          }
        }
      }.frame(maxWidth: .infinity).frame(height: 340)
      Divider()
      HStack {
        Text(engine.rawValue).foregroundStyle(look.subtle)
        Spacer()
        let actionable = (results ?? []).filter { $0.advice == nil }
        Button(actionable.isEmpty ? "Close" : "Cancel") {
          if actionable.isEmpty && results != nil && issue.isEmpty && !checks.isEmpty {
            markReviewed()
          }
          dismiss()
        }.keyboardShortcut(
          .cancelAction)
        if !actionable.isEmpty && issue.isEmpty {
          Button(accepted.isEmpty ? "Skip all" : "Apply \(accepted.count) to drafts") {
            do {
              try m.applyPreflight(actionable.filter { accepted.contains($0.id) }, for: m.site)
              var next = history
              next.record(actionable, accepted: accepted, reviewer: engine.rawValue)
              do { try m.store.save(next, PolishHistory.path(m.site)) } catch {
                results = nil
                issue = "Review finished, but Fold couldn’t save your feedback."
                return
              }
              markReviewed()
              dismiss()
            } catch {
              issue = error.localizedDescription
              accepted = []
            }
          }.buttonStyle(.foldPrimary)
            .help(
              "Checked changes are accepted. Unchecked suggestions count as skipped for this site.")
        }
      }
    }.padding(22).frame(width: 570).foregroundStyle(look.text).background(look.rail)
      .alert("Review with Jev?", isPresented: $confirmJev) {
        Button("Cancel", role: .cancel) {}
        Button("Run Jev") { restart(.jev) }
      } message: {
        Text(
          "Send candidate passages, proposed edits and link details to TypeSafe using your saved key. Usage may be billed. This choice lasts for this review."
        )
      }
      .alert("Reset review feedback for this site?", isPresented: $confirmReset) {
        Button("Cancel", role: .cancel) {}
        Button("Reset", role: .destructive) {
          do {
            try m.store.save(PolishHistory(), PolishHistory.path(m.site))
            history = PolishHistory()
            restart(port == nil ? .rules : .decider, auto: true)
          } catch { issue = error.localizedDescription }
        }
      }
      .onAppear {
        #if !VISUAL_TESTS
          history = PolishHistory.read(m.store, m.site)
          engine = port == nil ? .rules : .decider
          let disabled = UserDefaults.standard.stringArray(forKey: key) ?? []
          checks = Set(PublishCheck.allCases.filter { !disabled.contains($0.rawValue) })
        #endif
        loaded = true
      }.task(id: loaded ? generation : -1) {
        guard loaded, !checks.isEmpty else { return }
        let key = engine == .jev ? JevKey.get() : nil
        guard engine != .jev || key != nil else {
          issue = "Add your Jev API key in Settings → Optional tools → Internal links."
          return
        }
        guard engine != .decider || port != nil else {
          issue = "Enable Decider in Settings → Optional tools."
          return
        }
        let request = Preflight(
          site: m.site, selected: [m.post],
          older: m.posts.filter { !m.dirty.contains($0.id) && $0.id != m.selected?.id },
          enabled: checks, port: engine == .decider ? port : nil, jevKey: key, history: history)
        do {
          let (edits, usedRules, reason) = try await request.review(automatic: automatic)
          try Task.checkCancellation()
          if usedRules {
            engine = .rules
            fallback = reason
          }
          results = edits
          accepted = Set(edits.filter { $0.advice == nil }.map(\.id))
        } catch {
          if !Task.isCancelled { issue = error.localizedDescription }
        }
      }
  }
}
