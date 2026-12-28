import CoreText
import SwiftUI

let ink = Color(white: 0.098)
let paper = Color(white: 0.98)
let muted = Color(white: 0.39)

struct DiffView: View {
  let lines: [String]
  init(before: String, after: String) {
    lines = Revision(time: Date(), site: "", path: "", before: before, after: after).changes
  }
  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 3) {
        if lines.isEmpty { Text("No changes").foregroundStyle(muted).padding() }
        ForEach(lines.indices, id: \.self) { i in
          Text(lines[i]).font(.system(size: 14, design: .monospaced)).lineSpacing(4).textSelection(
            .enabled
          )
          .padding(8).frame(maxWidth: .infinity, alignment: .leading)
          .background((lines[i].hasPrefix("+") ? Color.green : Color.red).opacity(0.11))
        }
      }
    }
  }
}

struct MoreViews: View {
  let current: Mode
  let look: Look
  let choose: (Mode) -> Void
  var artwork: (() -> Void)? = nil
  @State private var hovered: Mode?
  var body: some View {
    VStack(spacing: 2) {
      ForEach(Mode.secondary, id: \.self) { mode in
        Button {
          choose(mode)
        } label: {
          HStack(spacing: 10) {
            Image(systemName: mode.icon).frame(width: 17).foregroundStyle(look.accent)
            Text(mode.rawValue)
            Spacer()
            if mode == current { Image(systemName: "checkmark").foregroundStyle(look.accent) }
          }.padding(.horizontal, 10).frame(height: 33).contentShape(Rectangle())
            .background(
              hovered == mode || current == mode ? look.selection : .clear,
              in: RoundedRectangle(cornerRadius: 6))
        }.buttonStyle(.plain).onHover { hovered = $0 ? mode : nil }
      }
      if let artwork {
        Divider()
        Button(action: artwork) {
          Label("Post images", systemImage: "photo").frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).frame(height: 33).contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }.padding(7).frame(width: 184).background(look.rail).foregroundStyle(look.text)
  }
}
struct Desk: View {
  @State private var more = false
  @ObservedObject var m: Model
  @AppStorage("folioLook") var look = Look.midnight
  @State var choosingSite = false
  var muted: Color { look.subtle }
  @AppStorage("fold.library.width") private var libraryWidth = 276.0
  var sidebar: some View {
    VStack(spacing: 12) {
      Button {
        choosingSite.toggle()
      } label: {
        HStack(spacing: 10) {
          Bookplate(color: look.accent)
          Text(m.allSites ? "All sites" : m.site.name).lineLimit(1).truncationMode(.middle).font(
            .custom("InterVariable", size: 14).weight(.semibold))
          Spacer()
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)).foregroundStyle(
            muted)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).popover(isPresented: $choosingSite) {
        VStack(alignment: .leading, spacing: 6) {
          SiteChoices(m: m) { target in
            choosingSite = false
            m.switchLibrary(to: target)
          }
          Divider()
          Button {
            choosingSite = false
            m.setup()
          } label: {
            Label("Add new website", systemImage: "plus")
              .frame(maxWidth: .infinity, alignment: .leading).padding(7).contentShape(Rectangle())
          }.buttonStyle(.plain).foregroundStyle(look.accent)
        }.frame(width: 238).padding(10)
      }
      .onChange(of: m.site) { choosingSite = false }
      .onChange(of: m.allSites) { choosingSite = false }
      .padding(.horizontal, 19).frame(height: 44)
      LibraryList(m: m, look: look)
      Divider()
      HStack {
        Image(systemName: "arrow.triangle.branch")
        if m.allSites { Text(m.site.name).lineLimit(1).truncationMode(.middle) }
        Text(m.site.branch).lineLimit(1)
        Spacer()
        if !m.allSites && m.query.isEmpty {
          Text("\(m.posts.count { !m.blogs || m.site.isArticle($0.path) || m.dirty.contains($0.path) }) files")
        }
        Button {
          m.load(m.site, refresh: true)
        } label: {
          Image(systemName: "arrow.clockwise")
        }.buttonStyle(.plain).help("Fetch from GitHub  ⌘R")
      }.font(.system(size: 12)).foregroundStyle(muted).padding(.horizontal, 16).padding(.bottom, 13)
    }.padding(.top, 7).frame(width: libraryWidth).background(look.rail)
  }
  var toolbar: some View {
    HStack(spacing: 12) {
      Button {
        if m.mode == .topics {
          m.mode = .write
          m.sidebar = true
        } else {
          m.sidebar.toggle()
        }
      } label: {
        Image(systemName: "sidebar.left")
      }.buttonStyle(.plain).help("Toggle library  ⌘B").keyboardShortcut(
        "b", modifiers: .command)
      Button {
        m.creating = true
      } label: {
        Image(systemName: "square.and.pencil")
      }.buttonStyle(.plain).help("New post  ⌘N")
      ForEach(Mode.primary, id: \.self) { mode in
        Button {
          m.navigate(mode)
        } label: {
          Text(mode.rawValue).font(.system(size: 13, weight: m.mode == mode ? .semibold : .regular))
            .foregroundStyle(m.mode == mode ? look.text : muted)
            .frame(height: 51).padding(.horizontal, 3).contentShape(Rectangle())
            .overlay(alignment: .bottom) {
              if m.mode == mode { Rectangle().fill(look.accent).frame(height: 2) }
            }
        }.buttonStyle(.plain).help(
          mode == .split
            ? "Split  ⌘] · Build and preview the site alongside your draft."
            : "Write  ⌘[")
      }
      Button {
        more.toggle()
      } label: {
        HStack(spacing: 5) {
          if !m.mode.writing { Text(m.mode.rawValue).font(.system(size: 13, weight: .medium)) }
          Image(systemName: "ellipsis.circle").font(.system(size: 15))
        }.frame(height: 32).padding(.horizontal, 3).foregroundStyle(
          m.mode.writing ? muted : look.accent
        ).contentShape(Rectangle())
      }.buttonStyle(.plain).accessibilityLabel("More views").help("More views").popover(
        isPresented: $more, arrowEdge: .bottom
      ) {
        MoreViews(current: m.mode, look: look, choose: { next in
          more = false
          m.navigate(next)
        }, artwork: {
          more = false
          m.perform(.hero)
        })
      }
      Spacer()
      Button {
        if m.mode == .topics {
          m.mode = .write
          m.assistant = false
        }
        m.ask()
      } label: {
        HStack(spacing: 5) {
          Image(systemName: "bubble.left")
          Text("Chat")
        }
      }.buttonStyle(.plain).foregroundStyle(
        m.assistant ? look.accent : look.text
      ).help("Toggle chat")
      Button("⌘K") { m.commandK() }.buttonStyle(.plain).font(.system(size: 12, weight: .medium))
        .padding(.horizontal, 6).padding(.vertical, 3).background(
          look.selection, in: RoundedRectangle(cornerRadius: 5)
        ).keyboardShortcut("k").help("Commands or quote selection")
      Button {
        m.openStudio()
      } label: {
        Image(systemName: "waveform")
      }.buttonStyle(.plain).help("Voice studio · ⇧⌘V").keyboardShortcut(
        "v", modifiers: [.command, .shift])
      Button {
        m.showHistory()
      } label: {
        Image(systemName: "clock.arrow.circlepath")
      }.buttonStyle(.plain).help("Revision history and voice").keyboardShortcut(
        "h", modifiers: [.command, .shift])
      Button { m.perform(.polish) } label: {
        ViewThatFits(in: .horizontal) {
          Text("Review & Polish").fixedSize()
          Image(systemName: "wand.and.stars")
        }.font(.system(size: 12, weight: .medium))
      }.buttonStyle(.plain).foregroundStyle(look.accent)
        .help("Review & Polish").accessibilityLabel("Review & Polish").disabled(m.selected == nil)
      Button {
        if m.save(true) { m.confirm = true }
      } label: {
        Label("Push", systemImage: "arrow.up").font(
          .system(size: 12, weight: .medium)
        ).padding(.horizontal, 12).padding(.vertical, 7).foregroundStyle(.white).background(
          look == .midnight ? .indigo : ink, in: RoundedRectangle(cornerRadius: 6))
      }.buttonStyle(.plain).disabled(!m.changed && m.dirty.isEmpty)
    }.padding(.horizontal, 22).frame(height: 51)
  }
  @ViewBuilder var content: some View {
    let p = m.post
    switch m.mode {
    case .topics: Topics(m: m, look: look)
    case .preview:
      WebsitePreview(site: m.site, post: p, look: look, model: m).id(m.session)
    case .changes:
      VStack(alignment: .leading, spacing: 14) {
        Text(p.path).font(.headline).textSelection(.enabled)
        if m.conflict {
          Text(
            "GitHub changed since your draft began. Review all differences below. Keeping your draft replaces the GitHub version on a new branch."
          ).foregroundStyle(.red)
        }
        DiffView(before: m.selected?.text ?? "", after: m.draft.text)
        HStack {
          Button(m.selected?.localOnly == true ? "Delete local draft" : "Restore GitHub version") {
            m.discard = true
          }.disabled(!m.changed)
          if m.conflict {
            Button("Keep my draft over these changes") { m.replace(with: m.draft.text) }
          }
        }
      }.padding(24)
    case .source, .write, .split:
      let source = m.mode == .source
      HSplitView {
        VStack(alignment: .leading, spacing: 0) {
          if !source {
            Text(p.title).font(
              m.assistant || m.mode == .split ? .system(size: 23, weight: .semibold) : look.headline
            )
            .tracking(look == .studio ? -0.9 : -0.45)
            .lineSpacing(2).padding(.horizontal, 9).padding(.top, look == .paper ? 48 : 34)
            .textSelection(.enabled)
            if let subheading = Subheading(p, site: m.site) {
              TextField("Subheading", text: Binding(
                get: { subheading.text }, set: { m.editSubheading($0) }), axis: .vertical)
                .id(m.session)
                .textFieldStyle(.plain).font(.system(size: 16)).lineSpacing(3)
                .lineLimit(1...5).foregroundStyle(look.subtle)
                .padding(.horizontal, 9).padding(.top, 10)
                .accessibilityLabel("Subheading")
            }
          }
          Manuscript(
            text: Binding(
              get: { source ? m.draft.text : String(m.draft.text.dropFirst(m.prefix.count)) },
              set: { m.edit((source ? "" : m.prefix) + $0) }), source: source,
            model: m, look: look, highlight: m.highlights, style: m.highlightStyle, stats: m.stats, analyzed: m.analyzed
          )
          .id(m.site.slug + p.path + (source ? "source" : "write"))
        }.frame(maxWidth: source ? .infinity : look == .paper ? 666 : look == .studio ? 700 : 780)
          .padding(.horizontal, m.assistant || m.mode == .split ? 18 : 32).frame(
            minWidth: 280, maxWidth: .infinity)
        if m.mode == .split {
          WebsitePreview(site: m.site, post: p, look: look, model: m, live: true).id(
            m.session
          ).frame(minWidth: 280, maxWidth: .infinity)
        }
      }
    }
  }
  func markKey(_ labels: Bool) -> some View {
    HStack(spacing: 12) {
      ForEach(Mark.allCases.filter(m.highlightStyle.shows), id: \.self) { mark in
        let count = m.stats.marks[mark]?.count ?? 0
        Button {
          guard let view = m.editor, view.string == m.analyzed, let matches = m.stats.marks[mark],
            let first = matches.first
          else { return }
          let next = matches.first { $0.location >= NSMaxRange(view.selectedRange()) } ?? first
          view.window?.makeFirstResponder(view)
          view.setSelectedRange(next)
          view.scrollRangeToVisible(next)
          view.showFindIndicator(for: next)
        } label: {
          HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: m.highlightStyle.color(mark))).frame(
              width: 10, height: 10)
            if labels { Text(["Long", "Passive", "Adverb", "Filler"][mark.rawValue]) }
            Text(String(count)).monospacedDigit().foregroundStyle(look.text)
          }.fixedSize().contentShape(Rectangle())
        }.buttonStyle(.plain).disabled(count == 0).help("Jump to next " + mark.name.lowercased())
      }
    }.fixedSize()
  }
  var footer: some View {
    HStack(spacing: 15) {
      Menu {
        ForEach(Look.allCases, id: \.self) { style in
          Button {
            look = style
          } label: {
            if look == style {
              Label(style.rawValue, systemImage: "checkmark")
            } else {
              Text(style.rawValue)
            }
          }
        }
      } label: {
        Label(look.rawValue, systemImage: "textformat")
      }
      .menuStyle(.borderlessButton).fixedSize().help("Writing style")
      Divider().frame(height: 14)
      if m.mode.writing {
        Button {
          m.perform(.highlights)
        } label: {
          Label("Highlights", systemImage: "highlighter")
        }.buttonStyle(.plain).foregroundStyle(m.highlights && Mark.allCases.contains(where: m.highlightStyle.shows) ? look.accent : muted)
        .contextMenu { Button("Customize highlights…") { m.perform(.highlightSettings) } }
        if m.highlights {
          ViewThatFits(in: .horizontal) {
            markKey(true)
            markKey(false)
          }
        }
      }
      Spacer()
      Text("\(m.stats.words) words   ·   \(max(1,(m.stats.words+219)/220)) min")
      Divider().frame(height: 14)
      if m.busy { ProgressView().controlSize(.small) }
      Text(m.busy ? "Working with Git…" : m.status)
    }.font(.system(size: 12)).foregroundStyle(muted).padding(.horizontal, 20).frame(height: 42)
  }
  var body: some View {
    HStack(spacing: 0) {
      if m.sidebar && m.mode != .topics {
        sidebar
        LibraryDivider(width: $libraryWidth, look: look)
      }
      VStack(spacing: 0) {
        toolbar.disabled(m.selected == nil)
        Divider()
        if m.selected != nil {
          HStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if m.assistant && m.mode != .topics {
              Divider()
              AssistantPanel(m: m, chat: m.chat, look: look).id(m.site.name + m.post.path).frame(
                width: 348)
            }
          }
        } else {
          Spacer()
          if !m.busy { Button("Connect GitHub repository…") { m.setup() }.controlSize(.large) }
          Spacer()
        }
        if m.mode != .topics {
          Divider()
          footer
        }
      }
    }.disabled(m.busy).foregroundStyle(look.text).background(look.canvas).tint(look.accent)
      .preferredColorScheme(look == .midnight ? .dark : .light)
      .frame(minWidth: 1000, minHeight: 620)

      .onChange(of: m.assistant) { if m.assistant { m.sidebar = false } }
      .sheet(
        isPresented: $m.creating,
        onDismiss: {
          guard m.selected?.localOnly == true else { return }
          if m.assistant {
            m.chat.focus = UUID()
          } else if let editor = m.editor {
            editor.window?.makeFirstResponder(editor)
          }
        }
      ) { NewPost(m: m, look: look) }
      .sheet(
        isPresented: $m.palette,
        onDismiss: {
          if let action = m.pendingCommand {
            m.pendingCommand = nil
            m.perform(action)
          }
        }
      ) {
        CommandPalette(look: look) { action in
          m.pendingCommand = action
          m.palette = false
        }
      }
      .sheet(isPresented: $m.studio) { VoiceStudio(m: m) }
      .sheet(isPresented: $m.onboarding) { Onboarding(m: m) }
      .sheet(isPresented: $m.showSettings) { WritingSettings(m: m, tab: m.settingsTab) }
      .sheet(item: $m.localReview) { kind in LocalReviewSheet(m: m, kind: kind) }
      .sheet(item: $m.artworkPanel) { kind in ArtworkPanel(m: m, initial: kind) }
      .sheet(isPresented: $m.showingHistory) { History(m: m) }
      .sheet(isPresented: $m.polishing) { PolishSheet(m: m, look: look) }
      .sheet(isPresented: $m.confirm) { PushSheet(m: m, look: look) }
      .alert(
        m.selected?.localOnly == true ? "Delete this local draft?" : "Restore the repository copy?",
        isPresented: $m.discard
      ) {
        Button(m.selected?.localOnly == true ? "Delete" : "Restore", role: .destructive) {
          m.restoreOrDelete()
        }
        Button("Cancel", role: .cancel) {}
      }
      .alert("Fold", isPresented: Binding(get: { m.error != nil }, set: { _ in m.error = nil })) {
        Button("OK") { m.error = nil }
      } message: {
        Text(m.error ?? "")
      }
  }
}

