import SwiftUI
import UniformTypeIdentifiers

enum WritingTab: String, CaseIterable {
  case prompt = "System prompt"
  case site = "Site profile"
  case voice = "Voice profile"
  case learned = "Writing rules"
  case files = "Voice & skills"
  case context = "Context"
  case jev = "Jev API"
  case local = "Local review"
  case preview = "Request preview"
  case highlights = "Highlights"
  var icon: String {
    switch self {
    case .prompt: return "text.alignleft"
    case .site: return "globe"
    case .voice: return "waveform"
    case .learned: return "checklist"
    case .files: return "doc.on.doc"
    case .context: return "slider.horizontal.3"
    case .jev: return "key"
    case .local: return "desktopcomputer"
    case .preview: return "eye"
    case .highlights: return "highlighter"
    }
  }
}
struct WritingSettings: View {
  @ObservedObject var m: Model
  @Environment(\.dismiss) var dismiss
  @AppStorage("provider") var provider = Provider.codex
  @AppStorage("folioLook") var look = Look.midnight
  @State var draft: PromptSettings
  @State var tab = WritingTab.prompt
  @State var preview = ""
  @State var problem = ""
  @State private var newKey = ""
  @State private var savedKey = false
  @State private var checking: Task<Void, Never>?
  @State private var connectionError = ""
  @State private var verified = false
  @State var selected: WritingFile?
  init(m: Model, tab: WritingTab = .prompt) {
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
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        HStack {
          Bookplate(color: look.accent)
          Text("Writing").font(.headline)
        }.padding(.bottom, 20).padding(.leading, 8)
        ForEach(WritingTab.allCases, id: \.self) { item in
          Button {
            tab = item
          } label: {
            HStack(spacing: 8) {
              Image(systemName: item.icon).frame(width: 18)
              Text(item.rawValue)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(9)
              .foregroundStyle(tab == item ? look.accent : look.text)
              .background(
                tab == item ? look.selection : Color.clear, in: RoundedRectangle(cornerRadius: 7)
              )
              .contentShape(Rectangle())
          }.buttonStyle(.plain)
        }
        Spacer()
        Text(m.site.name).font(.callout.bold())
        Text(provider.rawValue + " · " + m.chat.task.rawValue)
          .foregroundStyle(look.subtle)
      }.padding(.horizontal, 13).padding(.vertical, 24).frame(width: 199).background(look.rail)
      Divider()
      VStack(alignment: .leading, spacing: 14) {
        Text(tab.rawValue).font(.system(size: 22, weight: .semibold))
        switch tab {
        case .prompt:
          hint(
            "Use this as your writing brief across providers. Fold adds the selected guides and the output rules for Ask or Rewrite."
          )
          editor($draft.system)
          HStack {
            Button("Restore default prompt") { draft.system = PromptSettings.original }
            Spacer()
            Text("\(draft.system.count) characters").foregroundStyle(look.subtle)
          }
        case .site:
          Text(m.site.name).font(.headline)
          Picker(
            "Audience",
            selection: Binding(
              get: { draft.rules(m.site).audience },
              set: { value in draft.update(m.site) { $0.audience = value } })
          ) {
            ForEach(Audience.allCases, id: \.self) { Text($0.rawValue) }
          }
          hint(
            "Choose the people you write for here. This shapes suggested questions and which writing guides match. Other sites keep their own settings."
          )
          Text("Site instructions").fontWeight(.medium)
          hint(
            "Describe your reader, preferred vocabulary or house style. Leave blank to use the shared writing brief."
          )
          editor(
            Binding(
              get: { draft.rules(m.site).brief },
              set: { value in draft.update(m.site) { $0.brief = value } }))
        case .voice:
          let rules = draft.rules(m.site)
          Toggle(
            "Use for Voice, Polish and Social",
            isOn: Binding(
              get: { rules.useProfile == true },
              set: { value in draft.update(m.site) { $0.useProfile = value } }))
          hint(
            "Only this text joins matching requests. Build a profile from the site menu or write your own below."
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
            "Use for Voice, Polish and Social",
            isOn: Binding(
              get: { rules.useLearned == true },
              set: { value in draft.update(m.site) { $0.useLearned = value } }))
          hint(
            "Open revision history with ⇧⌘H and choose Learn from edits to draft rules. Keep only advice you would give a human editor."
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
        case .highlights:
          HighlightSettings(style:$m.highlightStyle,look:look)
        case .local:
          DeciderSetup(site: m.site)
          Spacer()
        case .jev: jev
        case .files: files
        case .context: context
        case .preview:
          hint(
            "Fold’s next \(provider.rawValue) request, including unsaved settings and current chat attachments. Provider instructions and CLI defaults may add more context."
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
            Button("Restore defaults") { m.highlightStyle = HighlightStyle() }.buttonStyle(.link)
          }
          if tab != .highlights && tab != .local && tab != .preview && tab != .jev { Button("Preview request") { tab = .preview } }
          Spacer()
          if (tab == .local || tab == .highlights) && draft == m.settings && typedKey.isEmpty {
            Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
          } else {
            Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
            Button("Save settings") { save() }.disabled(checking != nil).keyboardShortcut(
              .defaultAction
            ).buttonStyle(
              .borderedProminent)
          }
        }
      }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.frame(width: 812, height: 572).foregroundStyle(look.text).background(look.canvas)
      .onDisappear { checking?.cancel() }
      .onAppear { if tab == .preview { refresh() } }
      .onChange(of: tab) {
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
        "Choose relevant excerpts automatically",
        isOn: Binding(get: { draft.adaptive != false }, set: { draft.adaptive = $0 }))
      hint(
        draft.adaptive == false
          ? "Auto files are included in full. File choices below apply to " + m.site.name + "."
          : "For " + m.site.name
            + ", Auto uses relevant sections up to 4,200 characters total. Always and task choices send the full file. Add your own style guide below."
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
              }.labelsHidden().frame(width: 100)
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
      Toggle("Site name and article title", isOn: $draft.title)
      Toggle("Front matter", isOn: $draft.metadata)
      Toggle("Include the full article by default", isOn: $draft.full)
      Toggle("Use recent edits for voice and polish requests", isOn: $draft.voice)
      hint(
        "Fold uses up to two short edits from other posts on this site. Automatic mode caps previous exchanges at about 3,000 characters. A rewrite without a quote includes the whole article."
      )
      Stepper(
        "Previous exchanges with this provider · \(draft.history)", value: $draft.history,
        in: 0...20)
      Divider()
      Text("Additional context").fontWeight(.medium)
      hint("These notes accompany every message, across all sites.")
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
        "Jev reviews suggested internal links in Link Paths. One TypeSafe key works across all your sites on this Mac."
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
        "Test Connection uses one sample request to jev-latest. It sends no article text. Standard usage charges may apply."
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
      hint(
        typedKey.isEmpty
          ? "Select Jev in Link Paths to use this connection."
          : "Choose Save settings to store this key in macOS Keychain. Cancel leaves the saved key unchanged."
      )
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
      if draft != m.settings {
        _ = try draft.plan(m.site, task: m.chat.task, request: m.chat.request)
      }
      if !typedKey.isEmpty { try JevKey.save(typedKey) }
      try draft.save()
      if draft.voice != m.settings.voice { m.chat.voiceOverride = nil }
      if draft.full != m.settings.full { m.chat.fullOverride = nil }
      m.settings = draft
      dismiss()
    } catch { problem = error.localizedDescription }
  }
}
