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
  var hasChange: Bool {
    guard complete, note.isEmpty, let target,
      !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
    return replacement != target.text
  }
  var replacement: String {
    let a = answer.trimmingCharacters(in: .whitespacesAndNewlines)
    guard let s = target?.text, let start = s.firstIndex(where: { !$0.isWhitespace }),
      let end = s.lastIndex(where: { !$0.isWhitespace })
    else { return a }
    return String(s[..<start]) + a + String(s[s.index(after: end)...])
  }
}
@MainActor final class Conversation: ObservableObject {
  @Published var request = ""
  @Published var quotes: [Quote] = []
  @Published var refs: [Reference] = []
  @Published var turns: [Turn] = []
  @Published var fullOverride: Bool?
  @Published var voiceOverride: Bool?
  @Published var forcedTask: WritingTask?
  @Published var rewrite = false
  @Published var active: StreamJob?
  @Published var notice = ""
  @Published var focus = UUID()
  var canSend: Bool {
    active == nil && !request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }
  func add(_ q: Quote) {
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
    if quotes.first?.id == quote.id { rewrite = false }
    quotes.removeAll { $0.id == quote.id }
    notice = ""
  }
  func decide(_ turn: Turn, _ decision: Turn.Decision) {
    guard let index = turns.firstIndex(where: { $0.id == turn.id }),
      turns[index].decision == nil, turns[index].hasChange else { return }
    turns[index].decision = decision
  }
  func stop() {
    guard let active else { return }
    active.stop()
    self.active = nil
    turns[turns.count - 1].note = "Stopped"
  }
  func send(_ provider: Provider, _ m: Model, _ choice: EngineChoice) {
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
    do { packet = try build(provider, m, m.settings) } catch {
      notice = error.localizedDescription
      return
    }
    let labels = packet.labels
    turns.append(
      Turn(
        provider: provider, choice: choice, request: request, quotes: quotes, sources: labels,
        target: target,
        snapshot: rewrite ? post.body : "", threadID: id))
    request = ""
    forcedTask = nil
    quotes = []
    notice = ""
    rewrite = false
    let job = StreamJob()
    active = job
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      do {
        try job.run(provider, packet.message, system: packet.system, choice: choice) { delta in
          DispatchQueue.main.async { [weak self] in
            guard let self, self.active === job else { return }
            self.turns[self.turns.count - 1].answer += delta
          }
        }
        DispatchQueue.main.async { [weak self] in
          guard let self, self.active === job else { return }
          self.turns[self.turns.count - 1].complete = true
          self.active = nil
        }
      } catch {
        DispatchQueue.main.async { [weak self] in
          guard let self, self.active === job else { return }
          self.turns[self.turns.count - 1].note = error.localizedDescription
          self.active = nil
        }
      }
    }
  }
}
