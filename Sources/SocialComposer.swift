import SwiftUI

struct SocialComposer: View {
  let m: Model
  let post: Post
  let site: Site
  let plan: SocialPlan
  let item: ShareDraft
  let compare: Bool
  let look: Look
  let use: (String, SocialPick) -> Void
  @ObservedObject var catalog: ProviderCatalog
  @AppStorage("provider") private var provider = Provider.codex
  @AppStorage("fold.blindEval") private var blind = true
  @Environment(\.dismiss) private var dismiss
  @State private var instruction = ""
  @State private var chosen = [Int: String]()
  @State private var round: EditEval?
  @State private var issue = ""
  @State private var running = false
  @State private var jobs = [StreamJob]()
  @State private var token = UUID()

  private var options: [EvalModel] {
    let groups = ([provider] + Provider.allCases.filter { $0 != provider }).compactMap { p in
      catalog.entries[p].map { EvalModel.choices(p, entry: $0) }
    }
    let list = groups.compactMap(\.first) + groups.flatMap { $0.dropFirst() }
    return list.isEmpty ? [EvalModel(provider: provider, choice: .saved(provider))] : list
  }
  private var models: [EvalModel] {
    let options = options
    return (0..<(compare ? 3 : 1)).map { i in
      options.first(where: { $0.id == chosen[i] }) ?? options[i % options.count]
    }
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text(compare ? "Compare three drafts" : "Generate a post in my style").font(.title2.bold())
        Spacer()
        if compare && round == nil { Toggle("Blind", isOn: $blind).toggleStyle(FoldToggle()) }
        Button(running ? "Stop" : "Close") {
          stop()
          dismiss()
        }.keyboardShortcut(.cancelAction)
      }
      Text(post.title).lineLimit(1).foregroundStyle(look.subtle)
      Text("\(item.isThread ? "X thread" : item.network.rawValue) · \(item.angle)").font(.headline)
      if let round {
        HStack(alignment: .top, spacing: 10) {
          ForEach(round.entries.indices, id: \.self) { i in
            let entry = round.entries[i]
            VStack(alignment: .leading, spacing: 12) {
              Text(round.name(i)).foregroundStyle(look.accent).bold()
              ScrollView {
                Text(verbatim: entry.answer).textSelection(.enabled).lineSpacing(4)
                  .frame(maxWidth: .infinity, alignment: .leading)
              }
              if round.closed {
                if entry.id == round.winner { Label("Added to draft", systemImage: "checkmark") }
              } else {
                Button(compare ? "Pick \(round.letter(i))" : "Use draft") { pick(entry, round) }
                  .buttonStyle(.foldPrimary)
              }
            }.padding(14).frame(maxWidth: .infinity).background(
              look.rail, in: RoundedRectangle(cornerRadius: 10))
          }
        }
        if !round.closed {
          Button("Try again") {
            self.round = nil
            issue = ""
          }
        }
      } else if running {
        Spacer()
        ProgressView(compare ? "Writing three versions…" : "Writing in your style…").frame(
          maxWidth: .infinity)
        Spacer()
      } else {
        Text(plan.objective).foregroundStyle(look.subtle)
        TextField("Anything to emphasize?", text: $instruction)
        ForEach(models.indices, id: \.self) { i in
          Picker("Model \(i+1)", selection: Binding(get: { models[i].id }, set: { chosen[i] = $0 }))
          {
            ForEach(options) { model in Text(model.label).tag(model.id) }
          }
        }
        if compare && Set(models.map(\.id)).count < 3 {
          Text(
            "Repeated models try different openings. Only comparisons of distinct models count toward the scorecard."
          ).font(.callout)
        }
        Spacer()
        Text(
          "Sends this article, social context and writing guidance to the selected models. Your pick stays editable."
        ).foregroundStyle(look.subtle)
        Button(compare ? "Generate 3 posts" : "Generate post") { generate() }.buttonStyle(
          .foldPrimary)
      }
      if !issue.isEmpty { Text(issue).foregroundStyle(.red).lineLimit(3).textSelection(.enabled) }
    }.padding(24).frame(width: compare ? 930 : 540, height: 510)
      .background(look.canvas).foregroundStyle(look.text).foldControls(look)
      .onAppear { catalog.warm() }.onDisappear { stop() }
  }

  private func stop() {
    token = UUID()
    jobs.forEach { $0.stop() }
  }

  private func generate() {
    let selected = models
    let hidden = compare && blind
    let current = UUID()
    token = current
    issue = ""
    let system: String
    do {
      let guides = try m.settings.plan(site, task: .social, request: item.angle + " " + instruction)
      system = m.settings.instructions(site, .social, guides)
    } catch {
      issue = error.localizedDescription
      return
    }
    let prompt = plan.request(item, post: post, instruction: instruction)
    let repeated = Set(selected.map(\.id)).count < selected.count
    let tasks = selected.map { _ in StreamJob() }
    jobs = tasks
    running = true
    Task { @MainActor in
      var result = EditEval(blind: hidden, total: selected.count, request: instruction)
      await withTaskGroup(of: Turn.self) { group in
        for (index, model) in selected.enumerated() {
          let opening = ["the outcome", "the problem", "a concrete detail"][index]
          let request = (repeated ? "Open with \(opening).\n" : "") + prompt
          group.addTask {
            var turn = Turn(
              provider: model.provider, choice: model.choice, request: request,
              quotes: [], sources: [], target: nil, snapshot: "")
            do {
              try tasks[index].run(model.provider, request, system: system, choice: model.choice) {
                turn.answer += $0
              }
              turn.answer = turn.answer.trimmingCharacters(in: .whitespacesAndNewlines)
              turn.complete = !turn.answer.isEmpty
              if !turn.complete { turn.note = "No text returned." }
            } catch { turn.note = error.localizedDescription }
            return turn
          }
        }
        for await turn in group {
          result.finished += 1
          if turn.complete {
            result.entries.append(turn)
          } else if token == current {
            issue = hidden ? "A model couldn’t finish. You can retry." : turn.note
          }
        }
      }
      guard token == current else { return }
      jobs = []
      running = false
      if hidden { result.entries.shuffle() }
      if !result.entries.isEmpty { round = result }
    }
  }

  private func pick(_ entry: Turn, _ result: EditEval) {
    guard round?.closed == false else { return }
    let labels = result.entries.map(\.modelLabel)
    if result.ready && Set(labels).count == labels.count {
      do {
        var scores = try EvalScores.load(m.store)
        scores.record(result, winner: entry)
        try m.store.save(scores, EvalScores.path)
      } catch { issue = "Draft saved in the editor. Couldn’t save the scorecard vote." }
    }
    use(
      entry.answer,
      SocialPick(angle: item.angle, model: entry.modelLabel, compared: labels, blind: result.blind))
    round?.winner = entry.id
    round?.closed = true
    if !compare && issue.isEmpty { dismiss() }
  }
}
