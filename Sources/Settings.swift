import SwiftUI
import UniformTypeIdentifiers

enum FoldHelp {
  static func url(_ guide: String = "") -> URL {
    URL(string: "https://writewithfold.com/docs" + (guide.isEmpty ? "" : "#" + guide))!
  }
}

enum WritingTab: String, CaseIterable {
  case models = "Models"
  case prompt = "System prompt"
  case site = "Site profile"
  case voice = "Voice profile"
  case learned = "Writing rules"
  case files = "Voice & skills"
  case context = "Context"
  case local = "Local review"
  case preview = "Request preview"
  case appearance = "Appearance"
  case highlights = "Highlights"
  case shortcuts = "Keyboard shortcuts"
  var guide: String {
    switch self {
    case .models: return "connect-models"
    case .prompt: return "instructions"
    case .site: return "site-voice-settings"
    case .voice: return "build-voice-profile"
    case .learned: return "writing-rules"
    case .files: return "files-and-skills"
    case .context: return "passage-context"
    case .local: return "decider-setup"
    case .preview: return "request-preview"
    case .appearance: return "themes"
    case .highlights: return "highlight-colors"
    case .shortcuts: return "shortcuts"
    }
  }
  var group: SettingsGroup {
    switch self {
    case .models: return .models
    case .shortcuts: return .shortcuts
    case .appearance: return .appearance
    case .highlights: return .highlights
    case .site, .voice, .learned: return .voice
    case .context, .files, .prompt, .preview: return .assistant
    case .local: return .tools
    }
  }
  var label: String {
    switch self {
    case .models: return rawValue
    case .site: return "Audience"
    case .voice: return "Style"
    case .learned: return "Rules"
    case .context: return "What to send"
    case .files: return "Files & skills"
    case .prompt: return "Instructions"
    case .preview: return "Preview"
    case .local: return "Local review"
    case .appearance, .highlights, .shortcuts: return rawValue
    }
  }
}

enum SettingsGroup: String, CaseIterable {
  case appearance = "Appearance"
  case highlights = "Highlights"
  case voice = "Your voice"
  case models = "Models"
  case assistant = "AI chat"
  case tools = "Optional tools"
  case shortcuts = "Shortcuts"
  var pages: [WritingTab] {
    switch self {
    case .models: return [.models]
    case .shortcuts: return [.shortcuts]
    case .appearance: return [.appearance]
    case .highlights: return [.highlights]
    case .voice: return [.site, .voice, .learned]
    case .assistant: return [.context, .files, .prompt, .preview]
    case .tools: return [.local]
    }
  }
  var icon: String {
    switch self {
    case .models: return "cpu"
    case .shortcuts: return "keyboard"
    case .appearance: return "paintpalette"
    case .highlights: return "highlighter"
    case .voice: return "waveform"
    case .assistant: return "bubble.left"
    case .tools: return "puzzlepiece.extension"
    }
  }
  var detail: String {
    switch self {
    case .models: return "Install and sign in"
    case .shortcuts: return "Keyboard commands"
    case .appearance: return "Editor theme"
    case .highlights: return "Colors and checks"
    case .voice: return "How you write"
    case .assistant: return "What the model sees"
    case .tools: return "Local review with Decider"
    }
  }
}

