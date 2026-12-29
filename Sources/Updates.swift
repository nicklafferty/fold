import AppKit

@MainActor struct FoldUpdates {
  let installed: String
  let defaults: UserDefaults
  private let latestKey = "fold.latestVersion"
  private let checkedKey = "fold.versionChecked"

  static func valid(_ value: String) -> Bool {
    value.wholeMatch(of: #/[0-9]{1,9}\.[0-9]{1,9}\.[0-9]{1,9}/#) != nil
  }

  var available: String? {
    guard let latest = defaults.string(forKey: latestKey),
      Self.valid(installed), Self.valid(latest),
      installed.compare(latest, options: .numeric) == .orderedAscending else { return nil }
    return latest
  }

  func delay(at now: Date = Date()) -> TimeInterval {
    guard let checked = defaults.object(forKey: checkedKey) as? Date else { return 0 }
    let elapsed = now.timeIntervalSince(checked)
    return elapsed < 0 ? 0 : max(0, 86400 - elapsed)
  }

  func refresh(now: Date = Date(), fetch: () async throws -> String = FoldUpdates.fetch) async {
    guard delay(at: now) == 0 else { return }
    // Limit failed attempts too. Keep the last known release when offline.
    defaults.set(now, forKey: checkedKey)
    guard let version = try? await fetch(), Self.valid(version) else { return }
    defaults.set(version, forKey: latestKey)
  }

  nonisolated private static func fetch() async throws -> String {
    let session = URLSession(configuration: .ephemeral)
    defer { session.finishTasksAndInvalidate() }
    let url = URL(string: "https://writewithfold.com/version.txt")!
    let request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
    let (data, response) = try await session.data(for: request)
    guard (response as? HTTPURLResponse)?.statusCode == 200, data.count <= 32 else { return "" }
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func showRelease(_ version: String) {
    guard valid(version), let url = URL(string: "https://github.com/nicklafferty/fold/releases/tag/v\(version)") else { return }
    NSWorkspace.shared.open(url)
  }
}
