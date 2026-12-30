import SwiftUI

struct Onboarding: View {
  @ObservedObject var m: Model
  @AppStorage("folioLook") var look = Look.midnight
  @Environment(\.dismiss) var dismiss
  @State var step = 0
  @State var address = ""
  @State var site = Site.empty
  @State var options = [FolderOption]()
  @State var folders = Set<String>()
  @State var posts = [Post]()
  @State var samples = Set<String>()
  @State var search = ""
  @State var summary = ""
  @State var use = false
  @State var audience = Audience.neutral
  @State var problem = ""
  @State var working = ""
  @State var goals: VoiceProgress?
  @State var accessHelp = false
  @State var projects: [URL] = []
  var connecting: Bool { step < 2 && !m.profileOnly }
  var emptyAddress: Bool { address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
  let stages = ["Connect a site", "Choose folders", "Samples", "Voice profile", "Blind comparison"]
  let titles = [
    "Add a website", "Choose what to open", "Which pieces sound like you?",
    "Make it yours", "Your next milestones",
  ]
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  @State var started = false
  @State var showFolders = false
  var firstRun: Bool { m.sites.isEmpty && connecting }
  enum Stage: Int { case folders = 2, practice, editing, evals, providers, archive, tryVoice, tools, ready }
  @State var stage = Stage.folders
  @State private var revealed: Stage?
  @State var index = [ArticleHit]()
  @State var picked: ArticleHit?
  @State private var bufferSetup = false
  @State private var bufferCount = 0
  @AppStorage("fold.library.scanTells") private var scanTells = true
  @State var localSetup = false
  @State var jevSetup = false
  @State var practiceText = VoicePair.original
  @State var profileReady = false
  @State var framework: String?
  @State var counts = [Int]()
  @AppStorage("provider") var provider = Provider.codex
  var lesson: Bool { stage == .practice || stage == .editing || stage == .evals }
  var waitingForShortcut: Bool { lesson && revealed != stage }
  var lessonTransition: AnyTransition {
    reduceMotion ? .opacity : .opacity.combined(with: .scale(scale: 0.975)).combined(with: .offset(y: 10))
  }
  var page: Int { step == 1 ? stage.rawValue : started ? 1 : 0 }

  var body: some View {
    Group {
      if firstRun {
        welcome
          .frame(width: min(1080, (NSScreen.main?.visibleFrame.width ?? 1200) - 70),
                 height: min(650, (NSScreen.main?.visibleFrame.height ?? 800) - 90))
      } else {
        setupPanel.frame(width: 812, height: 572)
      }
    }.background(look.canvas).foregroundStyle(look.text)
      .tint(look.accent).preferredColorScheme(look == .midnight ? .dark : .light)
      .disabled(!working.isEmpty).interactiveDismissDisabled(!working.isEmpty)
      .onAppear {
        if m.profileOnly {
          site = m.site
          prepare(m.posts)
        }
      }
  }
  var welcome: some View {
    ZStack(alignment: .bottom) {
      RadialGradient(colors: [look.accent.opacity(page == 0 ? 0.14 : 0.06), .clear],
        center: UnitPoint(x: 0.5, y: 0.4), startRadius: 0, endRadius: 340)
      VStack(spacing: 16) {
        if page == 0 {
          WelcomeRibbon(look: look).padding(.bottom, 40)
          headline("Welcome to Fold")
          Text("Write in your voice. Teach Fold what to keep.").foregroundStyle(look.subtle)
        } else if page == 1 {
          headline("Where do you write?")
          Text("Choose a project you’ve cloned from GitHub.").foregroundStyle(look.subtle)
          VStack(spacing: 16) {
            repositoryField
            if accessHelp { privateHelp }
          }.font(.body).frame(width: 460).padding(.top, 18)
          Button("Start writing without GitHub") {
            site = .notebook
            picked = nil
            profileReady = false
            summary = ""
            posts = []
            samples = []
            index = []
            counts = []
            framework = nil
            step = 1
            stage = .practice
          }.buttonStyle(.plain).foregroundStyle(look.accent).padding(.top, 12)
        } else if lesson {
          ZStack {
            if waitingForShortcut {
              practicePrompt.transition(lessonTransition)
            } else if stage == .practice {
              // Scaling during focus can leave the native search field and
              // scroll view at fractional offsets after the transition ends.
              tourPalette.transition(
                reduceMotion ? .opacity : .opacity.combined(with: .offset(y: 10)))
            } else {
              WelcomeExamples(look: look, eval: stage == .evals).transition(lessonTransition)
            }
          }.animation(reduceMotion ? nil : .smooth(duration: 0.44), value: revealed)
        } else if stage == .providers {
          headline("Your AI connections")
          ModelSetupPage(look: look, selected: $provider, catalog: m.catalog, onboarding: true)
            .font(.body).multilineTextAlignment(.leading).frame(width: 460).fixedSize(horizontal: false, vertical: true)
        } else if stage == .archive {
          headline("What sounds like you?")
          if summary.isEmpty && !posts.isEmpty {
            VoiceSampler(posts: posts, guide: $summary, selected: $samples)
              .font(.body).multilineTextAlignment(.leading)
          } else {
            Text(posts.isEmpty ? "Write a style note, like “Use first person and keep my sentences short.” Or try the sample." : "Review your style notes. Your test sends these notes and the paragraph you choose.")
            TextEditor(text: $summary).frame(height: 180).font(.body).multilineTextAlignment(.leading)
            if !posts.isEmpty { Button("Choose again") { summary = ""; samples = [] } }
          }
        } else if stage == .tryVoice {
          headline("Try your voice")
          VoiceTryout(guide: summary, look: look, catalog: m.catalog, passage: $practiceText)
            .font(.body).multilineTextAlignment(.leading)
        } else if stage == .tools {
          tools
        } else if stage == .ready {
          if site.offline {
            headline("Time to start writing")
            Text("Your first draft, Get Started, stays on this Mac.").foregroundStyle(look.subtle)
          } else {
          WritingChart(look: look, counts: Array(counts.prefix(24)))
            .padding(.bottom, 12)
          headline("Time to start writing")
          Text([framework, "\(posts.count) files", "\(counts.reduce(0,+).formatted()) words"].compactMap { $0 }.joined(separator: " · "))
            .foregroundStyle(look.accent)
          Text(site.slug).foregroundStyle(look.subtle).lineLimit(1)
          }
        } else {
          Text(site.slug).foregroundStyle(look.accent).lineLimit(1).truncationMode(.middle)
          headline(framework.map { "Your site uses " + $0 } ?? "We found your Markdown files")
          if showFolders {
            selection.frame(height: 245).font(.body)
          } else {
            let chosen = options.filter { folders.contains($0.id) }
            Text("Fold will open \(chosen.reduce(0) { $0 + $1.paths.count }) files in \(chosen.map(\.label).joined(separator: ", "))")
              .lineLimit(2).truncationMode(.middle).foregroundStyle(look.subtle)
            Button("Change folders…") { showFolders = true }.buttonStyle(.plain)
              .foregroundStyle(look.accent).font(.body)
          }
        }
        if !problem.isEmpty {
          ScrollView { Text(problem).foregroundStyle(.orange).textSelection(.enabled) }
            .font(.body).frame(height: 48)
        }
      }.font(.system(size: 16)).multilineTextAlignment(.center)
        .frame(width: 530).padding(.bottom, 36)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .id(page).transition(lessonTransition)
      HStack(spacing: 8) {
        if page > 0 {
          Button {
            previousPage()
          } label: {
            Image(systemName: "chevron.left").frame(width: 34, height: 34)
              .background(look.text.opacity(0.09), in: Circle())
          }.buttonStyle(.plain).accessibilityLabel("Back").padding(.trailing, 8)
        }
        ForEach(0...Stage.ready.rawValue, id: \.self) { number in
          Capsule().fill(page == number ? look.accent : look.text.opacity(0.18))
            .frame(width: page == number ? 42 : 13, height: 4)
        }
        Spacer()
        if working.isEmpty {
          if lesson && waitingForShortcut {
            Button("Skip practice") { revealed = nil; stage = .providers }.buttonStyle(.plain).foregroundStyle(look.subtle)
          }
          if !waitingForShortcut && page != 1 {
            if stage == .practice {
              Button("Continue") { nextPage() }.buttonStyle(.foldPrimary)
            } else {
              Button { nextPage() } label: {
                HStack(spacing: 12) {
                  Text(nextTitle)
                  Image(systemName: "return").imageScale(.small)
                }.padding(.vertical, 5).padding(.horizontal, 6)
              }.buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction)
                .disabled(page == 2 && folders.isEmpty)
            }
          }
        } else {
          ProgressView().controlSize(.small)
          Text(working)
        }
      }.padding(22)
    }.onExitCommand { if lesson { previousPage() } else if working.isEmpty { dismiss() } }.background(look == .midnight ? Color(white: 0.043) : look.canvas)
      .animation(reduceMotion ? nil : .smooth(duration: 0.4), value: page)
      .animation(reduceMotion ? nil : .smooth(duration: 0.35), value: waitingForShortcut)
  }
  var practicePrompt: some View {
    let letter = stage == .evals ? "E" : "K"
    return VStack(spacing: 18) {
      switch stage {
      case .practice:
        headline("Find any command")
        Text("Press ⌘K to explore commands and search your posts.")
      case .editing:
        headline("Edit a single line")
        Text("With text selected, press ⌘K to ask AI for a rewrite.")
      default:
        headline("Compare AI rewrites")
        Text("Press ⌘E to compare three responses and pick your favorite.")
      }
      if stage != .practice {
        Text(stage == .editing ? "I was able to check 48 pages." : "Of the 48 pages I checked, 11 had no incoming links.")
          .font(.system(size: 18)).foregroundStyle(look.text)
          .padding(.horizontal, 5).padding(.vertical, 3)
          .background(look.accent.opacity(0.23), in: RoundedRectangle(cornerRadius: 4))
          .padding(.top, 12)
      }
      HStack(spacing: 10) {
        ForEach(["⌘", letter], id: \.self) { key in
          Text(key).font(.system(size: 31, weight: .medium))
            .frame(width: 68, height: 62)
            .background(look.selection, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(look.accent.opacity(0.5)))
        }
      }.foregroundStyle(look.text).padding(.top, 16)
        .accessibilityElement(children: .ignore).accessibilityLabel("Command " + letter)
        .background {
          Button("") { revealed = stage }
            .keyboardShortcut(KeyEquivalent(Character(letter.lowercased())))
            .buttonStyle(.plain).frame(width: 0, height: 0).clipped()
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }
  }
  var tourPalette: some View {
    var commands = CommandSearch()
    commands.articles = index
    return CommandPalette(look: look, tourArticle: { hit in
      picked = hit
      nextPage()
    }, choose: { action in
      if action == nil { revealed = nil } else { nextPage() }
    }, search: commands)
    .font(.body).multilineTextAlignment(.leading)
    .clipShape(RoundedRectangle(cornerRadius: 15))
    .overlay(RoundedRectangle(cornerRadius: 15).stroke(look.text.opacity(0.12)))
    .shadow(color: .black.opacity(0.24), radius: 24, y: 10)
  }
  @ViewBuilder var tools: some View {
    headline("Optional tools")
    let seconds = max(1, Int(ceil(Double(counts.reduce(0,+)) / 150_000)))
    Toggle(isOn: $scanTells) {
      VStack(alignment: .leading, spacing: 5) {
        Text("Scan for common AI tells").font(.headline)
        hint("Flag stock phrases in the sidebar. About \(seconds) \(seconds == 1 ? "second" : "seconds") on this Mac for \(posts.count) files. Runs in the background.")
      }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
    }.toggleStyle(FoldToggle(isSwitch: true)).frame(width: 480)
    VStack(spacing: 18) {
      tool("Check edits with Perplexity Decider", "Check whether edits keep your meaning. Optional 5.8 GB download.", "Set up…") { localSetup = true }
      Divider()
      tool("Share with Buffer", "Turn an article into X and LinkedIn posts. Open Social posts with ⌘K.", bufferCount == 0 ? "Connect…" : "Connected ✓") {
        bufferSetup = true
      }
    }.frame(width: 480).padding(.top, 12)
      .sheet(isPresented: $bufferSetup) {
        BufferSetup(look: look) { bufferCount = $0.count }.buttonStyle(.foldSecondary)
      }
      .sheet(isPresented: $localSetup) {
        VStack(alignment: .leading, spacing: 20) {
          DeciderSetup(site: site)
          HStack { Spacer(); Button("Done") { localSetup = false }.keyboardShortcut(.cancelAction) }
        }.padding(26).frame(width: 480).background(look.canvas)
      }
  }
  func tool(_ title: String, _ detail: String, _ label: String, _ action: @escaping () -> Void) -> some View {
    HStack(spacing: 22) {
      VStack(alignment: .leading, spacing: 5) {
        Text(title).font(.headline)
        hint(detail)
      }.multilineTextAlignment(.leading)
      Spacer()
      Button(label, action: action)
    }
  }
  var nextTitle: String {
    if stage == .archive { return summary.isEmpty ? "Try a sample" : "Use this profile" }
    switch page {
    case 0: return "Get Started"
    case Stage.ready.rawValue: return "Open editor"
    default: return "Continue"
    }
  }
  func nextPage() {
    guard !waitingForShortcut else { return }
    revealed = nil
    if stage == .archive {
      profileReady = !summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      stage = .tryVoice
      return
    }
    switch page {
    case 0: started = true
    case Stage.ready.rawValue: finish(skip: !profileReady)
    case 3...: if let next = Stage(rawValue: page + 1) { stage = next }
    default: advance()
    }
  }
  func previousPage() {
    problem = ""
    projects = []
    if revealed != nil { revealed = nil; return }
    switch stage {
    case .practice where site.offline:
      step = 0; stage = .folders; site = .empty
    case .ready, .tools, .tryVoice, .archive, .providers, .evals, .editing, .practice:
      stage = Stage(rawValue: page - 1) ?? .folders
    case .folders:
      if step == 1 { step = 0; showFolders = false } else { started = false }
    }
  }
  func headline(_ title: String) -> some View {
    Text(title).font(.custom("InterVariable", size: 34).weight(.semibold))
  }
  var setupPanel: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 22) {
        HStack {
          Bookplate(color: look.accent)
          Text("Fold").font(.title2.bold())
        }.padding(.bottom, 22)
        ForEach((connecting ? 0 : 2)..<(connecting ? 2 : 5), id: \.self) { i in
          HStack(spacing: 10) {
            Image(
              systemName: i < step ? "checkmark.circle.fill" : "\(i+1-(connecting ? 0:2)).circle"
            ).font(.title3)
            Text(stages[i]).fontWeight(i == step ? .semibold : .regular)
          }.foregroundStyle(i == step ? look.accent : look.subtle)
        }
        Spacer()
        if connecting {
          Text("In the editor").font(.headline)
          ForEach([("Find a post", "⌘K"), ("Split preview", "⌘]"), ("Save locally", "⌘S")], id: \.0) { pair in
            HStack {
              Text(pair.0).foregroundStyle(look.subtle)
              Spacer()
              Text(pair.1).fontWeight(.medium).foregroundStyle(look.accent)
            }
          }
        } else {
          VoiceWave(look: look, fraction: Double(step - 1) / 3).frame(height: 65)
          hint("Voice analysis stays on this Mac until you choose to send it.")
        }
      }.padding(24).frame(width: 202).background(look.rail)
      VStack(alignment: .leading, spacing: 16) {
        if step > 0 { Text(site.slug).foregroundStyle(look.accent).lineLimit(1) }
        Text(titles[step]).font(.custom("InterVariable", size: 25).weight(.semibold))
        switch step {
        case 0: source
        case 1: selection
        case 2: examples
        case 3: review
        default:
          if let goals {
            Milestones(look: look, progress: goals, hasProfile: true)
            Divider()
            hint("Fold uses your saved profile when you ask for an edit in your voice.")
          }
        }
        Spacer(minLength: 0)
        if !problem.isEmpty {
          ScrollView {
            Text(problem).foregroundStyle(.orange).textSelection(.enabled).frame(
              maxWidth: .infinity, alignment: .leading)
          }.frame(height: 58)
        }
        Divider()
        HStack {
          Button("Cancel") { if m.sites.isEmpty && step >= 2 { step = 1 } else { dismiss() } }.keyboardShortcut(.cancelAction)
          if step > (m.profileOnly ? 2 : 0) {
            Button("Back") {
              step -= 1
              problem = ""
              search = ""
            }
          }
          Spacer()
          if !working.isEmpty {
            ProgressView().controlSize(.small)
            Text(working).foregroundStyle(look.subtle)
          } else {
            if step == 1 {
              Button("Set up my voice…") { loadPosts(voice: true) }.disabled(folders.isEmpty)
            }
            if step == 4 && !m.profileOnly && !m.sites.isEmpty { Button("Open library") { finish(skip: false) } }
            if step == 2 && !m.profileOnly { Button("Skip voice setup") { if m.sites.isEmpty { step = 1 } else { finish(skip: true) } } }
            Button(
              [
                "Find content", "Open editor", "Build profile",
                "See milestones", "Save profile",
              ][step]
            ) { advance() }
            .buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction)
            .disabled(
              (step == 0 && emptyAddress) || (step == 1 && folders.isEmpty)
                || (step == 2 && samples.isEmpty)
                || (step == 3 && summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
          }
        }.controlSize(.large)
      }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
  }
  func hint(_ s: String) -> some View {
    Text(s).font(.callout).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(look.subtle)
  }
  var source: some View {
    VStack(alignment: .leading, spacing: 16) {
      hint("Edit Markdown from GitHub on your Mac. Your drafts stay local until you choose Push.")
      Text("GitHub repository").font(.headline).padding(.top, 8)
      repositoryField
      if accessHelp { privateHelp }
    }
  }
  func chooseFolder() {
    let panel = NSOpenPanel()
    panel.message = "Choose your GitHub project or a folder inside it."
    panel.canChooseFiles = false
    panel.canChooseDirectories = true
    panel.allowsMultipleSelection = false
    if panel.runModal() == .OK, let url = panel.url { inspect(url) }
  }

