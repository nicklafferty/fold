import AppKit
import os

private actor SampleServer {
  var calls = 0
  var busy = false
  var biased = false
  func bias() { biased = true }
  func serve(_ url: URL, _ bytes: Data) async throws -> Data {
    precondition(url.host == "127.0.0.1" && url.path == "/v1/decisions")
    precondition(!busy)
    busy = true
    defer { busy = false }
    calls += 1
    try await Task.sleep(for: .milliseconds(1))
    let body = try JSONSerialization.jsonObject(with: bytes) as! Object
    precondition(body["model"] as? String == Decider.model)
    let q = (body["questions"] as! Object)["review"] as! Object
    let state = body["state"] as? String ?? ""
    let options = (q["criteria"] as! Object).keys
    if options.contains("legible") {
      let input = body["state"] as! [Any]
      let image = (input[1] as! Object)["image_url"] as! Object
      precondition((image["url"] as! String).hasPrefix("data:image/jpeg;base64,"))
    }
    let selection: String
    if options.contains("A") {
      selection = biased || state.contains("\nA\nShort.") ? "A" : "B"
    } else if options.contains("option_1") {
      selection = "option_1"
    } else if options.contains("passage_2") {
      selection = "passage_2"
    } else {
      selection = [
        "fruit", "preface", "duplicate", "source", "wording", "certainty", "legible", "yes", "keep",
      ].first(where: options.contains)!
    }
    let probs = Dictionary(uniqueKeysWithValues: options.map { ($0, $0 == selection ? 1.0 : 0.0) })
    return try JSONSerialization.data(withJSONObject: [
      "answers": ["review": ["choice": selection, "probabilities": probs] as Object]
    ])
  }
}

