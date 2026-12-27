import Foundation

@main struct Instructions {
  static func main() {
    DispatchQueue.concurrentPerform(iterations: 3) { i in
      let provider = Provider.allCases[i]
      do {
        var reply = ""
        let job = StreamJob()
        try job.run(
          provider, "What is the test word?",
          system: "The test word is cranberry. Respond only with that single lowercase word."
        ) { reply += $0 }
        print(
          provider,
          reply.trimmingCharacters(in: .whitespacesAndNewlines) == "cranberry"
            ? "passed" : "unexpected response: " + String(reply.prefix(120)))
      } catch { print(provider, error.localizedDescription) }
    }
  }
}