  @ViewBuilder var repositoryField: some View {
    Button(action: chooseFolder) {
      Label("Choose local folder", systemImage: "folder")
        .padding(.vertical, 6).frame(maxWidth: .infinity)
    }.buttonStyle(.foldPrimary)
    if !projects.isEmpty {
      Menu {
        ForEach(projects, id: \.self) { project in
          Button(project.lastPathComponent) { inspect(project) }
        }
      } label: { Label("Choose a project in this folder", systemImage: "folder.badge.questionmark") }
      .foldMenu()
    }
    HStack {
      Rectangle().fill(look.subtle.opacity(0.24)).frame(height: 1)
      Text("or").foregroundStyle(look.subtle).font(.callout)
      Rectangle().fill(look.subtle.opacity(0.24)).frame(height: 1)
    }
    HStack(spacing: 10) {
      Image(systemName: "link").foregroundStyle(look.subtle)
      TextField("Paste a GitHub URL", text: $address).textFieldStyle(.plain)
        .multilineTextAlignment(.leading)
        .accessibilityLabel("GitHub repository")
        .onChange(of: address) { problem = ""; projects = [] }
        .onSubmit { if working.isEmpty { inspect(nil) } }
      if firstRun && !emptyAddress {
        Button { inspect(nil) } label: { Image(systemName: "arrow.right.circle.fill").font(.title2) }
          .buttonStyle(.plain).foregroundStyle(look.accent).accessibilityLabel("Find content")
      }
    }.padding(12).background(look.selection, in: RoundedRectangle(cornerRadius: 8))
    if !emptyAddress {
      if let name = try? Connect.pastedSlug(address) {
        hint("Open " + name + " on its default branch")
      } else {
        hint("Use a link like https://github.com/owner/project")
      }
    }
    Button("Private repo?", systemImage: accessHelp ? "chevron.up" : "chevron.down") {
      accessHelp.toggle()
    }.buttonStyle(.plain).foregroundStyle(look.accent)
  }
  @ViewBuilder var privateHelp: some View {
        hint("Fold uses Git credentials on this Mac. Sign in with GitHub CLI in Terminal, then try again.")
        HStack {
          Text("gh auth login").font(.body.monospaced()).textSelection(.enabled)
          Spacer()
          Link("Get GitHub CLI ↗", destination: URL(string: "https://cli.github.com/")!)
        }
  }
  var selection: some View {
    VStack(alignment: .leading, spacing: 12) {
      hint(
        "Fold found \(options.reduce(0) { $0 + $1.paths.count }) Markdown files on \(site.branch). Choose folders for your library. You can add a voice profile later from the File menu."
      )
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(options) { option in
            Toggle(isOn: binding($folders, option.id)) {
              HStack {
                VStack(alignment: .leading, spacing: 4) {
                  Text(option.label).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                  Text((option.paths[0] as NSString).lastPathComponent).font(.caption)
                    .foregroundStyle(look.subtle).lineLimit(1)
                }
                Spacer()
                Text("\(option.paths.count) files").foregroundStyle(look.subtle)
              }
            }.padding(.vertical, 9)
            Divider()
          }
        }
      }
    }
  }
  func binding(_ set: Binding<Set<String>>, _ id: String) -> Binding<Bool> {
    Binding(
      get: { set.wrappedValue.contains(id) },
      set: { on in if on { set.wrappedValue.insert(id) } else { set.wrappedValue.remove(id) } })
  }
  var examples: some View {
    VStack(alignment: .leading, spacing: 12) {
      hint(
        "Choose writing in one format. Leave three posts of 100+ words unchecked for blind tests. Filter by author before clicking Suggest."
      )
      HStack {
        TextField("Find writing", text: $search)
        Text("\(samples.count) selected").monospacedDigit()
        Button("Clear") { samples = [] }
        Button("Suggest") { samples = VoiceAnalysis.training(matches) }
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(matches) { p in
            Toggle(isOn: binding($samples, p.path)) {
              VStack(alignment: .leading, spacing: 3) {
                Text(p.title).fontWeight(.medium).lineLimit(1)
                Text([p.author, p.date, p.path].filter { !$0.isEmpty }.joined(separator: " · "))
                  .font(.caption).foregroundStyle(look.subtle).lineLimit(1).truncationMode(.middle)
              }
            }.padding(.vertical, 8).help(String(p.body.prefix(360)))
            Divider()
          }
        }
      }
    }
  }
  var matches: [Post] {
    search.isEmpty
      ? posts
      : posts.filter {
        ($0.title + " " + $0.author + " " + $0.path).localizedCaseInsensitiveContains(search)
      }
  }
  var review: some View {
    VStack(alignment: .leading, spacing: 12) {
      Picker("Audience", selection: $audience) {
        ForEach(Audience.allCases, id: \.self) { a in Text(a.rawValue).tag(a) }
      }.frame(width: 270)
      hint(
        "These are rough estimates for English prose. Edit the profile to add your tone, favorite phrases or words to avoid."
      )
      TextEditor(text: $summary).scrollContentBackground(.hidden).lineSpacing(3).padding(10)
        .background(look.rail, in: RoundedRectangle(cornerRadius: 8))
      Toggle("Send this profile for Voice, Polish and Social requests", isOn: $use)
      hint(
        "\(summary.count) characters. Sample articles stay local. Start with this profile alone. If needed, add one or two short guides under 4,200 characters combined in Writing Settings."
      )
    }
  }
  func loadPosts(voice: Bool) {
    site.folders = folders.sorted()
    let current = site
    run("Opening posts…") {
      let loaded = try await m.repositories.posts(current)
      guard !loaded.isEmpty else { throw Failure("No posts found. Select a different folder.") }
      if voice { prepare(loaded) }
      else if firstRun {
        if index.first?.site != current { picked = nil; profileReady = false; summary = ""; samples = [] }
        posts = loaded
        let stats = await Task.detached {
          (loaded.map { ArticleHit($0, site: current) },
           loaded.map { $0.body.split(whereSeparator: \.isWhitespace).count })
        }.value
        index = stats.0
        counts = stats.1
        stage = .practice
      } else { finish(skip: true) }
    }
  }
  func advance() {
    switch step {
    case 0: inspect(nil)
    case 1: loadPosts(voice: false)
    case 2:
      let chosen = posts.filter { samples.contains($0.path) }
      run("Reading samples…") {
        summary = try await Task.detached { try VoiceAnalysis.describe(chosen) }.value
        step = 3
      }
    case 3:
      var rules = m.settings.rules(site)
      rules.voiceProfile = summary
      rules.voiceSamples = Array(samples)
      let store = m.store
      let target = site
      let list = posts
      let version = VoiceVersion(rules)
      run("Checking progress…") {
        goals = try await Task.detached {
          let previous = try VoiceTrial.load(store, target).first {
            $0.current.text != version.text
          }
          return try VoiceProgress(
            posts: list, site: target, history: store.history(), version: version,
            against: previous?.current ?? .plain)
        }.value
        step = 4
      }
    default:
      if m.sites.isEmpty && !m.profileOnly {
        profileReady = true
        step = 1
        return
      }
      m.afterSetup = !m.profileOnly
      finish(skip: false)
    }
  }
  func inspect(_ url: URL?) {
    guard working.isEmpty, url != nil || !emptyAddress else { return }
    projects = []
    if url == nil && (try? Connect.pastedSlug(address)) == nil {
      problem = "Check the GitHub link and leave out passwords or tokens."
      return
    }
    let text = address.trimmingCharacters(in: .whitespacesAndNewlines)
    let known = m.sites
    run("Finding content…") {
      let (target, choices) = try await Task.detached {
        do { return try Connect.inspect(text, local: url, sites: known) }
        catch let error as Failure {
          let message = error.localizedDescription
          if message.contains("fatal:") || message.contains("error:") {
            throw Failure("Fold couldn’t load the repository. Check your connection and GitHub access, then try again.")
          }
          throw error
        }
      }.value
      framework = await Task.detached {
        guard let tree = try? Git(target).run(["ls-tree", "-rz", "--name-only", Git(target).ref]) else { return nil as String? }
        return SiteFramework.detect(tree.components(separatedBy: "\0"), near: choices[0].id)
      }.value
      if url == nil { address = text }
      site = target
      options = choices
      if let old = known.first(where: { $0.slug == target.slug }) {
        folders = Set(choices.filter { old.contains($0.paths[0]) }.map(\.id))
      } else {
        folders = [choices[0].id]
      }
      if folders.isEmpty { folders = [choices[0].id] }
      showFolders = false
      step = 1
    }
  }
  func prepare(_ list: [Post]) {
    posts = list
    search = ""
    let rules = m.settings.rules(site)
    use = rules.useProfile == true
    audience = rules.audience
    samples = Set(rules.voiceSamples ?? []).intersection(list.map(\.path))
    if samples.isEmpty { samples = VoiceAnalysis.training(list) }
    step = 2
  }
  func run(_ message: String, _ action: @escaping @MainActor () async throws -> Void) {
    working = message
    problem = ""
    Task {
      defer { working = "" }
      do { try await action() }
      catch let choices as Connect.FolderChoices { projects = choices.folders }
      catch { problem = error.localizedDescription }
    }
  }
  func finish(skip: Bool) {
    do {
      var settings = m.settings
      if !skip {
        settings.update(site) { rules in
          rules.voiceProfile = summary
          rules.voiceSamples = samples.sorted()
          rules.useProfile = use
          rules.audience = audience
        }
        try settings.save()
        m.settings = settings
      }
      if !m.profileOnly {
        try m.connectSite(site, initialPath: picked?.path)
      }
      dismiss()
    } catch { problem = error.localizedDescription }
  }
}

