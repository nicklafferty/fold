import SwiftUI

struct BlindPick: Codable, Equatable {
  var currentFirst: Bool
  var prediction: String?
  var human: String?
  var orderSensitive: Bool = false
  static func resolve(_ choice: String, currentFirst: Bool) -> String {
    if choice == "tie" { return "Tie" }
    return (choice == "A") == currentFirst ? "Current" : "Baseline"
  }
  static func predict(
    _ round: TrialRound, port: Int, client: Decider = .shared,
    currentFirst: Bool = Bool.random()
  ) async throws -> Self {
    var answers = [String]()
    for order in [currentFirst, !currentFirst] {
      let first = order ? round.current : round.baseline
      let second = order ? round.baseline : round.current
      let state = "Author's original\n" + round.original.text + "\nA\n" + first + "\nB\n" + second
      let vote = try await client.choose(
        port, state,
        "Which alternative would this author prefer for faithfulness, cadence, vocabulary and level of detail? Avoid rewarding length. Choose tie when indistinguishable.",
        ["A", "B", "tie"], fresh: true)
      answers.append(resolve(vote.label, currentFirst: order))
    }
    let stable = answers[0] == answers[1]
    return Self(
      currentFirst: currentFirst, prediction: stable ? answers[0] : nil, orderSensitive: !stable)
  }
}

extension VoiceTrial {
  var finishedVoting: Bool {
    guard let picks, picks.count == rounds.count else { return false }
    return picks.allSatisfy { $0.human != nil }
  }
  static func agreement(_ trials: [Self]) -> String {
    let all = trials.flatMap { $0.picks ?? [] }.filter { $0.human != nil }
    let judged = all.filter { $0.prediction != nil && $0.prediction != "Tie" && $0.human != "Tie" }
    let matches = judged.filter { $0.prediction == $0.human }.count
    let order = all.filter(\.orderSensitive).count
    let current = all.filter { $0.human == "Current" }.count
    let decisive = all.filter { $0.human != "Tie" }.count
    return
      "Your picks · current \(current)/\(decisive) decisive   ·   Decider agreed \(matches)/\(judged.count)   ·   Order flips \(order)"
  }
}

struct BlindReview: View {
  @ObservedObject var m: Model
  @State var trial: VoiceTrial
  @Environment(\.dismiss) var dismiss
  @AppStorage("folioLook") var look = Look.midnight
  @State private var status = ""
  @State private var error = ""
  @State private var task: Task<Void, Never>?
  @State private var setup = false

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Which sounds like you?").font(.title2.bold())
        Spacer()
        Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
      }
      if trial.finishedVoting {
        Text(VoiceTrial.agreement([trial])).foregroundStyle(look.accent)
        Text(
          "Agreement excludes ties and order flips. Your votes are separate from the automated judges."
        ).foregroundStyle(look.subtle)
        ForEach(trial.rounds.indices, id: \.self) { i in
          if let pick = trial.picks?[i] {
            Divider()
            Text(trial.rounds[i].original.title).bold()
            let answer = pick.orderSensitive ? "changed with order" : (pick.prediction ?? "skipped")
            Text(verbatim: "You chose \(pick.human ?? "")   ·   Decider \(answer)")
          }
        }
        Spacer()
      } else if task != nil {
        Spacer()
        ProgressView(status).frame(maxWidth: .infinity)
        Spacer()
      } else if let picks = trial.picks, let index = picks.firstIndex(where: { $0.human == nil }) {
        let round = trial.rounds[index]
        let pick = picks[index]
        Text("Passage \(index+1) of \(picks.count) · " + round.original.title).lineLimit(1)
        DisclosureGroup("Original passage") {
          ScrollView { Text(round.original.text).textSelection(.enabled) }.frame(maxHeight: 105)
        }
        HStack(alignment: .top, spacing: 16) {
          option("A", pick.currentFirst ? round.current : round.baseline, index)
          option("B", pick.currentFirst ? round.baseline : round.current, index)
        }
        Button("Too close to call") { vote("tie", index) }.frame(maxWidth: .infinity)
      } else {
        Text(
          "Decider reads both drafts in both orders. You’ll see its pick after you vote."
        )
        .fixedSize(horizontal: false, vertical: true)
        if setup || Decider.port(m.site) == nil {
          ScrollView {
            DeciderSetup(site: m.site, action: "Enable & compare", ready: { port in
              setup = false
              predict(verified: port)
            })
          }
        } else {
          Button("Start local prediction") { predict() }.buttonStyle(.borderedProminent)
          Spacer()
        }
        Button("Vote without Decider") {
          save(trial.rounds.map { _ in BlindPick(currentFirst: Bool.random()) })
        }
      }
      if !error.isEmpty { Text(error).foregroundStyle(.orange) }
    }.padding(26).frame(width: 750, height: 575).background(look.canvas).foregroundStyle(look.text)
      .onDisappear { task?.cancel() }
      .onAppear { if trial.picks == nil && Decider.port(m.site) != nil { predict() } }
  }
  func option(_ name: String, _ text: String, _ i: Int) -> some View {
    VStack(alignment: .leading, spacing: 12) {
      ScrollView {
        Text(verbatim: text).lineSpacing(5).frame(maxWidth: .infinity, alignment: .leading)
          .textSelection(.enabled)
      }.padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).background(
        look.rail, in: RoundedRectangle(cornerRadius: 10))
      Button("Choose " + name) { vote(name, i) }.buttonStyle(.borderedProminent)
    }
  }
  func save(_ choices: [BlindPick]) {
    do {
      var all = try VoiceTrial.load(m.store, m.site)
      guard let i = all.firstIndex(where: { $0.id == trial.id }), all[i].picks == trial.picks
      else { throw Failure("Test history changed. Reopen the comparison.") }
      all[i].picks = choices
      try m.store.save(all, VoiceTrial.file(m.site))
      trial = all[i]
      error = ""
    } catch { self.error = error.localizedDescription }
  }
  func vote(_ label: String, _ index: Int) {
    guard var choices = trial.picks, choices[index].human == nil else { return }
    choices[index].human = BlindPick.resolve(label, currentFirst: choices[index].currentFirst)
    save(choices)
  }
  func predict(verified: Int? = nil) {
    guard task == nil else { return }
    task = Task {
      defer { task = nil }
      do {
        let port: Int
        if let verified { port = verified } else { port = try await Decider.shared.connect(m.site) }
        var choices = [BlindPick]()
        for round in trial.rounds {
          status = "Checking both orders · \(choices.count+1) of \(trial.rounds.count)"
          choices.append(try await BlindPick.predict(round, port: port))
        }
        try Task.checkCancellation()
        save(choices)
      } catch {
        self.error = error.localizedDescription
        setup = true
      }
    }
  }
}
