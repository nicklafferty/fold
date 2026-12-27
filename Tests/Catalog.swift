import Foundation

@main struct Catalog {
  static func main() {
    DispatchQueue.concurrentPerform(iterations: 3) { i in
      let provider = Provider.allCases[i]
      do {
        let models = try EngineInfo.list(provider)
        print(provider, models.count, models.first!.title, models.first!.efforts)
        if provider != .claude {
          var output = ""
          let choice = models[0].choice("low")
          try StreamJob().run(provider, "Reply with only OK", choice: choice) { output += $0 }
          print(choice.model, choice.effort, output.prefix(80))
        }
      } catch { print(provider, error.localizedDescription) }
    }
  }
}