// Draw the same four physical surfaces as the app icon. No movie or continuous timer.
private struct WelcomeRibbon: View {
  let look: Look
  @State private var unfolded = false
  @Environment(\.accessibilityReduceMotion) private var reduce
  var body: some View {
    let icon = FoldIcon(rawValue: look.rawValue) ?? .midnight
    RibbonDrawing(layers: (0..<4).map { Image(decorative: icon.image(480, tile: false, ribbonLayer: $0), scale: 3) },
                  progress: reduce || unfolded ? 1 : 0)
      .frame(width: 146, height: 146)
      .accessibilityHidden(true)
      .onAppear {
        if !reduce { withAnimation(.linear(duration: 1.48)) { unfolded = true } }
      }
  }
}

private struct RibbonDrawing: View, Animatable {
  let layers: [Image]
  var progress: Double
  var animatableData: Double {
    get { progress }
    set { progress = newValue }
  }
  var body: some View {
    Canvas { context, size in
      let rect = CGRect(origin: .zero, size: size)
      // The hinge stays fixed where each surface meets the previous fold.
      for (i, layer) in layers.enumerated() {
        let start = [0.0, 0.31, 0.48, 0.14][i]
        let t = min(1, max(0, (progress - start) / 0.52))
        if t == 0 { continue }
        let angle = pow(1 - t, 3) * (i == 1 ? -1.5 : 1.5)
        let hinge = size.height * [0.92, 0.54, 0.42, 0.8][i]
        var face = context
        face.translateBy(x: 0, y: hinge)
        face.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.36 * sin(angle),
                                           d: cos(angle), tx: 0, ty: 0))
        face.translateBy(x: 0, y: -hinge)
        face.opacity = min(1, t * 4)
        face.draw(layer, in: rect)
        if t < 1 {
          face.clipToLayer { $0.draw(layer, in: rect) }
          let x = CGFloat(t * 1.5 - 0.25) * size.width
          face.fill(Path(rect), with: .linearGradient(
            Gradient(colors: [.clear, .white.opacity(0.32), .clear]),
            startPoint: CGPoint(x: x - 42, y: 0), endPoint: CGPoint(x: x + 42, y: 25)))
        }
      }
    }
  }
}
