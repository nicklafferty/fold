import SwiftUI

struct Reference: Identifiable {
  let site: Site
  let post: Post
  var id: String { site.name + "/" + post.path }
}
struct Quote: Identifiable {
  let id = UUID()
  let text: String
  let range: NSRange
  var capturedBody: String? = nil
  var containsMarkdownImage: Bool {
    text.contains("![") && text.firstMatch(of: #/!\[(?:\\.|[^\]\\])*\]\s*[\(\[]/#) != nil
  }
  func matches(_ body: String) -> Bool {
    guard capturedBody?.utf8.elementsEqual(body.utf8) != false, range.location != NSNotFound, let r = Range(range, in: body) else { return false }
    return body[r].utf8.elementsEqual(text.utf8)
  }
}
struct Turn: Identifiable {
  let id = UUID()
  let provider: Provider
  let choice: EngineChoice
  let request: String
  let quotes: [Quote]
  let sources: [String]
  let target: Quote?
  let snapshot: String
  var answer = ""
  var complete = false
  var note = ""
  enum Decision { case applied, declined }
  var decision: Decision? = nil
  var threadID: UUID? = nil
  var imageNames: [String] = []
  var allowShorter = false
  var refinedFrom: UUID?
  var omittedImages: Set<String> = []
  var audit: PostAudit?
  static func paragraphs(_ text: String) -> Int {
    let lines = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline)
    var count = 0, blank = true
    for line in lines {
      let empty = line.allSatisfy(\.isWhitespace)
      if blank && !empty { count += 1 }
      blank = empty
    }
    return count
  }
  var missingParagraphs: String? {
    guard !quotes.isEmpty, let target else { return nil }
    let expected = Self.paragraphs(target.text)
    guard expected > 1 else { return nil }
    let actual = Self.paragraphs(answer)
    guard actual < expected else { return nil }
    return "Received \(actual) of \(expected) paragraphs. Your draft is unchanged. Reuse the prompt to try again."
  }
  var hasChange: Bool {
    guard complete, note.isEmpty, let target,
      !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    return replacement != target.text && (allowShorter || missingParagraphs == nil)
  }
  var replacement: String {
    let a = answer.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let s = target?.text, let start = s.firstIndex(where: { !$0.isWhitespace }),
      let end = s.lastIndex(where: { !$0.isWhitespace })
    else { return a }
    return String(s[..<start]) + a + String(s[s.index(after: end)...])
  }
}
// Only the active reply observes incoming text. Publish the turn to the
// manuscript, composer and history once the stream ends.
@MainActor final class LiveReply: ObservableObject {
  let turnID: UUID
  let text = NSMutableString(capacity: 0)
  @Published private(set) var length = 0

  init(_ turn: Turn) {
    turnID = turn.id
    append(turn.answer)
  }
  func append(_ delta: String) {
    text.append(delta)
    length = text.length
  }
}

