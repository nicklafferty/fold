import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

enum FoldLicense {
  static let checkout = URL(string: "https://license.writewithfold.com/")!
  static let publicKey = Data(base64Encoded: "RKgRf7RbAsC355cUwcZCG8IY/HB79Wctn09/4gjjx7g=")!
  static let codeKey = "fold.license.code.v1"

  static func valid(_ code: String, key: Data = publicKey) -> Bool {
    let parts = code.split(separator: ".", omittingEmptySubsequences: false)
    guard parts.count == 3, parts[0] == "FOLD1", parts[1].utf8.count == 43,
          parts[2].utf8.count == 86,
          let signature = Data(base64Encoded: parts[2].replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/") + "=="),
          let verifier = try? Curve25519.Signing.PublicKey(rawRepresentation: key)
    else { return false }
    return verifier.isValidSignature(signature, for: Data(parts.prefix(2).joined(separator: ".").utf8))
  }

  enum Access: Equatable {
    case eligible, trial(Date), expired, permanent
    var unlocked: Bool {
      switch self {
      case .trial, .permanent: true
      default: false
      }
    }
  }

  private static let trialKey = "fold.license.trialStarted.v1"
  static func access(_ defaults: UserDefaults = .standard, now: Date = Date()) -> Access {
    if unlocked(defaults) { return .permanent }
    guard defaults.object(forKey: trialKey) != nil else { return .eligible }
    guard let start = defaults.object(forKey: trialKey) as? Date, start <= now else { return .expired }
    let end = start.addingTimeInterval(7 * 86400)
    return now < end ? .trial(end) : .expired
  }

  static func beginTrial(_ defaults: UserDefaults = .standard, now: Date = Date()) -> Access {
    if access(defaults, now: now) == .eligible { defaults.set(now, forKey: trialKey) }
    return access(defaults, now: now)
  }

  // Decide once, before first-run setup can create its own site preferences.
  static func unlocked(_ defaults: UserDefaults = .standard) -> Bool {
    let legacy = "fold.license.existingInstall"
    if defaults.object(forKey: legacy) == nil {
      let configured = defaults.data(forKey: "folio.connected.v1") != nil ||
                       defaults.string(forKey: "fold.lastSite") != nil
      defaults.set(configured && defaults.object(forKey: trialKey) == nil, forKey: legacy)
    }
    return defaults.bool(forKey: legacy) || valid(defaults.string(forKey: codeKey) ?? "")
  }
}

struct ActivateFold: View {
  let look: Look
  let access: FoldLicense.Access
  let activate: (FoldLicense.Access) -> Void
  @Environment(\.dismiss) private var dismiss
  @State private var code = ""
  @State private var invalid = false
  var body: some View {
    VStack(spacing: 20) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
      if access == .eligible {
        Text("Try Fold free for 7 days").font(.largeTitle.bold())
        Text("Full access. No card or automatic charge.").foregroundStyle(look.subtle)
        Button("Start 7-day free trial") { activate(FoldLicense.beginTrial()) }
          .buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction)
        Button("Buy Fold · $29 once", action: buy).buttonStyle(.foldSecondary)
      } else {
        Text(access == .expired ? "Your trial has ended" : "Activate Fold").font(.largeTitle.bold())
        if case .trial(let end) = access {
          Text("Free until " + end.formatted()).foregroundStyle(look.subtle)
        } else {
          Text("Your saved drafts are still on this Mac.").foregroundStyle(look.subtle)
          Button("Export a saved draft…", action: exportDraft).buttonStyle(.foldSecondary)
        }
        Button("Buy Fold · $29 once", action: buy).buttonStyle(.foldPrimary)
      }
      Divider().frame(width: 380)
      HStack {
        SecureField("License code", text: $code).onSubmit(submit)
          .onChange(of: code) { invalid = false }
        Button("Activate", action: submit).buttonStyle(.foldSecondary).disabled(code.isEmpty)
      }.frame(width: 380)
      if invalid {
        Text("Check that you copied the full code beginning with FOLD1.").foregroundStyle(.red)
      }
      Text("Paste the code from your checkout confirmation page.").foregroundStyle(look.subtle)
      if case .trial = access {
        Button("Continue trial") { dismiss() }.buttonStyle(.foldSecondary).keyboardShortcut(.cancelAction)
      }
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.canvas)
      .foregroundStyle(look.text).tint(look.accent).preferredColorScheme(look == .midnight ? .dark : .light)
  }
  private func buy() { NSWorkspace.shared.open(FoldLicense.checkout) }

  private func exportDraft() {
    let picker = NSOpenPanel()
    picker.directoryURL = library
    picker.allowedContentTypes = [.json]
    picker.message = "Open your site folder and choose a saved draft ending in .json."
    guard picker.runModal() == .OK, let url = picker.url else { return }
    do {
      let draft = try JSONDecoder().decode(Draft.self, from: Data(contentsOf: url))
      let save = NSSavePanel()
      save.nameFieldStringValue = url.deletingPathExtension().lastPathComponent
      save.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
      guard save.runModal() == .OK, let file = save.url else { return }
      try draft.text.write(to: file, atomically: true, encoding: .utf8)
    } catch { NSApp.presentError(error) }
  }

  private func submit() {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    guard FoldLicense.valid(trimmed) else { invalid = true; return }
    UserDefaults.standard.set(trimmed, forKey: FoldLicense.codeKey)
    activate(.permanent)
  }
}

struct FoldBilling: View {
  let look: Look
  let access: FoldLicense.Access
  // Stripe Managed Payments uses Link. Link verifies the buyer's email.
  static let orders = URL(string: "https://app.onelink.com/")!

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Label("License & billing", systemImage: "creditcard").font(.headline)
      switch access {
      case .permanent:
        Text("Fold is active on this Mac. No renewal required.")
      case .trial(let end):
        Text("Free trial until " + end.formatted() + ". No automatic charge.")
        Text("To enter a code, close Settings and choose Fold → Activate Fold.")
      case .eligible, .expired:
        Text("Open Fold again to activate your license.")
      }
      Divider()
      Text("Already purchased? Sign in to Link with your checkout email and open your order history. Link also emails your receipt.")
        .foregroundStyle(look.subtle)
      Button("Open Stripe billing ↗") { NSWorkspace.shared.open(Self.orders) }
        .buttonStyle(.foldPrimary)
      Link("License help ↗", destination: FoldHelp.url("activate-fold")).foregroundStyle(look.accent)
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(20).frame(width: 340, alignment: .leading)
    .foregroundStyle(look.text).background(look.canvas)
  }
}
