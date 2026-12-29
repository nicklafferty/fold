import SwiftUI

extension Provider {
  var executable: String? {
    [home.path + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin"]
      .map { $0 + "/" + command }.first { FileManager.default.isExecutableFile(atPath: $0) }
  }
  var installer: String {
    switch self {
    case .codex: return "https://chatgpt.com/codex/install.sh"
    case .claude: return "https://claude.ai/install.sh"
    case .agy: return "https://antigravity.google/cli/install.sh"
    }
  }
  var guide: URL {
    switch self {
    case .codex: return URL(string: "https://developers.openai.com/codex/cli/")!
    case .claude: return URL(string: "https://code.claude.com/docs/en/setup")!
    case .agy: return URL(string: "https://antigravity.google/docs/cli/installation/")!
    }
  }
  var login: [String] { self == .claude ? ["auth","login"] : ["login"] }
  var status: [String] {
    switch self {
    case .codex: return ["login","status"]
    case .claude: return ["auth","status"]
    case .agy: return ["login","--status"]
    }
  }
  static var environment: [String:String] {
    var env = ProcessInfo.processInfo.environment.filter { !$0.key.hasSuffix("_API_KEY") }
    env["PATH"] = home.path + "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
    env["ANTHROPIC_AUTH_TOKEN"] = nil
    return env
  }
}

enum ModelSetup {
  enum State: String {
    case checking = "Checking…", missing = "Not installed", signedOut = "Sign in to continue"
    case ready = "Signed in", installing = "Installing…", login = "Finish signing in in your browser"
    case failed = "Couldn’t finish setup", unknown = "Couldn’t check sign-in"
  }
  static func run(_ path: String, _ args: [String], _ dir: URL, timeout: Double) -> Int32? {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: path)
    process.arguments = args
    process.currentDirectoryURL = dir
    process.environment = Provider.environment
    process.standardOutput = FileHandle.nullDevice
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    DispatchQueue.global().asyncAfter(deadline: .now() + timeout) { [weak process] in
      if let process, process.isRunning { process.terminate() }
    }
    process.waitUntilExit()
    return process.terminationReason == .exit ? process.terminationStatus : nil
  }
  static func check(_ provider: Provider, action: State = .checking) -> State {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    do {
      try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true,
                                             attributes: [.posixPermissions: 0o700])
    } catch { return .unknown }
    defer { try? FileManager.default.removeItem(at: dir) }
    if action == .installing && provider.executable == nil {
      let file = dir.appendingPathComponent("install.sh").path
      guard run("/usr/bin/curl", ["--proto","=https","--proto-redir","=https","-fsSL","--max-time","45",
            "--output",file,provider.installer], dir, timeout: 50) == 0,
            run(provider == .codex ? "/bin/sh" : "/bin/bash", [file], dir, timeout: 300) == 0,
            provider.executable != nil else { return .failed }
    }
    guard let path = provider.executable else { return .missing }
    if action == .login {
      guard run(path, provider.login, dir, timeout: 300) == 0 else { return .failed }
    }
    switch run(path, provider.status, dir, timeout: 15) {
    case 0: return .ready
    case 1: return .signedOut
    default: return .unknown
    }
  }
}

struct ModelSetupPage: View {
  let look: Look
  @Binding var selected: Provider
  let catalog: ProviderCatalog
  var onboarding = false
  @State private var states: [Provider: ModelSetup.State] = [:]
  @State private var install: Provider?
  @State private var active: Provider?
  private func start(_ p: Provider, _ action: ModelSetup.State) {
    states[p] = action
    if action != .checking { active = p }
    Task {
      let result = await Task.detached { ModelSetup.check(p, action: action) }.value
      if onboarding && action == .installing && result == .signedOut {
        start(p, .login)
        return
      }
      states[p] = result
      catalog.refresh(p, state: result)
      if active == p { active = nil }
    }
  }
  private func refresh(force: Bool = false) {
    #if VISUAL_TESTS
      states = [.codex:.ready, .claude:.signedOut, .agy:.missing]
    #else
      for p in Provider.allCases {
        if force { start(p,.checking) }
        else if let entry = catalog.entries[p] { states[p] = entry.state }
        else {
          states[p] = .checking
          Task { states[p] = await catalog.load(p).state }
        }
      }
    #endif
  }
  @ViewBuilder func action(_ p: Provider, _ state: ModelSetup.State) -> some View {
    switch state {
    case .ready:
      if onboarding {
        Image(systemName: "checkmark.square.fill").font(.title2).foregroundStyle(look.accent)
          .accessibilityLabel("Connected")
      } else if selected == p {
        Label("In use",systemImage:"checkmark").foregroundStyle(look.accent)
      } else { Button("Use in chat") { selected = p } }
    case .missing: Button(onboarding ? "Connect" : "Install") { install = p }
    case .signedOut: Button(onboarding ? "Connect" : "Sign in") { start(p,.login) }
    case .unknown, .failed:
      if onboarding {
        Button("Connect") {
          if p.executable == nil { install = p } else { start(p,.login) }
        }
      } else {
        Link("Setup guide ↗", destination: p.guide)
        Button("Check again") { start(p,.checking) }
      }
    default: ProgressView().controlSize(.small)
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 15) {
      Text(onboarding ? "Connect a provider for AI edits and Evals. You can also set this up later in Settings." : "Choose one provider to start. Fold uses its command-line app (CLI) to connect to your subscription. You’ll sign in through your browser.")
        .foregroundStyle(look.subtle).lineSpacing(3).fixedSize(horizontal:false,vertical:true)
      VStack(spacing: 0) {
        ForEach(Provider.allCases, id:\.self) { p in
          let state = states[p] ?? .checking
          HStack(spacing: 13) {
            ProviderMark(provider:p,size:25)
            VStack(alignment:.leading,spacing:4) {
              Text(p.rawValue).fontWeight(.semibold)
              if !onboarding || [.login, .installing, .failed, .unknown].contains(state) {
                Text(state.rawValue).font(.callout).foregroundStyle(look.subtle)
              }
            }
            Spacer()
            action(p,state).disabled(active != nil)
          }.padding(16)
          if p != Provider.allCases.last { Divider().padding(.leading,54) }
        }
      }.background(look.rail,in:RoundedRectangle(cornerRadius:12))
      if !onboarding {
        HStack {
          Text("You can change models in chat.").foregroundStyle(look.subtle)
          Spacer()
          Button("Refresh") { refresh(force: true) }.disabled(active != nil || states.values.contains(.checking))
        }
        Spacer(minLength: 0)
      }
    }.onAppear { refresh() }
      .alert("Install " + (install?.rawValue ?? "") + "?", isPresented: Binding(
        get: { install != nil }, set: { if !$0 { install = nil } }), presenting: install) { p in
        Button("Cancel", role:.cancel) {}
        Button("Install") { start(p,.installing) }
      } message: { p in
        Text("Fold will download and run the official \(p.rawValue) installer on this Mac. It may update your shell settings. \(onboarding ? "Fold will open sign-in after installation." : "You can sign in after installation.")\n\n\(p.installer)")
      }
  }
}
