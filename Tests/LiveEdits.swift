import AppKit

@main struct LengthChecks {
  @MainActor static func main() async throws {
    setbuf(stdout, nil)
    let name = ProcessInfo.processInfo.environment["FOLD_LIVE_PROVIDER"] ?? "codex"
    guard let provider = Provider.allCases.first(where: { $0.command == name }) else {
      throw Failure("Choose codex, agy or claude for FOLD_LIVE_PROVIDER.")
    }
    print("Testing", provider.rawValue)
    let m = Model()
    let dir = PreviewWorkspace.temporary()
    defer { try? FileManager.default.removeItem(at: dir) }
    m.store = Store(root: dir)
    m.settings = PromptSettings()
    m.settings.adaptive = false
    m.settings.title = false
    m.settings.voice = false
    m.settings.enabled = []
    m.settings.history = 0
    var failures = 0
    for (i, counts) in [[0], [1], [6], [1, 2, 1], [5, 7, 4], [4, 6, 5, 3, 7, 5, 4, 6]].enumerated()
    {
      let text =
        counts == [0]
        ? "blue"
        : counts.enumerated().map { p, n in
          (0..<n).map { j in "We kept the blue sample from batch \(100*p+j+10) on the bench." }
            .joined(separator: " ")
        }.joined(separator: "\n\n")
      let before = "Outside blue 🍎.\n\n"
      let after = "\n\nLeave this blue."
      let file = Post("content/blog/synthetic-\(i).md", before + text + after)
      m.open(file)
      let r = NSRange(location: before.utf16.count, length: text.utf16.count)
      m.attach(Quote.selected(r, in: file.body, post: file, source: false)!)
      let c = m.chat
      c.request =
        "Replace every occurrence of blue with green. Keep everything else exactly as written."
      let packet = try c.build(provider, m, m.settings)
      precondition(
        packet.message.contains(text) && !packet.message.contains("Outside blue")
          && packet.system.count < 2000)
      c.send(provider, m, EngineChoice())
      for _ in 0..<1200 where c.active != nil { try await Task.sleep(for: .milliseconds(100)) }
      guard let t = c.turns.last, t.complete else {
        c.stop()
        print(i, c.turns.last?.note ?? c.notice)
        failures += 1
        continue
      }
      m.accept(t)
      let ok =
        m.post.body == before + text.replacingOccurrences(of: "blue", with: "green") + after
        && c.turns.last?.decision == .applied
      print(
        i, text.split(whereSeparator: \.isWhitespace).count, "words", counts.count, "paragraphs",
        Turn.paragraphs(t.answer), "returned", ok)
      if !ok { failures += 1 }
    }
    let blocks = [
      "It was actually the case that the team reviewed 17 reports on Monday.",
      "There were a total of 38 individual charts in the folder, and we went ahead and looked at all of them.",
      "It is worth noting that 12 reviewers wanted a different layout.",
      "We made the decision to remove 43 labels that repeated the headings.",
      "The final group had a total of 26 pages to work through on Friday.",
      "In the end it took us a total of 59 minutes to complete the final check.",
    ]
    for count in [3, 6] {
      let text = blocks.prefix(count).joined(separator: "\n\n")
      let prefix = "Keep me 🍎.\n\n"
      let suffix = "\n\nKeep me too."
      let file = Post("content/blog/paragraph-\(count).md", prefix + text + suffix)
      m.open(file)
      let c = m.chat
      m.attach(Quote.rendered(text, body: file.body)!)
      c.request = "Tighten the writing and make it more direct. Preserve every number."
      c.send(provider, m, EngineChoice())
      for _ in 0..<1200 where c.active != nil { try await Task.sleep(for: .milliseconds(100)) }
      c.stop()
      guard let t = c.turns.last else {
        print(c.notice)
        failures += 1
        continue
      }
      print(count, t.complete, t.note, t.answer)
      m.accept(t)
      let result = t.answer.trimmingCharacters(in: .whitespacesAndNewlines)
      let output = result.components(separatedBy: "\n\n")
      let numbers = ["17", "38", "12", "43", "26", "59"]
      let ok =
        t.complete && output.count == count && m.post.body == prefix + result + suffix
        && c.turns.last?.decision == .applied
        && output.indices.allSatisfy {
          output[$0].contains(numbers[$0]) && output[$0] != blocks[$0]
        }
      print("Full rewrite passed", ok)
      if !ok { failures += 1 }
    }
    exit(failures == 0 ? 0 : 1)
  }
}