struct History: View {
  @ObservedObject var m: Model
  @State var learn = false
  var body: some View {
    let list = m.history.filter { $0.site == m.site.name && $0.path == m.post.path }
    VStack(alignment: .leading, spacing: 16) {
      HStack {
        Text("Revision history").font(.title2.bold())
        Spacer()
        Button("Learn from edits…") { learn = true }.sheet(isPresented: $learn) { Learning(m: m) }
        Button("Open Voice.md") {
          NSWorkspace.shared.open(library.appendingPathComponent("Voice.md"))
        }.disabled(m.history.isEmpty)
        Button("Done") { m.showingHistory = false }.keyboardShortcut(.cancelAction)
      }
      Text(
        "Press ⌘S to capture an edit. Fold collects your wording changes across all sites and counts repeated substitutions."
      ).foregroundStyle(.secondary)
      ScrollView {
        if list.isEmpty { Text("No revisions for this post yet.").padding() }
        LazyVStack(alignment: .leading, spacing: 14) {
          ForEach(list.indices, id: \.self) { i in
            let r = list[i]
            HStack {
              Text(r.author ?? "You").bold()
              Text(r.time.formatted())
              Spacer()
              Button("Restore before") {
                m.replace(with: r.before)
                m.showingHistory = false
              }
            }
            DiffView(before: r.before, after: r.after).frame(height: 140)
            Divider()
          }
        }
      }
    }.padding(24).frame(width: 710, height: 520)
  }
}

