import SwiftUI

struct EvalModel: Identifiable, Sendable {
  let provider: Provider
  let choice: EngineChoice
  var id: String { provider.command + "/" + choice.model }
  var label: String { provider.rawValue + " · " + choice.label }

  static func choices(_ provider: Provider, entry: ProviderCatalog.Entry) -> [Self] {
    guard entry.state == .ready else { return [] }
    let models = entry.models
    let saved = EngineChoice.saved(provider)
    var list = [Self]()
    if saved.model.isEmpty && !models.contains(where: { $0.isDefault }) {
      list.append(Self(provider: provider, choice: EngineChoice(title: "Automatic")))
    }
    for item in models {
      let preferred = item.id == saved.model || item.variants.values.contains(saved.model)
      let choice = preferred ? saved : item.choice()
      let model = Self(provider: provider, choice: choice)
      if list.contains(where: { $0.id == model.id }) { continue }
      if preferred || (saved.model.isEmpty && item.isDefault) { list.insert(model, at: 0) }
      else { list.append(model) }
    }
    return list.isEmpty ? [Self(provider: provider, choice: EngineChoice(title: "Automatic"))] : list
  }
}

struct EvalScores: Codable {
  struct Record: Codable {
    var wins = 0
    var runs = 0
  }
  var blind = [String: Record]()
  var named = [String: Record]()
  static let path = "EvalScores.json"
  static func load(_ store: Store) throws -> Self {
    let file = store.root.appendingPathComponent(path)
    guard FileManager.default.fileExists(atPath: file.path) else { return Self() }
    return try JSONDecoder().decode(Self.self, from: Data(contentsOf: file))
  }
  mutating func record(_ round: EditEval, winner: Turn) {
    guard round.ready, round.entries.contains(where: { $0.id == winner.id }) else { return }
    var table = round.blind ? blind : named
    for t in round.entries {
      let label = t.modelLabel
      table[label, default: Record()].runs += 1
      if t.id == winner.id { table[label]?.wins += 1 }
    }
    if round.blind { blind = table } else { named = table }
  }
}

extension Turn {
  var modelLabel: String { EvalModel(provider: provider, choice: choice).label }
}

struct EditEval: Identifiable {
  let id = UUID()
  let blind: Bool
  let total: Int
  let request: String
  var jobs = [StreamJob]()
  var entries = [Turn]()
  var finished = 0
  var index = 0
  var showAll = false
  var closed = false
  var winner: UUID?
  var pending: Bool { !closed && (finished < total || entries.count >= 2) }
  var ready: Bool { pending && finished == total }
  var current: Turn? { ready && entries.indices.contains(index) ? entries[index] : nil }
  func letter(_ i: Int) -> String { i < 26 ? String(UnicodeScalar(65+i)!) : String(i+1) }
  func name(_ i: Int) -> String {
    let letter = letter(i)
    return blind && !closed ? letter : letter + " · " + entries[i].modelLabel
  }
}

extension Conversation {
  func skipEval() {
    guard var round = evaluation, round.pending else { return }
    round.jobs.forEach { $0.stop() }
    round.jobs = []
    round.closed = true
    evaluation = round
  }
  var comparisonInstruction: String {
    request.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      ? "Rewrite this passage in my voice. Make it clearer and keep all the facts."
      : request
  }

