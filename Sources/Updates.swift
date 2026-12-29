import AppKit

@MainActor struct FoldUpdates {
  let installed: String
  let defaults: UserDefaults
  private let latestKey = "fold.latestVersion"
  private let checkedKey = "fold.versionChecked"

  nonisolated static func valid(_ value: String) -> Bool {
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

// Run only fixed scripts. All paths and version numbers are positional arguments.
enum FoldInstaller {
  static func process(_ script: String, _ arguments: [String]) throws -> Process {
    let task = Process()
    task.executableURL = URL(fileURLWithPath: "/bin/sh")
    task.environment = ["PATH": "/usr/bin:/bin:/usr/sbin:/sbin"]
    task.arguments = ["-ec", script, "Fold"] + arguments
    task.standardInput = FileHandle.nullDevice
    task.standardOutput = FileHandle.nullDevice
    task.standardError = FileHandle.nullDevice
    try task.run()
    return task
  }

  static let download = #"""
    cd "$1"
    base="https://github.com/nicklafferty/fold/releases/download/v$2"
    for file in SHA256SUMS Fold.zip; do
      curl -q -fsSL --proto '=https' --max-time 120 --max-filesize 52428800 -o "$file" "$base/$file"
    done
    grep -E '^[0-9a-f]{64}  Fold\.zip$' SHA256SUMS | shasum -a 256 -c -
    tar -xf Fold.zip Fold.app
    """#

  static let verify = #"""
    cd "$1"
    test ! -L Fold.app
    codesign --verify --deep --strict -R='anchor apple generic and identifier "com.nicklafferty.Folio" and certificate leaf[subject.OU] = "C3PA2MJ9D2"' Fold.app
    test "$(plutil -extract CFBundleShortVersionString raw Fold.app/Contents/Info.plist)" = "$2"
    spctl --assess --type execute Fold.app
    """#

  static func prepare(app: URL, installed: String, version: String) throws -> URL {
    guard FoldUpdates.valid(installed), FoldUpdates.valid(version),
      installed.compare(version, options: .numeric) == .orderedAscending,
      app.pathExtension == "app", app.isFileURL,
      !app.path.contains("/AppTranslocation/") else {
      throw Failure("Move Fold to Applications and try again.")
    }
    let stage = app.deletingLastPathComponent().appendingPathComponent(".fold-update-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: stage, withIntermediateDirectories: false,
      attributes: [.posixPermissions: 0o700])
    do {
      for script in [download, verify] {
        let task = try process(script, [stage.path, version])
        task.waitUntilExit()
        guard task.terminationStatus == 0 else {
          throw Failure("Fold couldn’t download or verify the update. Your current version is unchanged.")
        }
      }
      return stage
    } catch {
      try? FileManager.default.removeItem(at: stage)
      throw error
    }
  }

  // Only replace the bundle after a normal quit. Keep the old copy until open succeeds.
  static let restart = #"""
    stage=$1
    app=$2
    count=0
    while kill -0 "$3" 2>/dev/null; do
      count=$((count+1))
      if [ "$count" -ge 300 ]; then rm -rf "$stage"; exit 1; fi
      sleep 0.1
    done
    if [ "$(plutil -extract CFBundleShortVersionString raw "$app/Contents/Info.plist")" != "$4" ] ||
       ! mv "$app" "$stage/Previous.app"; then
      open "$app"
      exit 1
    fi
    if mv "$stage/Fold.app" "$app"; then
      if open "$app"; then rm -rf "$stage"; exit 0; fi
      mv "$app" "$stage/Failed.app"
    fi
    mv "$stage/Previous.app" "$app"
    open "$app"
    """#
}