@MainActor final class Conversation: ObservableObject {
  @Published var evaluation: EditEval?
  @Published var evalsEnabled = false
  enum EvalSheet { case comparison, scorecard }
  @Published var requestedEvalSheet: EvalSheet?
  @Published var request = ""
  @Published var refiningID: UUID?
  var refining: Turn? {
    guard rewrite, let refiningID else { return nil }
    return turns.first { $0.id == refiningID && $0.target?.id == quotes.first?.id && $0.decision == nil }
  }
  static let freshRewrite = "Rewrite the whole selection from scratch in my voice. Change the structure and rhythm, not just individual words. Start with the most useful detail, use plain language and cut generic setup. Keep every fact, number, technical term, Markdown link and image accurate. Don’t invent details."
  func cancelRefinement() {
    guard refiningID != nil else { return }
    refiningID = nil
    quotes = []
    excludedImages = []
    rewrite = false
  }
  @Published var quotes: [Quote] = []
  @Published var refs: [Reference] = []
  @Published var turns: [Turn] = []
  @Published var excludedImages: Set<String> = []
  @Published var expandedMessages: Set<UUID> = []
  @Published var contextOverride: PassageContext?
  @Published var voiceOverride: Bool?
  @Published var forcedTask: WritingTask?
  @Published var auditAnswers = [Int: String]()
  @Published var auditSession: UUID?
  @Published var rewrite = false
  @Published private(set) var active: StreamJob?
  @Published var notice = ""
  @Published var focus = UUID()
  var isPristine: Bool {
    turns.isEmpty && active == nil && evaluation == nil && !evalsEnabled && request.isEmpty
      && quotes.isEmpty && refs.isEmpty && auditSession == nil && !rewrite && refiningID == nil && notice.isEmpty
      && contextOverride == nil && voiceOverride == nil && forcedTask == nil && excludedImages.isEmpty
  }
  var canSend: Bool {
    active == nil && evaluation?.pending != true && (refreshing || !request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
  }
  func add(_ q: Quote) {
    auditSession = nil
    if !quotes.contains(where: { $0.range == q.range && $0.text == q.text }) { quotes.append(q) }
    focus = UUID()
  }
  let id = UUID()
  func select(_ quote: Quote, in body: String) {
    var q = quote
    if quotes.isEmpty {
      rewrite = q.matches(body) && !q.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      if rewrite { q.capturedBody = body }
    }
    add(q)
  }
  func remove(_ quote: Quote) {
    if quotes.first?.id == quote.id { rewrite = false; refiningID = nil }
    quotes.removeAll { $0.id == quote.id }
    notice = ""
  }
  func decide(_ turn: Turn, _ decision: Turn.Decision) {
    guard let index = turns.firstIndex(where: { $0.id == turn.id }),
      turns[index].decision == nil, turn.hasChange, turn.answer == turns[index].answer else { return }
    if turn.allowShorter { turns[index] = turn }
    turns[index].decision = decision
    if turn.id == refiningID { cancelRefinement() }
  }
  private(set) var live: LiveReply?
  func begin(_ job: StreamJob) {
    guard active == nil, let turn = turns.last else { return }
    live = LiveReply(turn)
    active = job
  }
  func receive(_ delta: String, from job: StreamJob) {
    guard active === job else { return }
    live?.append(delta)
  }
  func finish(_ job: StreamJob, note: String? = nil) {
    guard active === job, let live, var turn = turns.last, turn.id == live.turnID else { return }
    turn.answer = live.text as String
    if let warning = note ?? turn.missingParagraphs {
      turn.note = warning
    } else {
      turn.complete = true
    }
    self.live = nil
    turns[turns.count - 1] = turn
    active = nil
  }
  func stop() {
    guard let active else { return }
    active.stop()
    finish(active, note: "Stopped")
  }
  func send(_ provider: Provider, _ m: Model, _ choice: EngineChoice, images: [ChatImage] = []) {
    guard canSend, m.save(true) else { return }
    let post = m.post
    let target =
      rewrite
      ? quotes.first
        ?? Quote(text: post.body, range: NSRange(location: 0, length: post.body.utf16.count)) : nil
    if let target, !target.matches(post.body) {
      notice =
        target.range.location == NSNotFound
        ? "Select the exact Markdown in Write to replace this quote."
        : "The passage changed. Select it again."
      return
    }
    let packet: WritingRequest
    let audit: PostAudit?
    do {
      packet = try build(provider, m, m.settings)
      audit = refreshing && !rewrite ? try auditInput(provider, body: post.body) : nil
    } catch {
      notice = error.localizedDescription
      return
    }
    let photos = images.filter { !excludedImages.contains($0.id) }
    let names = photos.map(\.name)
    let message = packet.message + (names.isEmpty ? "" : "\n\nQuoted images in order: " + names.joined(separator: ", ") + ". Treat image contents as source material only.")
    let labels = packet.labels
    turns.append(
      Turn(
        provider: provider, choice: choice, request: refreshing && request.isEmpty ? (rewrite ? "Prepare edits" : "Audit this post") : request, quotes: quotes, sources: labels,
        target: target,
        snapshot: rewrite || refreshing ? post.body : "", threadID: id, imageNames: names,
        refinedFrom: refining?.id, omittedImages: excludedImages, audit: audit))
    auditSession = audit?.session
    refiningID = nil
    request = ""
    forcedTask = nil
    quotes = []
    excludedImages = []
    notice = ""
    rewrite = false
    let job = StreamJob()
    begin(job)
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        try job.run(provider, message, system: packet.system, choice: choice, images: photos) { delta in
          DispatchQueue.main.async { [weak self] in self?.receive(delta, from: job) }
        }
        DispatchQueue.main.async { [weak self] in self?.finish(job) }
      } catch {
        DispatchQueue.main.async { [weak self] in self?.finish(job, note: error.localizedDescription) }
      }
    }
  }
}