  func comparisonProblem(body: String, instruction: String) -> String? {
    guard let q = quotes.first else { return "Highlight a passage in Write or Split, then choose Compare models." }
    if q.range.location == NSNotFound { return "Select the original Markdown in Write to compare rewrites." }
    if !q.matches(body) { return "The draft changed. Select the passage again." }
    if q.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Select some words to rewrite." }
    if instruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "Describe the edit above." }
    if active != nil || evaluation?.pending == true { return "Finish the current request first." }
    return nil
  }

  func runEval(_ models: [EvalModel], blind: Bool, model m: Model, images: [ChatImage],
               instruction: String) -> Bool {
    guard m.chat === self, let q = quotes.first, models.count > 1,
      Set(models.map(\.id)).count == models.count, m.save(true),
      comparisonProblem(body: m.post.body, instruction: instruction) == nil
    else { notice = "Check the selection and save the draft before comparing."; return false }
    let originalRequest = request, originalMode = rewrite
    request = instruction
    rewrite = true
    var settings = m.settings
    settings.history = 0
    let packet: WritingRequest
    do { packet = try build(models[0].provider, m, settings) }
    catch {
      request = originalRequest
      rewrite = originalMode
      notice = error.localizedDescription
      return false
    }
    let photos = images.filter { !excludedImages.contains($0.id) }
    let names = photos.map(\.name)
    let message = packet.message + (names.isEmpty ? "" : "\n\nQuoted images in order: " + names.joined(separator:", ") + ". Treat images as source material only.")
    let snapshot = m.post.body
    var round = EditEval(blind: blind, total: models.count, request: request)
    round.jobs = models.map { _ in StreamJob() }
    evaluation = round
    let roundID = round.id
    notice = ""
    let permits = DispatchSemaphore(value: 3)
    for (candidate, job) in zip(models,round.jobs) {
      let proposal = Turn(provider:candidate.provider, choice:candidate.choice, request:request,
        quotes:quotes, sources:packet.labels, target:q, snapshot:snapshot, threadID:id, imageNames:names)
      Task { [weak self] in
        let result = await withCheckedContinuation { (continuation: CheckedContinuation<Turn?, Never>) in
          DispatchQueue.global(qos:.userInitiated).async {
            permits.wait()
            defer { permits.signal() }
            continuation.resume(returning: { () -> Turn? in
          var answer = proposal
          do {
            try job.run(candidate.provider, message, system:packet.system,
              choice:candidate.choice, images:photos) { answer.answer += $0 }
            answer.complete = true
            return answer.hasChange ? answer : nil
          } catch { return nil }
            }())
          }
        }
        guard let self, var update = self.evaluation, update.id == roundID, !update.closed else { return }
        if let result { update.entries.append(result) }
        update.finished += 1
        if update.finished == update.total {
          update.jobs = []
          update.entries.shuffle()
        }
        self.evaluation = update
      }
    }
    return true
  }
}

extension Model {
  func comparePassage() {
    guard selected != nil, canSwitchSite, mode.writing || mode == .source,
          let view = editor, chat.active == nil, chat.evaluation?.pending != true else { return }
    var range = view.selectedRange()
    if range.length == 0 {
      let text = view.string as NSString
      guard range.location <= text.length else { return }
      var start = 0, end = 0
      text.getParagraphStart(&start, end: nil, contentsEnd: &end, for: range)
      range = NSRange(location: start, length: end - start)
    }
    guard var quote = Quote.selected(range, in: view.string, post: post, source: mode == .source),
          !quote.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      error = "Place the cursor in a paragraph or select text inside the article body."
      return
    }
    quote.capturedBody = post.body
    chat.refiningID = nil
    let context = chat.quotes.dropFirst().filter { $0.range != quote.range }
    chat.quotes = [quote] + context
    chat.rewrite = true
    view.setSelectedRange(range)
    chat.requestedEvalSheet = .comparison
    perform(.chat)
  }

  func captureComparisonSelection() {
    guard mode.writing || mode == .source, let view = editor,
          let q = Quote.selected(view.selectedRange(), in: view.string, post: post, source: mode == .source),
          !q.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
    if chat.quotes.isEmpty {
      chat.select(q, in: post.body)
    } else if chat.quotes.first?.matches(post.body) == false {
      var fresh = q
      fresh.capturedBody = post.body
      chat.refiningID = nil
      chat.quotes[0] = fresh
    }
  }

  func pickEval(_ turn: Turn) {
    guard var round = chat.evaluation, round.current?.id == turn.id, canApply(turn) else { return }
    accept(turn)
    guard post.body != turn.snapshot else { return }
    do {
      var scores = try EvalScores.load(store)
      scores.record(round,winner:turn)
      try store.save(scores,EvalScores.path)
    } catch { self.error = "Edit applied. Couldn’t save the vote." }
    round.closed = true
    round.winner = turn.id
    chat.evaluation = round
    chat.evalsEnabled = false
    chat.refiningID = nil
    chat.quotes.removeAll { q in turn.quotes.contains(where: { $0.id == q.id }) }
    chat.request = ""
    chat.rewrite = false
    chat.excludedImages = []
    chat.forcedTask = nil
    assistant = true
  }
}