@main struct Fold: App {
  @StateObject var model = Model()
  init() {
    if let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
  }
  var body: some Scene {
    Window("Fold", id: "folio") {
      Desk(m: model).onAppear { model.start() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
          model.checkForMerges()
        }
        .task {
          while !Task.isCancelled {
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            if NSApp.isActive { model.checkForMerges() }
          }
        }
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in model.save(true) }
        .onDisappear { model.save(true) }
    }.defaultSize(width: 1220, height: 830).commands {
      SiteCommands(m: model)
      CommandGroup(replacing: .newItem) {
        Button("New Post…") { model.creating = true }.keyboardShortcut("n").disabled(
          model.site == .empty || model.busy || model.creating || model.onboarding
            || model.showSettings)
        Button("Add New Website…") { model.setup() }.keyboardShortcut(
          "o", modifiers: [.command, .shift]
        ).disabled(model.busy || model.onboarding || model.showSettings)
      }
      CommandGroup(after: .toolbar) {
        Button("Write") { model.navigate(.write) }.keyboardShortcut("[")
          .disabled(model.selected == nil || !model.canSwitchSite)
        Button("Split") { model.navigate(.split) }.keyboardShortcut("]")
          .disabled(model.selected == nil || !model.canSwitchSite)
      }
      CommandGroup(replacing: .appSettings) {
        Button("Writing Settings…") {
          model.settingsTab = .highlights
          model.showSettings = true
        }.keyboardShortcut(
          ",", modifiers: .command)
      }
      CommandGroup(replacing: .saveItem) {
        Button("Refresh from GitHub") { model.load(model.site, refresh: true) }
          .keyboardShortcut("r").disabled(model.site == .empty || !model.canSwitchSite)
        Button("Build Voice Profile…") { model.setup(profile: true) }
          .disabled(model.posts.isEmpty || !model.canSwitchSite)
        Button("Save Revision") { model.save(true) }.keyboardShortcut("s")
      }
    }
  }
}