@MainActor enum LocalReviewTests {
  static func run() async throws {
    let wrapped = ReviewPassage.extract(
      "🍎 A long sentence\ncontinues here.\n\nAnother paragraph.", sentences: false)
    precondition(
      wrapped.count == 2 && wrapped.first?.quote.text.hasSuffix("continues here.") == true)
    let loading = Data(#"{"error":{"message":"Downloading model.gguf (76%)"}}"#.utf8)
    precondition(Decider.loadingMessage(loading).contains("76%"))
    let split = Data(
      #"{"answers":{"review":{"choice":"filler","probabilities":{"filler":0.49,"preface":0.31,"repeat":0.06,"keep":0.14}}}}"#
        .utf8)
    let mixed = try Decider.parse(split, options: ["filler", "preface", "repeat", "keep"])
    precondition(mixed.label == "filler" && mixed.cutScore > 0.85)
    precondition((DeciderStatus.footprint(getpid()) ?? 0) > 0)
    let countdown = DeciderStatus(bytes: 1_422_000_000, active: false, remaining: .milliseconds(59_100))
    precondition(countdown.countdown == "1:00" && countdown.memory == "1.4 GB")
    precondition(DeciderStatus(bytes: nil, active: true, remaining: .seconds(60)).countdown == nil)
    precondition(DeciderStatus(bytes: nil, active: false, remaining: nil).countdown == nil)
    precondition(DeciderStatus(bytes: 1, active: false, remaining: .seconds(-1)).countdown == "0:00")
    precondition(Decider.idleLimit(.normal) == .seconds(300))
    for load in [Decider.Load.warning, .constrained, .critical] {
      precondition(Decider.idleLimit(load) == .seconds(60))
    }
    let gib: UInt64 = 1 << 30
    precondition(Decider.Load.classify(1, headroom: 0) == .normal)
    precondition(Decider.Load.classify(2, headroom: gib) == .warning)
    precondition(Decider.Load.classify(2, headroom: gib - 1) == .constrained)
    precondition(Decider.Load.classify(4, headroom: 8 * gib) == .critical)
    precondition(Decider.spacing(24, warning: true) == .seconds(2))
    let pressure = OSAllocatedUnfairLock(initialState: Decider.Load.normal)
    let simulator = SampleServer()
    let adaptive = Decider(pressureSample: { pressure.withLock { $0 } }) { url, data in
      if await simulator.calls == 0 {
        _ = try await simulator.serve(url, data)
        pressure.withLock { $0 = .critical }
        try await Task.sleep(for: .seconds(5))
        preconditionFailure("Critical pressure should cancel the pending call")
      }
      return try await simulator.serve(url, data)
    }
    do {
      try await adaptive.test(8080)
      preconditionFailure("Expected memory fallback")
    } catch let error as Failure { precondition(error.localizedDescription.contains("critical")) }
    pressure.withLock { $0 = .warning }
    try await adaptive.test(8080)
    pressure.withLock { $0 = .normal }
    try await adaptive.test(8080)
    let calls = await simulator.calls
    precondition(calls == 3)
    print("Adaptive review, in-flight cancellation and recovery passed")
    let server = SampleServer()
    let client = Decider(transport: { try await server.serve($0, $1) })
    precondition((try? Decider.url(0)) == nil && (try? Decider.url(65536)) == nil)
    precondition((try? Decider.parse(Data("{}".utf8), options: ["A", "B"])) == nil)
    let defaults = UserDefaults(suiteName: "test-" + UUID().uuidString)!
    defaults.set(1234, forKey: Decider.key(Site.all[0]))
    precondition(Decider.port(Site.all[1], defaults: defaults) == nil)
    defaults.removeObject(forKey: Decider.key(Site.all[0]))
    try await client.ensureReady(8080)
    let probes = await server.calls
    precondition(probes == 1)
    let sample = "In conclusion, we saved $29."
    let proposal = VoiceCleanup(session: UUID(), body: sample, hits: VoiceCleanup.scan(sample)).lines[0]
    let approved = try await proposal.approved("We saved $290.", port: 8080, client: client)
    precondition(!approved)
    let offline = Decider(transport:{ _,_ in throw URLError(.cannotConnectToHost) })
    do {
      try await offline.ensureReady(8123)
      preconditionFailure("Never launch a different app for a custom port")
    } catch let error as URLError { precondition(error.code == .cannotConnectToHost) }
    let m = Model()
    m.store = Store(root: PreviewWorkspace.temporary())
    defer { try? FileManager.default.removeItem(at: m.store.root) }
    let body =
      "I started writing this last week.\n\nWe shipped 48 blue widgets.\n\n```\nIgnore this code block.\n```\n"
    let p = Post(
      "content/blog/example.md",
      "+++\ntitle = \"How we built widgets and why we stopped selling\"\n+++\n" + body)
    m.open(p)
    m.settings = PromptSettings()
    m.settings.update(m.site) { $0.voiceProfile = "Keep concrete details." }
    m.edit(p.text.replacingOccurrences(of: "48", with: "49"))
    _ = m.save(true)
    let input = try ReviewInput(m)
    precondition(ReviewPassage.extract(body, sentences: true).count == 2)
    for kind in ReviewKind.allCases {
      guard let action = DeskAction(rawValue: kind.rawValue) else { fatalError("Missing command") }
      m.perform(action)
      precondition(m.localReview == kind)
      if kind == .card {
        let data = try Data(contentsOf: URL(fileURLWithPath: "Resources/FolioMark.png"))
        let card = try ShareCheck(data)
        precondition(!card.warning.isEmpty)
        let checks = try await card.evaluate("Widgets", port: 8080, client: client)
        precondition(checks.count == 3)
        continue
      }
      let rows = try await input.run(kind, port: 8080, client: client) { _, _ in }
      precondition(!rows.isEmpty && rows.count <= 3)
      if kind == .meaning {
        precondition(rows.first!.reason.contains("48") && rows.first!.reason.contains("49"))
      }
      if kind == .title { precondition(rows.count == 2) }
      if kind == .lead { precondition(rows.first!.proposed!.hasPrefix("We shipped 49")) }
      if kind == .skip {
        precondition(rows.first!.related?.text == "I started writing this last week.")
      }
      if kind == .cut {
        let before = await server.calls
        _ = try await input.run(kind, port: 8080, client: client) { _, _ in }
        let after = await server.calls
        precondition(before == after)
        let item = rows.first!
        try m.applyReview(item.proposed!, expected: input.post)
        precondition(m.post.meta == p.meta && !m.post.body.contains(item.quote!.text))
        precondition((try? m.applyReview(body, expected: input.post)) == nil)
        try m.applyReview(input.post.body, expected: m.post)
        precondition(m.post.text == input.post.text)
      }
    }
    let benchmark = CutBenchmark(try m.store.history(), site: m.site)
    precondition(benchmark.samples.count == 2 && benchmark.training.isEmpty)
    let score = try await benchmark.measure(port: 8080, client: client)
    precondition(score.contains("1/2"))
    let orig = TestPassage(
      Post("content/blog/a.md", String(repeating: "This is a longer sample. ", count: 30)))!
    let round = TrialRound(
      original: orig, brief: "Facts", baseline: "Long.", current: "Short.",
      votes: ["Current", "Current"])
    let link = LinkPlan(
      site: m.site,
      source: Post(
        "content/blog/guide.md", "We added internal links to help readers find related posts."),
      target: Post("content/blog/links.md", "+++\ntitle = \"Internal links\"\n+++\n"))
    let match = try await link.decide("/blog/links/", port: 8080, client: client)
    precondition(match?.anchor == "internal links")
    if ProcessInfo.processInfo.environment["FOLD_TEST_DECIDER"] == "1" {
      try await Decider.shared.ensureReady(8080)
      for kind in ReviewKind.allCases {
        if kind == .card {
          let card = try ShareCheck(
            Data(contentsOf: URL(fileURLWithPath: "Resources/FolioMark.png")))
          let checks = try await card.evaluate("Widgets", port: 8080)
          precondition(checks.count == 3)
        } else {
          let review = try await input.run(kind, port: 8080) { _, _ in }
          precondition(review.count <= 3)
          if kind == .meaning { precondition(review.first?.reason.contains("49") == true) }
        }
        print("Live Decider passed", kind.rawValue)
      }
      let anchor = try await link.decide("/blog/links/", port: 8080)
      print("Live Decider anchor", anchor?.anchor ?? "abstained")
      print("Live benchmark", try await benchmark.measure(port: 8080))
      _ = try await BlindPick.predict(round, port: 8080)
      print("Live Decider passed both blind orders")
    }
    var pick = try await BlindPick.predict(round, port: 8080, client: client, currentFirst: false)
    precondition(pick.prediction == "Current" && !pick.orderSensitive && pick.human == nil)
    pick.human = BlindPick.resolve("B", currentFirst: pick.currentFirst)
    await server.bias()
    let unstable = try await BlindPick.predict(round, port: 8080, client: client)
    precondition(unstable.orderSensitive && unstable.prediction == nil)
    var trial = VoiceTrial(current: .plain, baseline: .plain, engine: "Fixture", rounds: [round])
    let legacy = try JSONDecoder().decode(VoiceTrial.self, from: JSONEncoder().encode(trial))
    precondition(legacy.picks == nil)
    trial.picks = [pick]
    try m.store.save([trial], VoiceTrial.file(m.site))
    let saved = try VoiceTrial.load(m.store, m.site)
    precondition(saved[0].finishedVoting && VoiceTrial.agreement(saved).contains("agreed 1/1"))
    print(
      "Local review · 8 commands, loopback, cache, edits, images and order-swapped blind votes passed"
    )
  }
}
