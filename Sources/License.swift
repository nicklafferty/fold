import CryptoKit
import SwiftUI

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

  // Decide once, before first-run setup can create its own site preferences.
  static func unlocked(_ defaults: UserDefaults = .standard) -> Bool {
    let legacy = "fold.license.existingInstall"
    if defaults.object(forKey: legacy) == nil {
      defaults.set(defaults.data(forKey: "folio.connected.v1") != nil ||
                   defaults.string(forKey: "fold.lastSite") != nil, forKey: legacy)
    }
    return defaults.bool(forKey: legacy) || valid(defaults.string(forKey: codeKey) ?? "")
  }
}

struct ActivateFold: View {
  let look: Look
  let activate: () -> Void
  @State private var code = ""
  @State private var invalid = false
  var body: some View {
    VStack(spacing: 20) {
      Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 84, height: 84)
      Text("Activate Fold").font(.largeTitle.bold())
      Text("Buy Fold once for $29 USD. Save the code you get after checkout and paste it below.")
        .foregroundStyle(look.subtle).multilineTextAlignment(.center).frame(width: 360)
      Button("Buy Fold · $29") { NSWorkspace.shared.open(FoldLicense.checkout) }.buttonStyle(.foldPrimary)
      Divider().frame(width: 380)
      HStack {
        SecureField("License code", text: $code).onSubmit(submit)
          .onChange(of: code) { invalid = false }
        Button("Activate", action: submit).buttonStyle(.foldSecondary).disabled(code.isEmpty)
      }.frame(width: 380)
      if invalid {
        Text("Check that you copied the full code beginning with FOLD1.").foregroundStyle(.red)
      }
      Text("Already paid? Reopen your checkout confirmation page.").foregroundStyle(look.subtle)
    }.frame(maxWidth: .infinity, maxHeight: .infinity).background(look.canvas)
      .foregroundStyle(look.text).tint(look.accent).preferredColorScheme(look == .midnight ? .dark : .light)
  }
  private func submit() {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    guard FoldLicense.valid(trimmed) else { invalid = true; return }
    UserDefaults.standard.set(trimmed, forKey: FoldLicense.codeKey)
    activate()
  }
}
