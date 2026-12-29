import Foundation

struct EngineChoice: Equatable {
  var model = ""
  var effort = ""
  var title = "Default"
  var label: String { title + (effort.isEmpty ? "" : " · " + effort.capitalized) }
  static func saved(_ provider: Provider) -> Self {
    #if VISUAL_TESTS
      return Self()
    #else
      let d = UserDefaults.standard
      let p = provider.command
      return Self(
        model: d.string(forKey: p + ".model") ?? "", effort: d.string(forKey: p + ".effort") ?? "",
        title: d.string(forKey: p + ".title") ?? "Default")
    #endif
  }
  func save(_ provider: Provider) {
    let d = UserDefaults.standard
    let p = provider.command
    d.set(model, forKey: p + ".model")
    d.set(effort, forKey: p + ".effort")
    d.set(title, forKey: p + ".title")
  }
}
struct EngineInfo: Identifiable {
  let id: String
  let title: String
  var efforts: [String]
  var variants: [String: String] = [:]
  var isDefault = false
  // Only providers with a separate effort parameter can delegate it to the model.
  var effortOptions: [String] { (variants.isEmpty && !efforts.isEmpty ? [""] : []) + efforts }
  func choice(_ effort: String = "") -> EngineChoice {
    let key =
      effort.isEmpty && !variants.isEmpty
      ? (variants["medium"] != nil ? "medium" : efforts.first ?? "") : effort
    return EngineChoice(model: variants[key] ?? id, effort: key, title: title)
  }
  static func list(_ provider: Provider) throws -> [EngineInfo] {
    var result: [EngineInfo] = []
    let job = StreamJob()
    defer { withExtendedLifetime(job) {} }
    try job.run(provider, "", catalog: true) { line in
      if provider == .claude {
        guard let models = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [Object]
        else { return }
        let resolved = models.first { $0["value"] as? String == "default" }?["resolvedModel"] as? String
        for m in models {
          guard let id = m["value"] as? String, id != "default", let title = m["displayName"] as? String else { continue }
          let match = resolved != nil && (m["resolvedModel"] as? String) == resolved
          result.append(EngineInfo(id: id, title: title, efforts: m["supportedEffortLevels"] as? [String] ?? [],
            isDefault: match && !result.contains(where: { $0.isDefault })))
        }
        if let resolved, !result.contains(where: { $0.isDefault }) {
          result.insert(EngineInfo(id: resolved, title: resolved, efforts: [], isDefault: true), at: 0)
        }
      } else if provider == .codex {
        guard let models = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [Object]
        else { return }
        for m in models {
          guard let id = m["model"] as? String, let name = m["displayName"] as? String,
            m["hidden"] as? Bool != true
          else { continue }
          let efforts = (m["supportedReasoningEfforts"] as? [Object] ?? []).compactMap {
            $0["reasoningEffort"] as? String
          }
          result.append(EngineInfo(id: id, title: name, efforts: efforts, isDefault: m["isDefault"] as? Bool == true))
        }
      } else {
        let fields = line.split(separator: "\t")
        guard fields.count == 2 else { return }
        let id = String(fields[0])
        let title = String(fields[1])
        let suffix = String(id.split(separator: "-").last ?? "")
        if ["low", "medium", "high", "xhigh", "max"].contains(suffix) {
          let base = String(id.dropLast(suffix.count + 1))
          if !result.contains(where: { $0.id == base }) {
            result.append(
              EngineInfo(id: base, title: title.components(separatedBy: " (")[0], efforts: []))
          }
          if let i = result.firstIndex(where: { $0.id == base }) {
            result[i].variants[suffix] = id
            result[i].efforts = ["low", "medium", "high", "xhigh", "max"].filter {
              result[i].variants[$0] != nil
            }
          }
        } else {
          result.append(EngineInfo(id: id, title: title, efforts: []))
        }
      }
    }
    guard !result.isEmpty else {
      throw Failure("Model catalog unavailable. Check " + provider.rawValue + " sign-in.")
    }
    return result
  }
}
