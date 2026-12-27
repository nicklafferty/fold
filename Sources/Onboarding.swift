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
  let stages = ["Repository", "Content", "Samples", "Voice profile", "Blind comparison"]
  let titles = [
    "Connect your writing", "Where do you publish?", "Which pieces sound like you?",
    "Make it yours", "Your next milestones",
  ]
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 22) {
        HStack {
          Bookplate(color: look.accent)
          Text("Fold").font(.title2.bold())
        }.padding(.bottom, 22)
        ForEach((m.profileOnly ? 2 : 0)..<5, id: \.self) { i in
          HStack(spacing: 10) {
            Image(
              systemName: i < step ? "checkmark.circle.fill" : "\(i+1-(m.profileOnly ? 2:0)).circle"
            ).font(.title3)
            Text(stages[i]).fontWeight(i == step ? .semibold : .regular)
          }.foregroundStyle(i == step ? look.accent : look.subtle)
        }
        Spacer()
        VoiceWave(look: look, fraction: Double(step + 1) / 5).frame(height: 65)
        Image(systemName: "lock").foregroundStyle(look.subtle)
        hint("Voice analysis stays on this Mac until you choose to send it.")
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
            Label("What happens in a test?", systemImage: "rectangle.split.2x1").font(.headline)
            hint(
              "Voice studio writes two drafts from the same facts. A judge compares both with your original twice, swapping the order. Start against plain instructions. Next time, try to beat your last version."
            )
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
          Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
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
            if step == 4 && !m.profileOnly { Button("Open library") { finish(skip: false) } }
            if step == 2 && !m.profileOnly { Button("Skip voice setup") { finish(skip: true) } }
            Button(
              [
                "Find content", "Load posts", "Build profile",
                "See milestones", m.profileOnly ? "Save profile" : "Open voice studio",
              ][step]
            ) { advance() }
            .buttonStyle(.borderedProminent).keyboardShortcut(.defaultAction)
            .disabled(
              (step == 0 && address.isEmpty) || (step == 1 && folders.isEmpty)
                || (step == 2 && samples.isEmpty)
                || (step == 3 && summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty))
          }
        }.controlSize(.large)
      }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }.frame(width: 812, height: 572).background(look.canvas).foregroundStyle(look.text).tint(
      look.accent
    ).preferredColorScheme(look == .midnight ? .dark : .light)
      .disabled(!working.isEmpty).interactiveDismissDisabled(!working.isEmpty)
      .onAppear {
        if m.profileOnly {
          site = m.site
          prepare(m.posts)
        }
      }
  }
  func hint(_ s: String) -> some View {
    Text(s).font(.callout).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(look.subtle)
  }
  var source: some View {
    VStack(alignment: .leading, spacing: 16) {
      hint(
        "Fold looks for Markdown and MDX on the default branch. You’ll choose which folders to keep in your library."
      )
      Text("GitHub repository").font(.headline).padding(.top, 14)
      TextField("https://github.com/owner/repository", text: $address).textFieldStyle(.plain)
        .padding(12).background(look.rail, in: RoundedRectangle(cornerRadius: 8))
      Button {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false
        if panel.runModal() == .OK, let url = panel.url { inspect(url) }
      } label: {
        Label("Choose a local GitHub checkout…", systemImage: "folder")
      }.buttonStyle(.plain).foregroundStyle(look.accent)
      Divider().padding(.vertical, 10)
      Text("Private repository?").font(.headline)
      hint(
        "Fold uses Git credentials on this Mac. You can also sign in with GitHub CLI in Terminal, then return here."
      )
      HStack {
        Text("gh auth login").font(.body.monospaced()).textSelection(.enabled)
        Spacer()
        Link("Get GitHub CLI ↗", destination: URL(string: "https://cli.github.com/")!)
      }
    }
  }
  var selection: some View {
    VStack(alignment: .leading, spacing: 12) {
      hint(
        "Found \(options.count) groups on \(site.branch). Each file belongs to one group. Only selected groups appear in the editor."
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
  func advance() {
    switch step {
    case 0: inspect(nil)
    case 1:
      site.folders = folders.sorted()
      let current = site
      run("Loading posts…") {
        let loaded = try await Task.detached { try Git(current).posts() }.value
        guard !loaded.isEmpty else { throw Failure("No posts found. Select a different folder.") }
        prepare(loaded)
      }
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
      m.afterSetup = !m.profileOnly
      finish(skip: false)
    }
  }
  func inspect(_ url: URL?) {
    let text = address
    let known = m.sites
    run("Finding content…") {
      let (target, choices) = try await Task.detached {
        try Connect.inspect(text, local: url, sites: known)
      }.value
      site = target
      options = choices
      if let old = known.first(where: { $0.slug == target.slug }) {
        folders = Set(choices.filter { old.contains($0.paths[0]) }.map(\.id))
      } else {
        folders = [choices[0].id]
      }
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
      do { try await action() } catch { problem = error.localizedDescription }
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
        var sites = m.sites
        if let i = sites.firstIndex(where: { $0.slug == site.slug }) {
          sites[i] = site
        } else {
          sites.append(site)
        }
        try RepositoryList().save(sites)
        m.sites = sites
        m.load(site)
      }
      dismiss()
    } catch { problem = error.localizedDescription }
  }
}