struct WritingSettings: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @AppStorage("provider") var provider = Provider.codex
  @AppStorage("folioLook") var look = Look.midnight
  private enum PromptPage: String, CaseIterable {
    case general = "General", audit = "Audit", refresh = "Refresh edits"
  }
  @State private var billing = false
  @State private var promptPage = PromptPage.general
  private var promptText: Binding<String> {
    switch promptPage {
    case .general: return $draft.system
    case .audit: return Binding(get: { draft.auditPrompt ?? PostAudit.auditPrompt }, set: { draft.auditPrompt = $0 })
    case .refresh: return Binding(get: { draft.refreshPrompt ?? PostAudit.editPrompt }, set: { draft.refreshPrompt = $0 })
    }
  }
  @State var draft: PromptSettings
  @State var tab = WritingTab.highlights
  @State private var lastPage: [SettingsGroup: WritingTab] = [:]
  @State var preview = ""
  @State var problem = ""
  @State private var newKey = ""
  @State private var savedKey = false
  @State private var checking: Task<Void, Never>?
  @State private var connectionError = ""
  @State private var verified = false
  @State var selected: WritingFile?
  let keyOnly: Bool
  init(m: Model, tab: WritingTab = .highlights, keyOnly: Bool = false) {
    self.keyOnly = keyOnly
    self.m = m
    _draft = State(initialValue: m.settings)
    _tab = State(initialValue: tab)
  }
  #if VISUAL_TESTS
    static func fixture(_ model: Model, _ tab: WritingTab, _ result: String) -> Self {
      var v = Self(m: model, tab: tab)
      v._savedKey = State(initialValue: result == "success")
      v._verified = State(initialValue: result == "success")
      v._connectionError = State(
        initialValue: result == "failure"
          ? "The key was rejected. Check your TypeSafe key and try again." : "")
      v._problem = State(
        initialValue: result == "invalid" ? "Enter a system prompt before saving." : "")
      return v
    }
  #endif
  var body: some View {
    if keyOnly {
      VStack(alignment: .leading, spacing: 16) {
        Text("Connect Jev").font(.title2.bold())
        jev
        if !problem.isEmpty { Text(problem).foregroundStyle(.orange) }
        HStack {
          Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
          Spacer()
          Button("Save key") {
            do { try JevKey.save(typedKey); dismiss() }
            catch { problem = error.localizedDescription }
          }.buttonStyle(.foldPrimary).disabled(typedKey.isEmpty || checking != nil)
        }
      }.padding(26).frame(width: 520, height: 430).background(look.canvas)
        .onDisappear { checking?.cancel() }
    } else { settingsBody }
  }
  var settingsBody: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Bookplate(color: look.accent)
          Text("Settings").font(.headline)
        }.padding(.bottom, 20).padding(.leading, 8)
        ForEach(SettingsGroup.allCases, id: \.self) { item in
          Button {
            if tab.group != item { tab = lastPage[item] ?? item.pages[0] }
          } label: {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
              Image(systemName: item.icon).frame(width: 18)
              VStack(alignment: .leading, spacing: 4) {
                Text(item.rawValue).fontWeight(.medium)
                Text(item.detail).font(.caption).foregroundStyle(look.subtle)
              }
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
              .foregroundStyle(tab.group == item ? look.accent : look.text)
              .background(
                tab.group == item ? look.selection : Color.clear,
                in: RoundedRectangle(cornerRadius: 7)
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain).accessibilityAddTraits(tab.group == item ? .isSelected : [])
        }
        Spacer()
        Button {
          billing = true
        } label: {
          Label("License & billing", systemImage: "creditcard")
        }.buttonStyle(.foldSecondary)
          .popover(isPresented: $billing, arrowEdge: .trailing) {
            FoldBilling(look: look, access: FoldLicense.access())
          }
        Text(m.site.name).font(.callout.bold())
        Text(provider.rawValue).foregroundStyle(look.subtle)
      }.padding(.horizontal, 13).padding(.vertical, 24).frame(width: 199).background(look.rail)
      Divider()
      VStack(alignment: .leading, spacing: 14) {
        Text(tab.group.rawValue).font(.system(size: 22, weight: .semibold))
          .frame(maxWidth: .infinity, alignment: .leading)
          .overlay(alignment: .trailing) {
            Link("View guide ↗", destination: FoldHelp.url(tab.guide))
              .accessibilityLabel("Guide for " + tab.label)
          }
        if tab.group.pages.count > 1 {
          FoldSegments(tab.group.rawValue, selection: $tab, values: tab.group.pages) { $0.label }
        }
        switch tab {
        case .prompt:
          Picker("System prompt", selection: $promptPage) {
            ForEach(PromptPage.allCases, id: \.self) { Text($0.rawValue).tag($0) }
          }.settingsMenu("System prompt", value: promptPage.rawValue)
          switch promptPage {
          case .general: hint("These instructions guide every chat across all sites.")
          case .audit: hint("What to check and ask before refreshing a post. Applies across all sites.")
          case .refresh: hint("How to turn the audit and your answers into suggested edits across all sites.")
          }
          editor(promptText).id(promptPage)
          HStack {
            Button("Restore default prompt") {
              switch promptPage {
              case .general: draft.system = PromptSettings.original
              case .audit: draft.auditPrompt = nil
              case .refresh: draft.refreshPrompt = nil
              }
            }
            Spacer()
            Text("\(promptText.wrappedValue.count) characters").foregroundStyle(look.subtle)
          }
        case .site:
          hint(
            "Who reads " + m.site.name
              + "? Fold uses this to suggest questions and choose relevant writing guides for this site."
          )
          Picker(
            "Audience",
            selection: Binding(
              get: { draft.rules(m.site).audience },
              set: { value in draft.update(m.site) { $0.audience = value } })
          ) {
            ForEach(Audience.allCases, id: \.self) { Text($0.rawValue) }
          }.settingsMenu("Audience", value: draft.rules(m.site).audience.rawValue)
          Text("Notes for this site (optional)").fontWeight(.medium)
          hint("For example, “My readers run small teams. Use examples they can try on their own.”")
          editor(
            Binding(
              get: { draft.rules(m.site).brief },
              set: { value in draft.update(m.site) { $0.brief = value } }))
        case .voice:
          let rules = draft.rules(m.site)
          Toggle(
            "Use for Voice, Polish and Social requests",
            isOn: Binding(
              get: { rules.useProfile == true },
              set: { value in draft.update(m.site) { $0.useProfile = value } }))
          hint(
            "Describe how you sound on " + m.site.name
              + ". To learn from past posts, press ⌘K and choose Your voice profile."
          )
          editor(
            Binding(
              get: { draft.rules(m.site).voiceProfile ?? "" },
              set: { value in draft.update(m.site) { $0.voiceProfile = value } }))
          Text(
            "\(rules.voiceSamples?.count ?? 0) samples · \(rules.voiceProfile?.count ?? 0) characters"
          ).foregroundStyle(look.subtle)
        case .learned:
          let rules = draft.rules(m.site)
          Toggle(
            "Use for Voice, Polish and Social requests",
            isOn: Binding(
              get: { rules.useLearned == true },
              set: { value in draft.update(m.site) { $0.useLearned = value } }))
          hint(
            "Give Fold specific editing rules for this site, like “Keep my short sentences.” To find patterns in your revisions, open History (⇧⌘H) and choose Learn from edits."
          )
          editor(
            Binding(
              get: { draft.rules(m.site).learned ?? "" },
              set: { value in draft.update(m.site) { $0.learned = value } }))
          HStack {
            Text("\(rules.learned?.count ?? 0) / 1,500 recommended characters").foregroundStyle(
              look.subtle)
            Spacer()
            Button("Export Markdown…") {
              let panel = NSSavePanel()
              panel.nameFieldStringValue = "Writing-rules.md"
              if panel.runModal() == .OK, let url = panel.url {
                do {
                  try (rules.learned ?? "").write(to: url, atomically: true, encoding: .utf8)
                } catch { problem = error.localizedDescription }
              }
            }.disabled((rules.learned ?? "").isEmpty)
          }
        case .models: ModelSetupPage(look: look, selected: $provider, catalog: m.catalog)
        case .shortcuts: ShortcutList(look: look, sites: m.sites, names: m.siteNames)
        case .appearance: AppearancePage(look: $look)
        case .highlights:
          HighlightSettings(style: $m.highlightStyle, look: look, model: m) {
            let text = m.analyzed as NSString
            return Set(m.stats.tells.map { VoiceCleanup.phrase(text.substring(with: $0.range)) })
          }
        case .local:
          hint(
            "Find repeated ideas, check claims for missing evidence, or review a rewrite. Decider runs these checks on your Mac."
          )
          DeciderSetup(site: m.site)
          Spacer()
        case .files: files
        case .context: context
        case .preview:
          hint(
            "See what Fold would send to \(provider.rawValue) with your current message and unsaved changes. Nothing is sent here."
          )
          ScrollView {
            Text(verbatim: preview).font(.system(size: 12, design: .monospaced)).lineSpacing(4)
              .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(13)
          }.background(look.rail, in: RoundedRectangle(cornerRadius: 8))
          HStack {
            Button("Reload preview") { refresh() }
            Spacer()
            Text("\(preview.count) characters").foregroundStyle(look.subtle)
          }
        }
        if !problem.isEmpty {
          Text(problem).font(.callout).foregroundStyle(.orange).fixedSize(
            horizontal: false, vertical: true)
        }
        Divider()
        HStack {
          if tab == .highlights && !m.highlights {
            Button("Show in editor") { m.highlights = true }
          }
          if tab == .highlights && m.highlightStyle != HighlightStyle() {
            Button("Restore defaults") { m.highlightStyle = HighlightStyle() }.buttonStyle(.foldSecondary)
          }
          if tab.group == .voice { Button("Preview AI request") { tab = .preview } }
          Spacer()
          if draft == m.settings && typedKey.isEmpty && problem.isEmpty {
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
          } else {
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Save settings") { save() }.disabled(checking != nil).keyboardShortcut(
              .defaultAction
            ).buttonStyle(.foldPrimary)
          }
        }
      }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.foldControls(look).frame(width: 812, height: 572).foregroundStyle(look.text).background(look.canvas)
      .onDisappear { checking?.cancel() }
      .onAppear { if tab == .preview { refresh() } }
      .onChange(of: tab) { previous, _ in
        lastPage[previous.group] = previous
        problem = ""
        if tab == .preview { refresh() }
      }
      .sheet(item: $selected) { file in
        VStack(alignment: .leading, spacing: 12) {
          Text(file.name).font(.headline)
          Text(file.shortPath).font(.caption).textSelection(.enabled)
          ScrollView {
            Text(verbatim: (try? file.read()) ?? "File unavailable").textSelection(.enabled).frame(
              maxWidth: .infinity, alignment: .leading)
          }
          Button("Done") { selected = nil }.keyboardShortcut(.cancelAction)
        }.padding(24).frame(width: 650, height: 480)
      }
  }
  func hint(_ text: String) -> some View {
    Text(text).font(.callout).lineSpacing(3).foregroundStyle(look.subtle).fixedSize(
      horizontal: false, vertical: true)
  }
  func editor(_ binding: Binding<String>) -> some View {
    TextEditor(text: binding).scrollContentBackground(.hidden).font(.system(size: 14)).lineSpacing(
      4
    )
    .padding(10).background(look.rail, in: RoundedRectangle(cornerRadius: 8))
    .overlay(RoundedRectangle(cornerRadius: 8).stroke(look.text.opacity(0.14)))
  }
  var files: some View {
    VStack(alignment: .leading, spacing: 10) {
      Toggle(
        "Let Fold choose excerpts from your guides",
        isOn: Binding(get: { draft.adaptive != false }, set: { draft.adaptive = $0 }))
      hint(
        draft.adaptive == false
          ? "Auto sends entire files. These choices apply to " + m.site.name + "."
          : "Auto selects relevant passages for " + m.site.name
            + " (4,200 characters total). Always and task choices share the full file."
      )
      if let plan = try? draft.plan(m.site, task: m.chat.task, request: m.chat.request) {
        hint(plan.tip(m.chat.task))
      }
      ScrollView {
        LazyVStack(spacing: 0) {
          ForEach(draft.files(m.site)) { file in
            HStack(spacing: 9) {
              Picker(
                file.name,
                selection: Binding(
                  get: { draft.policy(file, m.site) },
                  set: { value in
                    draft.update(m.site) { profile in
                      profile.assignments[file.id] = value
                      if value != "Off" && file.id == "global" {
                        profile.assignments["nick"] = "Off"
                      }
                      if value != "Off" && file.id == "nick" {
                        profile.assignments["global"] = "Off"
                      }
                    }
                  })
              ) {
                Text("Off").tag("Off")
                if file.enabled { Text("Auto").tag("Auto") }
                Text("Always").tag("Always")
                Divider()
                ForEach(WritingTask.allCases, id: \.self) { t in Text(t.rawValue).tag(t.rawValue) }
              }.settingsMenu(file.name, value: draft.policy(file, m.site)).frame(width: 98, alignment: .leading)
              Group {
                VStack(alignment: .leading, spacing: 3) {
                  Text(file.name).fontWeight(.medium)
                  Text(file.shortPath).lineLimit(1).truncationMode(.middle).font(.caption)
                    .foregroundStyle(look.subtle)
                }
              }
              Spacer()
              if !FileManager.default.fileExists(atPath: file.path) {
                Text("Missing").foregroundStyle(.orange)
              }
              Button {
                selected = file
              } label: {
                Image(systemName: "eye")
              }.buttonStyle(.plain).help("Read file")
              if draft.custom.contains(file.path) {
                Button {
                  draft.custom.removeAll { $0 == file.path }
                  draft.enabled.remove(file.id)
                  for key in Array(draft.profiles?.keys ?? [:].keys) {
                    draft.profiles?[key]?.assignments.removeValue(forKey: file.id)
                  }
                } label: {
                  Image(systemName: "minus.circle")
                }.buttonStyle(.plain).help("Remove from Fold")
              }
            }.padding(.vertical, 9)
            Divider()
          }
        }
      }
      HStack {
        Button("Add text files…") { addFiles() }
        Spacer()
        Button("Reset site choices") { draft.update(m.site) { $0.assignments = [:] } }
        Button("Turn off for site") {
          let files = draft.files(m.site)
          draft.update(m.site) { p in for f in files { p.assignments[f.id] = "Off" } }
        }
      }
    }
  }
  var context: some View {
    VStack(alignment: .leading, spacing: 12) {
      hint(
        "Choose what Fold includes in AI chats across all sites. Open Preview to check the exact message before sending."
      )
      Toggle("Site name and article title", isOn: $draft.title)
      Toggle("Post details (front matter)", isOn: $draft.metadata)
      PassagePicker(scope: $draft.passageContext)
      Toggle("Use recent edits for voice and polish requests", isOn: $draft.voice)
      hint(
        "Fold can include two edits from other posts on this site. A rewrite without a selection sends the whole article."
      )
      Stepper(
        "Past messages and replies · \(draft.history)", value: $draft.history,
        in: 0...20)
      Divider()
      Text("Notes for every chat").fontWeight(.medium)
      editor($draft.notes)
    }
  }
  func addFiles() {
    let panel = NSOpenPanel()
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = true
    panel.showsHiddenFiles = true
    let folder = home.appendingPathComponent(".agents/skills")
    panel.directoryURL = FileManager.default.fileExists(atPath: folder.path) ? folder : home
    panel.allowedContentTypes = [.plainText, UTType(filenameExtension: "md") ?? .text]
    guard panel.runModal() == .OK else { return }
    for file in panel.urls {
      let path = file.resolvingSymlinksInPath().path
      if let known = draft.files(m.site).first(where: { $0.path == path && $0.section == nil }) {
        draft.update(m.site) { $0.assignments[known.id] = "Always" }
      } else if !draft.custom.contains(path) {
        draft.custom.append(path)
        draft.update(m.site) { $0.assignments[path] = "Always" }
      }
    }
  }
  func refresh() {
    do {
      preview = try m.chat.build(provider, m, draft).preview(provider)
      problem = ""
    } catch {
      preview = ""
      problem = error.localizedDescription
    }
  }
  var typedKey: String { newKey.trimmingCharacters(in: .whitespacesAndNewlines) }
  var jev: some View {
    VStack(alignment: .leading, spacing: 16) {
      hint(
        "Jev checks which words to link to another post. You only need a TypeSafe key if you choose Jev in Link Paths. One key works across all sites."
      )
      Divider()
      HStack {
        Text("TypeSafe API key").font(.headline)
        Spacer()
        Label(
          savedKey ? "Saved in Keychain" : "No saved key",
          systemImage: savedKey ? "lock.fill" : "key"
        ).foregroundStyle(look.subtle).font(.callout)
      }
      SecureField(
        savedKey
          ? "Paste a replacement key or leave blank to keep the saved key"
          : "Paste your TypeSafe API key", text: $newKey
      )
      .textFieldStyle(.plain).padding(12).background(
        look.rail, in: RoundedRectangle(cornerRadius: 8)
      )
      .disabled(checking != nil).onChange(of: newKey) {
        verified = false
        connectionError = ""
        problem = ""
      }
      hint(
        "Testing sends a sample without your article. TypeSafe may charge for the request."
      )
      HStack(spacing: 12) {
        Button("Test Connection") { testJev() }.controlSize(.large)
          .disabled(checking != nil || (!savedKey && typedKey.isEmpty))
        if checking != nil {
          ProgressView().controlSize(.small)
          Text("Testing…")
        } else if verified {
          Label("Connected to jev-latest", systemImage: "checkmark.circle.fill").foregroundStyle(
            look.accent)
        }
      }
      if !connectionError.isEmpty {
        Text(connectionError).foregroundStyle(.orange).fixedSize(horizontal: false, vertical: true)
      }
      Spacer()
      if !typedKey.isEmpty { hint(keyOnly ? "Save this key in macOS Keychain." : "Save settings to store this key in macOS Keychain.") }
    }.onAppear {
      #if !VISUAL_TESTS
        savedKey = JevKey.exists
      #endif
    }
  }
  func testJev() {
    verified = false
    connectionError = ""
    problem = ""
    guard let secret = typedKey.isEmpty ? JevKey.get() : typedKey else {
      connectionError = "Cannot read the saved key. Unlock Keychain or enter a new key."
      return
    }
    checking = Task {
      defer { checking = nil }
      do {
        try await LinkPlan.testConnection(secret)
        if !Task.isCancelled { verified = true }
      } catch { if !Task.isCancelled { connectionError = error.localizedDescription } }
    }
  }
  func save() {
    do {
      for text in [draft.auditPrompt, draft.refreshPrompt].compactMap({ $0 }) {
        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
          throw Failure("Enter a prompt or restore the default before saving.")
        }
      }
      if draft != m.settings {
        _ = try draft.plan(m.site, task: m.chat.task, request: m.chat.request)
      }
      if !typedKey.isEmpty { try JevKey.save(typedKey) }
      try draft.save()
      if draft.voice != m.settings.voice { m.chat.voiceOverride = nil }
      if draft.passageContext != m.settings.passageContext { m.chat.contextOverride = nil }
      m.settings = draft
      dismiss()
    } catch { problem = error.localizedDescription }
  }
}

private extension View {
  func settingsMenu(_ title: String, value: String) -> some View {
    Menu {
      self.labelsHidden().pickerStyle(.inline)
    } label: {
      Text(value)
    }.foldMenu().accessibilityLabel(title).accessibilityValue(value)
  }
}