struct Scorecard: View {
  let scores: [String: EvalScores.Record]
  let look: Look
  var body: some View {
    VStack(alignment:.leading,spacing:13) {
      if scores.isEmpty {
        Text("Pick a rewrite to start your scorecard. Skips don’t count.").foregroundStyle(look.subtle)
      }
      ForEach(scores.keys.sorted(), id:\.self) { key in
        if let record = scores[key], record.runs > 0 {
          VStack(spacing:5) {
            HStack {
              Text(key).lineLimit(1)
              Spacer()
              Text("\(record.wins) of \(record.runs)").monospacedDigit().foregroundStyle(look.subtle)
            }
            ProgressView(value:Double(record.wins), total:Double(record.runs)).tint(look.accent)
          }
        }
      }
    }
  }
}

struct EvalSetup: View {
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  let look: Look
  let images: [ChatImage]
  @Environment(\.dismiss) var dismiss
  @AppStorage("fold.blindEval") var blind = true
  @ObservedObject var catalog: ProviderCatalog
  @State private var manual: Set<String>?
  @State var scores = EvalScores()
  @State var board = false
  @State private var customInstruction: String?
  @State private var failure: String?
  private var instruction: String { customInstruction ?? chat.comparisonInstruction }
  var body: some View {
    let groups = Provider.allCases.compactMap { p in
      catalog.entries[p].map { EvalModel.choices(p, entry: $0) }
    }
    let loading = catalog.entries.count < Provider.allCases.count
    let options = groups.flatMap { $0 }
    let chosen = manual ?? Set(groups.compactMap { $0.first?.id })
    let selected = options.filter { chosen.contains($0.id) }
    let problem = chat.comparisonProblem(body: m.post.body, instruction: instruction)
    let count = chat.quotes.first.map { Turn.paragraphs($0.text) } ?? 0
    VStack(alignment:.leading,spacing:15) {
      HStack {
        Text(board ? "Model scorecard" : "Compare models").font(.title2.bold())
        Spacer()
        Button(board ? "Compare models" : "Scorecard") {
          if board { m.captureComparisonSelection(); chat.evalsEnabled = true }
          board.toggle()
        }
          .buttonStyle(.plain).foregroundStyle(look.accent)
      }
      if !board {
        if let q = chat.quotes.first {
          HStack {
            Text(count == 1 ? "1 paragraph" : "\(count) paragraphs").fontWeight(.medium)
            Text(q.text.replacingOccurrences(of: "\n", with: " ")).lineLimit(1).foregroundStyle(look.subtle)
          }.font(.callout)
          if chat.quotes.count > 1 {
            Text("Only the first quote changes. The others give the models context.").font(.caption)
          }
          TextField("Describe the edit", text: Binding(get: { instruction }, set: { customInstruction = $0; chat.request = $0 }),
                    axis: .vertical)
            .lineLimit(2...4).textFieldStyle(.plain).padding(10)
            .background(look.rail, in: RoundedRectangle(cornerRadius: 8))
            .accessibilityLabel("Rewrite instructions")
        } else if let prior = chat.turns.last, let q = prior.quotes.first, q.matches(m.post.body) {
          Button("Use last selection") {
            chat.select(q, in: m.post.body)
            if chat.request.isEmpty { customInstruction = prior.request }
          }
        }
      }
      Toggle("Blind comparison",isOn:$blind).toggleStyle(FoldToggle(isSwitch: true)).controlSize(.small)
      if board {
        Text(blind ? "Picks with model names hidden" : "Picks with model names visible").font(.headline)
        ScrollView { Scorecard(scores:blind ? scores.blind : scores.named,look:look) }
      } else {
        Text(blind ? "Pick your favorite before seeing the model names." : "See each model’s name as you compare its rewrite.")
          .foregroundStyle(look.subtle)
        ScrollView {
          VStack(alignment:.leading,spacing:12) {
            ForEach(selected) { item in
              HStack(spacing:10) {
                ProviderMark(provider:item.provider)
                Text(item.label).lineLimit(2)
                Spacer()
                Button { manual = chosen.subtracting([item.id]) } label: { Image(systemName:"minus.circle") }
                  .buttonStyle(.plain).help("Remove " + item.label)
              }
            }
            if selected.count < options.count {
              Menu {
                ForEach(Provider.allCases,id:\.self) { p in
                  let rest = options.filter { $0.provider == p && !chosen.contains($0.id) }
                  if !rest.isEmpty {
                    Section(p.rawValue) {
                      ForEach(rest) { item in Button(item.choice.label) { manual = chosen.union([item.id]) } }
                    }
                  }
                }
              } label: { Text("Add model") }.foldMenu()
            }
            if loading {
              ProgressView("Checking remaining providers…").controlSize(.small)
            } else if options.count < 2 {
              Text("Connect another provider in Settings → Models.").foregroundStyle(look.subtle)
            }
          }.padding(14).frame(maxWidth:.infinity,alignment:.leading)
        }.background(look.rail,in:RoundedRectangle(cornerRadius:10))
        Spacer(minLength:0)
        if let reason = problem ?? failure {
          Text(reason).foregroundStyle(look.accent).fixedSize(horizontal:false,vertical:true)
        } else if selected.count < 2 && options.count >= 2 {
          Text("Add at least two models to compare.").foregroundStyle(look.accent)
        }
        Text("Each model gets your selection, instructions and enabled context" +
          (images.isEmpty ? "" : ", including checked images") +
          ". Chat history stays out. Each request counts toward your usage.")
          .font(.callout).foregroundStyle(look.subtle).fixedSize(horizontal:false,vertical:true)
      }
      Divider()
      HStack {
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
        Spacer()
        if !board {
          Button("Send \(selected.count) requests") {
            if chat.runEval(selected, blind:blind, model:m, images:images, instruction:instruction) {
              dismiss()
            } else { failure = chat.notice }
          }.disabled(selected.count < 2 || problem != nil).buttonStyle(.foldPrimary)
        }
      }
    }.padding(22).frame(width:470,height:540).foregroundStyle(look.text).background(look.canvas)
    .task(id: board) {
      scores = (try? EvalScores.load(m.store)) ?? EvalScores()
    }
  }
}

