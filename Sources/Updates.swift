import SwiftUI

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

  @discardableResult
  func refresh(now: Date = Date(), force: Bool = false,
               fetch: () async throws -> String = FoldUpdates.fetch) async -> Bool {
    guard force || delay(at: now) == 0 else { return false }
    // Limit background attempts. A manual retry may supersede an in-flight daily check.
    defaults.set(now, forKey: checkedKey)
    guard let version = try? await fetch(), Self.valid(version),
      defaults.object(forKey: checkedKey) as? Date == now else { return false }
    defaults.set(version, forKey: latestKey)
    return true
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

  @MainActor static var restartBlocked: Bool {
    NSApp.modalWindow != nil || NSApp.windows.contains { $0.attachedSheet != nil }
  }

  static func fraction(received: Int64, total: Int64) -> Double? {
    guard total > 0 else { return nil }
    return min(1, max(0, Double(received) / Double(total)))
  }

  // Keep the transfer in the app so the sheet can report real byte counts.
  private final class Transfer: NSObject, URLSessionDownloadDelegate {
    let destination: URL
    let progress: Progress?
    let completion: CheckedContinuation<Void, Error>
    var limit: Int64 { progress == nil ? 65_536 : 52_428_800 }

    init(destination: URL, progress: Progress?, completion: CheckedContinuation<Void, Error>) {
      self.destination = destination
      self.progress = progress
      self.completion = completion
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
      willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
      completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
      completionHandler(request.url?.scheme == "https" ? request : nil)
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
      didWriteData bytesWritten: Int64, totalBytesWritten received: Int64,
      totalBytesExpectedToWrite total: Int64) {
      guard received <= limit, total <= limit else { downloadTask.cancel(); return }
      progress?.totalUnitCount = total
      progress?.completedUnitCount = received
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
      didFinishDownloadingTo location: URL) {
      guard let response = downloadTask.response as? HTTPURLResponse,
        response.url?.scheme == "https", response.statusCode == 200,
        let size = try? location.resourceValues(forKeys: [.fileSizeKey]).fileSize,
        size > 0, size <= limit else { return }
      try? FileManager.default.moveItem(at: location, to: destination)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
      defer { session.finishTasksAndInvalidate() }
      if let error { completion.resume(throwing: error) }
      else if FileManager.default.fileExists(atPath: destination.path) { completion.resume() }
      else { completion.resume(throwing: Failure("Couldn’t save the Fold download. Try again later.")) }
    }
  }

  private static func download(_ version: String, into stage: URL, progress: Progress) async throws {
    let config = URLSessionConfiguration.ephemeral
    config.timeoutIntervalForResource = 120
    for file in ["SHA256SUMS", "Fold.zip"] {
      let url = URL(string: "https://github.com/nicklafferty/fold/releases/download/v\(version)/\(file)")!
      try await withCheckedThrowingContinuation { completion in
        let transfer = Transfer(destination: stage.appendingPathComponent(file),
          progress: file == "Fold.zip" ? progress : nil, completion: completion)
        let session = URLSession(configuration: config, delegate: transfer, delegateQueue: nil)
        session.downloadTask(with: url).resume()
      }
    }
  }

  static let unpack = #"""
    cd "$1"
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

  static func prepare(app: URL, installed: String, version: String, progress: Progress,
                      verifying: @MainActor @Sendable () -> Void) async throws -> URL {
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
      try await download(version, into: stage, progress: progress)
      await verifying()
      for script in [unpack, verify] {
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

// AppKit cancels termination while a modal sheet is attached. Hand off to
// the installer only after SwiftUI has completed dismissal, never on Later.
struct UpdateSheet: ViewModifier {
  @Binding var presented: Bool
  let look: Look
  @Binding var available: String?
  let staged: String?
  let progress: Progress?
  let verifying: Bool
  let issue: String?
  let install: () -> Void
  let restart: () -> Void
  @State private var restartRequested = false

  func body(content: Content) -> some View {
    content.sheet(isPresented: $presented, onDismiss: {
      guard restartRequested else { return }
      restartRequested = false
      Task { @MainActor in
        // SwiftUI calls onDismiss while AppKit can still be animating the sheet.
        // Wait for detachment. The restart guard handles any remaining dialog.
        for _ in 0..<100 {
          if !FoldInstaller.restartBlocked { break }
          do { try await Task.sleep(for: .milliseconds(20)) } catch { return }
        }
        restart()
      }
    }) {
      UpdateCheckView(look: look, available: $available, staged: staged, progress: progress,
        verifying: verifying, issue: issue, install: install) {
          restartRequested = true
          presented = false
        }
    }
  }
}

private struct UpdateCheckView: View {
  let look: Look
  @Binding var available: String?
  let staged: String?
  let progress: Progress?
  let verifying: Bool
  let issue: String?
  let install: () -> Void
  let restart: () -> Void
  private var installing: Bool { progress != nil }
  @Environment(\.dismiss) private var dismiss
  @State private var result: Bool?
  @State private var attempt = 0
  private let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""

  private var title: String {
    if let staged { return "Fold \(staged) is ready to install" }
    if verifying { return "Verifying Fold…" }
    if installing { return "Downloading Fold…" }
    if issue != nil { return "Couldn’t download the update" }
    guard let result else { return "Checking for updates…" }
    guard result else { return "Couldn’t check for updates" }
    if let available { return "Fold \(available) is available" }
    return "Fold is up to date"
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Bookplate(color: look.accent)
        Text(title).font(.title3.bold())
        Spacer()
        if verifying || (result == nil && staged == nil && !installing && issue == nil) { ProgressView().controlSize(.small) }
      }
      if staged != nil {
        Text("Fold will save your draft and restart.")
      } else if verifying {
        Text("Checking the download and code signature.")
      } else if let progress {
        TimelineView(.periodic(from: .now, by: 0.1)) { _ in
          let total = progress.totalUnitCount
          let bytes = progress.completedUnitCount
          let fraction = FoldInstaller.fraction(received: bytes, total: total)
          HStack(spacing: 12) {
            if let fraction {
              Capsule().fill(look.selection).frame(height: 7)
                .overlay(alignment: .leading) {
                  GeometryReader { bounds in
                    Capsule().fill(look.accent).frame(width: bounds.size.width * fraction)
                  }
                }
                .accessibilityRepresentation {
                  ProgressView("Downloading Fold", value: fraction)
                }
              Text(fraction, format: .percent.precision(.fractionLength(0))).accessibilityHidden(true)
            } else {
              ProgressView().controlSize(.small)
              if bytes > 0 { Text(bytes, format: .byteCount(style: .file)) }
              else { Text("Connecting…") }
            }
          }.monospacedDigit().foregroundStyle(look.subtle)
        }
      } else if let issue {
        Text(issue).fixedSize(horizontal: false, vertical: true)
      } else if result == false {
        Text("Check your internet connection and try again.")
      } else if result == true && available != nil {
        Text("You’re running Fold \(installed). You can keep writing while the update downloads and restart later.")
      } else if !installed.isEmpty {
        Text("You’re running Fold \(installed).")
      }
      HStack {
        Spacer()
        Button(staged != nil ? "Later" : installing ? "Continue in background" : "Close") {
          dismiss()
        }.keyboardShortcut(.cancelAction)
        if staged != nil {
          Button("Restart Now", action: restart).buttonStyle(.foldPrimary)
        } else if !installing {
          if issue != nil {
            Button("Try again", action: install).buttonStyle(.foldPrimary)
          } else if result == false {
            Button("Try again") { result = nil; attempt += 1 }.buttonStyle(.foldPrimary)
          } else if result == true && available != nil {
            Link("Release notes ↗", destination: URL(string: "https://writewithfold.com/changelog")!)
            #if !FOLD_PREVIEW
            Button("Download update", action: install).buttonStyle(.foldPrimary)
            #endif
          }
        }
      }
    }.padding(22).frame(width: 440).foregroundStyle(look.text).background(look.canvas)
      .foldControls(look)
      .task(id: attempt) {
        guard staged == nil, !installing else { return }
        guard FoldUpdates.valid(installed) else { result = false; return }
        let releases = FoldUpdates(installed: installed, defaults: .standard)
        let success = await releases.refresh(force: true)
        if success { available = releases.available }
        result = success
      }
  }
}
