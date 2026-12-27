import Foundation

@main struct Streaming {
  static func main() {
    DispatchQueue.concurrentPerform(iterations: 3) { i in
      let engine = Provider.allCases[i]
      var answer = ""
      var chunks = 0
      do {
        try StreamJob().run(
          engine,
          "Reply with exactly this sentence and nothing else: This is a synthetic test of the writing editor and no other action is needed."
        ) {
          chunks += 1
          answer += $0
        }
        print(engine, chunks, answer.prefix(140))
      } catch { print(engine, error.localizedDescription) }
    }
  }
}
