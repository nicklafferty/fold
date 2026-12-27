import SwiftUI

struct VoiceWave: View {
  let look: Look
  var fraction: Double
  var body: some View {
    Canvas { ctx, size in
      let n = Int(size.width / 4)
      for i in 0..<n {
        let t = Double(i) / Double(n)
        let f = sin(t * 46) * 0.16 + cos(t * 19) * 0.34 + sin(t * 12) * 0.27 + 0.22
        let h = 4 + abs(f) * size.height * (0.5 + 0.46 * abs(cos(t * 91)))
        let bar = Path(
          roundedRect: CGRect(x: 4 * Double(i), y: (size.height - h) / 2, width: 2.3, height: h),
          cornerRadius: 1.1)
        ctx.fill(bar, with: .color(t < fraction ? look.accent : look.subtle.opacity(0.28)))
      }
    }.accessibilityHidden(true)
  }
}
struct Milestones: View {
  let look: Look
  let progress: VoiceProgress
  let hasProfile: Bool
  var body: some View {
    let n = progress.passages.count
    VStack(alignment: .leading, spacing: 17) {
      goal(
        "Writing samples", progress.words, 1000, "words",
        progress.words < 1000
          ? "Aim for \(1000-progress.words) more words. Shorter profiles can still compete."
          : "Sample goal reached. Keep your examples in one format.")
      goal(
        "Learn from edits", progress.editedPosts, 2, "posts",
        (progress.edits == 1 ? "1 saved edit. " : "\(progress.edits) saved edits. ")
          + (progress.editedPosts < 2
            ? (progress.editedPosts == 1
              ? "Save a cut or rewrite in one more post with ⌘S."
              : "Save a cut or rewrite in two posts with ⌘S.")
            : "Review your edits to draft optional writing rules."))
      goal(
        "Blind comparison", hasProfile ? min(3, n) : 0, 3, "posts",
        !hasProfile
          ? "Build your first profile to unlock testing."
          : n < 3
            ? (n == 2
              ? "Set aside one more post of at least 100 words."
              : "Set aside \(3-n) more unused posts of 100+ words each.")
            : "Ready. Choose three pieces you wrote outside the profile.")
    }
  }
  func goal(_ name: String, _ count: Int, _ target: Int, _ unit: String, _ note: String)
    -> some View
  {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Image(systemName: count >= target ? "checkmark.circle.fill" : "circle.dotted")
          .foregroundStyle(count >= target ? look.accent : look.subtle)
        Text(name).font(.headline)
        Spacer()
        Text(
          count > target
            ? "\(count.formatted()) \(unit) · goal \(target.formatted())"
            : "\(count.formatted()) / \(target.formatted()) \(unit)"
        ).font(
          .callout.monospacedDigit()
        ).foregroundStyle(look.subtle)
      }
      GeometryReader { geo in
        Capsule().fill(look.subtle.opacity(0.16)).overlay(alignment: .leading) {
          Capsule().fill(look.accent).frame(
            width: geo.size.width * min(1, Double(count) / Double(target)))
        }
      }.frame(height: 5)
      Text(note).font(.callout).foregroundStyle(look.subtle).fixedSize(
        horizontal: false, vertical: true)
    }
  }
}
struct VoiceStudio: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @AppStorage("folioLook") var look = Look.midnight
  @State var page = 0
  @State var trials = [VoiceTrial]()
  @State var progress: VoiceProgress?
  @State var chosen = Set<String>()
  @State var provider = Provider.codex
  @State var problem = ""
  @State var learning = false
  @State var building = false
  @State var inspecting = false
  @State var running = false
  @State var status = ""
  @State var completed = 0
  @State var job: StreamJob?
  @State var runID = UUID()
  @State var query = ""
  @State var opened: UUID?
  @State private var blind: VoiceTrial?
  var current: VoiceVersion { VoiceVersion(m.settings.rules(m.site)) }
  var previous: VoiceTrial? { VoiceTrial.prior(to: current, in: trials) }
  var baseline: VoiceVersion { previous?.current ?? .plain }
  var selected: [TestPassage] { (progress?.passages ?? []).filter { chosen.contains($0.id) } }
  let tabs = ["Progress", "Blind comparison", "Results"]
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 8) {
        HStack {
          Bookplate(color: look.accent)
          Text("Voice studio").font(.title3.bold())
        }.padding(.bottom, 22)
        ForEach(tabs.indices, id: \.self) { i in
          Button {
            page = i
            problem = ""
          } label: {
            HStack {
              Image(systemName: ["waveform", "rectangle.split.2x1", "chart.bar"][i]).frame(
                width: 19)
              Text(tabs[i])
              Spacer()
            }
            .padding(10).foregroundStyle(i == page ? look.accent : look.text).background(
              i == page ? look.selection : Color.clear, in: RoundedRectangle(cornerRadius: 7)
            ).contentShape(Rectangle())
          }.buttonStyle(.plain).disabled(running || progress == nil)
        }
        Spacer()
        Text(m.site.name).fontWeight(.medium).lineLimit(2)
        Text(trials.count == 1 ? "1 completed test" : "\(trials.count) completed tests")
          .foregroundStyle(look.subtle)
      }.padding(18).frame(width: 202).background(look.rail)
      VStack(alignment: .leading, spacing: 16) {
        Text(["Your writing voice", "Compare two versions", "Test history"][page]).font(
          .custom("InterVariable", size: 25).weight(.semibold))
        if let progress {
          if running {
            Spacer()
            VoiceWave(look: look, fraction: Double(completed) / 15).frame(height: 110)
            Text(status).font(.title3.weight(.medium))
            Text("\(completed) of 15 requests complete").foregroundStyle(look.subtle)
            Spacer()
          } else if page == 0 {
            VoiceWave(
              look: look,
              fraction: (min(1, Double(progress.words) / 1000)
                + min(1, Double(progress.editedPosts) / 2)
                + min(1, Double(progress.passages.count) / 3)) / 3
            ).frame(height: 82)
            Milestones(look: look, progress: progress, hasProfile: !current.text.isEmpty)
            Divider()
            HStack {
              Button(current.text.isEmpty ? "Build profile…" : "Update samples…") {
                m.profileOnly = true
                building = true
              }
              Button("Learn from edits…") { learning = true }
            }
            Text(
              trials.isEmpty
                ? "Only a profile and three unused posts are required. Edit goals help refine your next version."
                : (current.text == trials.first?.current.text
                  ? "Version tested. Update samples or approve new rules to challenge it."
                  : "New version ready. Test it against your last profile.")
            ).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
          } else if page == 1 {
            compare(progress)
          } else {
            results
          }
        } else if problem.isEmpty {
          ProgressView()
        }
        Spacer(minLength: 0)
        if !problem.isEmpty {
          Text(problem).foregroundStyle(.orange).lineLimit(3).textSelection(.enabled)
        }
        Divider()
        HStack {
          if running {
            Button("Stop test") { stop() }
          } else {
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            Spacer()
            if page == 0 {
              Button("Set up comparison") { page = 1 }.buttonStyle(.borderedProminent).disabled(
                current.text.isEmpty)
            } else if page == 1 {
              Button("Review inputs…") { inspecting = true }
              Button("Run 15 requests") { start() }.buttonStyle(.borderedProminent).disabled(
                chosen.count != 3 || current.text.isEmpty)
            }
          }
        }.controlSize(.large)
      }.padding(28).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.frame(width: 850, height: 606).background(look.canvas).foregroundStyle(look.text).tint(
      look.accent
    )
    .preferredColorScheme(look == .midnight ? .dark : .light)
    .sheet(item:$blind,onDismiss:reload) { BlindReview(m:m,trial:$0) }
    .sheet(isPresented: $learning, onDismiss: reload) { Learning(m: m) }
    .sheet(isPresented: $building, onDismiss: reload) { Onboarding(m: m) }
    .sheet(isPresented: $inspecting) { inputs }
    .onAppear {
      provider =
        Provider(rawValue: UserDefaults.standard.string(forKey: "provider") ?? "") ?? .codex
      reload()
    }
    .interactiveDismissDisabled(running).onDisappear { stop() }
  }
  func compare(_ p: VoiceProgress) -> some View {
    VStack(alignment: .leading, spacing: 10) {
      if current.text.isEmpty {
        Text("Build a profile in Progress first.").foregroundStyle(look.accent)
      }
      Text(
        previous.map { "Current profile vs. version tested " + $0.date.formatted() }
          ?? "Current profile vs. no style guidance"
      ).font(.headline)
      Text(
        "Choose three posts outside both profiles. One outline per post, two drafts, two anonymous votes in opposite orders. Includes saved profile and rules even when off in chat."
      ).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      HStack {
        TextField("Filter by title, author or path", text: $query)
        Text("\(chosen.count) / 3 selected").monospacedDigit()
        Button("Clear") { chosen = [] }
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if p.passages.count < 3 {
            Text(
              p.passages.count == 2
                ? "Leave one more post of at least 100 words out of both versions."
                : "Leave \(3-p.passages.count) more posts of at least 100 words out of both versions."
            ).foregroundStyle(look.accent).padding(.vertical)
          }
          ForEach(
            p.passages.filter {
              query.isEmpty
                || ($0.author + " " + $0.title + " " + $0.id).localizedCaseInsensitiveContains(
                  query)
            }
          ) { sample in
            Toggle(
              isOn: Binding(
                get: { chosen.contains(sample.id) },
                set: { on in if on { chosen.insert(sample.id) } else { chosen.remove(sample.id) } })
            ) {
              VStack(alignment: .leading, spacing: 3) {
                Text(sample.title).lineLimit(1)
                Text(sample.author + "  " + sample.id).font(.caption).foregroundStyle(look.subtle)
                  .lineLimit(1).truncationMode(.middle)
              }
            }.padding(.vertical, 7).disabled(chosen.count == 3 && !chosen.contains(sample.id))
            Divider()
          }
        }.frame(maxWidth: .infinity, alignment: .leading)
      }
      HStack {
        Picker("Provider", selection: $provider) {
          ForEach(Provider.allCases, id: \.self) { p in Text(p.rawValue).tag(p) }
        }.frame(width: 195)
        Text(EngineChoice.saved(provider).label).lineLimit(1)
      }
      Text(
        "Sends excerpts, profiles, outlines and drafts to \(provider.rawValue). Both writing and judging use the same model. Provider charges may apply. Results stay on this Mac."
      ).font(.callout).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
    }
  }
  var inputs: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Comparison inputs").font(.title2.bold())
      Text(
        "Both versions include saved profile text and approved rules, even if disabled in chat. Exclude any posts that informed manual rules."
      ).foregroundStyle(look.subtle)
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("Current").bold()
          Text(verbatim: current.text)
          Text("Earlier").bold()
          Text(verbatim: baseline.text.isEmpty ? "No guidance" : baseline.text)
          ForEach(selected) { s in
            Divider()
            Text(s.title).bold()
            Text(verbatim: s.text)
          }
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
      }
      Button("Close") { inspecting = false }.keyboardShortcut(.cancelAction)
    }.padding(24).frame(width: 660, height: 500)
  }
  func versionName(_ version: VoiceVersion) -> String {
    if version.text.isEmpty { return "Plain" }
    var seen = [String]()
    for trial in trials.reversed() where !seen.contains(trial.current.text) {
      seen.append(trial.current.text)
    }
    return "V" + String((seen.firstIndex(of: version.text) ?? seen.count) + 1)
  }
  var results: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text(
        "Each row compares the current profile at test time with its predecessor. Three passages give a directional signal. Compare runs using the same posts and model."
      ).foregroundStyle(look.subtle).fixedSize(horizontal: false, vertical: true)
      if trials.contains(where: { $0.picks != nil }) {
        Text(VoiceTrial.agreement(trials)).font(.callout).foregroundStyle(look.accent)
      }
      if trials.isEmpty {
        Text("Your first result will appear here.").padding(.vertical)
      } else {
        HStack(spacing: 8) {
          ForEach(Array(trials.prefix(10).reversed())) { trial in
            Button {
              opened = trial.id
            } label: {
              VStack(spacing: 4) {
                VStack(spacing: 2) {
                  ForEach(["Current", "Split", "Baseline"], id: \.self) { key in
                    let count =
                      key == "Split"
                      ? 3 - trial.wins - trial.losses : key == "Current" ? trial.wins : trial.losses
                    if count > 0 {
                      RoundedRectangle(cornerRadius: 3).fill(
                        key == "Current"
                          ? look.accent
                          : key == "Baseline" ? Color.orange : look.subtle.opacity(0.4)
                      ).frame(width: 27, height: CGFloat(count) * 15)
                    }
                  }
                }.frame(height: 50, alignment: .bottom)
                Text(versionName(trial.current)).font(.caption.monospacedDigit())
              }
            }.buttonStyle(.plain).help(trial.summary)
          }
          Spacer()
          VStack(alignment: .leading, spacing: 4) {
            Text("●  Current wins").foregroundStyle(look.accent)
            Text("●  Undecided").foregroundStyle(look.subtle)
            Text("●  Earlier wins").foregroundStyle(.orange)
          }.font(.caption)
        }
        Divider()
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 12) {
          ForEach(trials) { trial in
            Button {
              opened = opened == trial.id ? nil : trial.id
            } label: {
              VStack(alignment: .leading, spacing: 7) {
                HStack {
                  Text(versionName(trial.current) + " vs. " + versionName(trial.baseline))
                    .fontWeight(.semibold)
                  Text(trial.date.formatted(date: .abbreviated, time: .shortened)).font(.caption)
                    .foregroundStyle(look.subtle)
                  Spacer()
                  Text(trial.summary)
                  Image(systemName: opened == trial.id ? "chevron.up" : "chevron.down")
                }
                HStack(spacing: 4) {
                  ForEach(trial.rounds.indices, id: \.self) { i in
                    let result = trial.rounds[i].outcome
                    Capsule().fill(
                      result == "Current"
                        ? look.accent
                        : result == "Baseline" ? Color.orange : look.subtle.opacity(0.4)
                    ).frame(height: 6)
                  }
                }
                Text(
                  trial.engine + " · "
                    + (trial.baseline.text.isEmpty ? "Plain baseline" : "Previous profile")
                ).font(.caption).foregroundStyle(look.subtle)
              }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            HStack {
              Button(trial.finishedVoting ? "Your votes" : trial.picks == nil ? "Vote blind" : "Resume voting") {
                blind = trial
              }
              if !trial.finishedVoting { Text("Vote before opening the answers.").foregroundStyle(look.subtle) }
            }.font(.caption)
            if opened == trial.id && (trial.picks == nil || trial.finishedVoting) {
              DisclosureGroup("Profiles") {
                Text(
                  verbatim: "Current\n" + trial.current.text + "\n\nPrevious\n"
                    + (trial.baseline.text.isEmpty ? "No guidance" : trial.baseline.text)
                ).textSelection(.enabled)
              }
              ForEach(trial.rounds.indices, id: \.self) { i in
                let r = trial.rounds[i]
                DisclosureGroup {
                  Text(
                    verbatim: "Votes · " + r.votes.joined(separator: " / ") + "\n\nOriginal\n"
                      + r.original.text + "\n\nBrief\n" + r.brief + "\n\nCurrent\n" + r.current
                      + "\n\nBaseline\n" + r.baseline
                  ).textSelection(.enabled)
                } label: {
                  HStack {
                    Text(r.original.title).lineLimit(1)
                    Spacer()
                    Text(r.outcome).foregroundStyle(look.accent)
                  }
                }
              }
            }
            Divider()
          }
        }
      }
    }
  }
  func reload() {
    do {
      trials = try VoiceTrial.load(m.store, m.site)
      let p = VoiceProgress(
        posts: m.posts, site: m.site, history: m.history, version: current, against: baseline)
      progress = p
      chosen = Set(trials.first?.rounds.map { $0.original.id } ?? []).intersection(
        p.passages.map(\.id))
    } catch { problem = error.localizedDescription }
  }
  func stop() {
    runID = UUID()
    job?.stop()
    job = nil
    running = false
  }
  func start() {
    let samples = selected
    let version = current
    let base = baseline
    let engine = provider
    let choice = EngineChoice.saved(provider)
    guard samples.count == 3, version.text != base.text else { return }
    let token = UUID()
    runID = token
    running = true
    problem = ""
    completed = 0
    status = "Starting test"
    Task {
      var rounds = [TrialRound]()
      do {
        for sample in samples {
          let n = rounds.count + 1
          let round = try await Task.detached {
            try VoiceTrial.round(sample, current: version, baseline: base, reverse: Bool.random()) {
              label, system, input in
              let task = StreamJob()
              DispatchQueue.main.sync {
                guard runID == token else {
                  task.stop()
                  return
                }
                job = task
                status = "Passage \(n) of 3 · " + label
              }
              var reply = ""
              try task.run(engine, input, system: system, choice: choice) { reply += $0 }
              guard !reply.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw Failure("Empty model response. Try again.")
              }
              DispatchQueue.main.sync { if runID == token { completed += 1 } }
              return reply
            }
          }.value
          guard token == runID else { return }
          rounds.append(round)
        }
        let trial = VoiceTrial(
          current: version, baseline: base,
          engine: engine.rawValue + " · " + choice.label + " " + choice.model, rounds: rounds)
        try m.store.save([trial] + trials, VoiceTrial.file(m.site))
        reload()
        opened = nil
        page = 2
        if Decider.port(m.site) != nil { blind = trial }
      } catch { if runID == token { problem = error.localizedDescription } }
      if runID == token {
        running = false
        job = nil
      }
    }
  }
}