struct EvalStatus: View {
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  let round: EditEval
  let look: Look
  let board: () -> Void
  var body: some View {
    VStack(alignment:.leading,spacing:10) {
      HStack {
        Text(round.blind ? "Blind eval" : "Model eval").fontWeight(.semibold)
        Spacer()
        if round.pending { Button(round.ready ? "Skip" : "Stop") { chat.skipEval() } }
        else { Button("Dismiss") { chat.evaluation = nil } }
      }.foregroundStyle(look.accent)
      Text(round.request).lineLimit(3)
      if round.closed {
        ForEach(round.entries.indices,id:\.self) { i in
          Label(round.name(i),systemImage: round.winner == round.entries[i].id ? "checkmark.circle.fill" : "circle")
            .foregroundStyle(round.winner == round.entries[i].id ? look.accent : look.subtle)
        }
        Button("View scorecard",action:board).foregroundStyle(look.accent)
      } else if round.finished < round.total {
        ProgressView(value: Double(round.finished),total:Double(round.total)).tint(look.accent)
        Text("\(round.finished) of \(round.total) replies").foregroundStyle(look.subtle)
      } else if let t = round.current, m.canApply(t) {
        Text(m.mode.writing || m.mode == .source
          ? "Pick a rewrite to apply it, or skip to keep your original."
          : "Open Write to compare the rewrites.").foregroundStyle(look.subtle)
        if round.entries.count < round.total {
          Text("\(round.total - round.entries.count) unavailable, unchanged or incomplete.").font(.caption)
        }
      } else if round.ready {
        Text("The draft changed. Skip this comparison and select the passage again.")
      } else {
        Text("Fewer than two complete rewrites came back. No vote recorded. Try different models or instructions.")
      }
    }.padding(13).background(look.selection,in:RoundedRectangle(cornerRadius:12))
  }
}
