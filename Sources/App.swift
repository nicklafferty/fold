import CoreText
import SwiftUI

let ink = Color(white: 0.098)
let paper = Color(white: 0.98)
let muted = Color(white: 0.39)

// HSplitView gives a newly inserted pane its minimum width. Center the
// native divider once per opening, leaving subsequent drags to AppKit.
struct CenterPreviewDivider: NSViewRepresentable {
  final class Anchor: NSView {
    private var centered = false

    override func viewDidMoveToWindow() {
      super.viewDidMoveToWindow()
      guard window != nil, !centered else { return }
      DispatchQueue.main.async { [weak self] in
        guard let self, self.window != nil, !self.centered else { return }
        var parent = self.superview
        while let view = parent {
          if let split = view as? NSSplitView, split.isVertical, split.arrangedSubviews.count == 2 {
            split.layoutSubtreeIfNeeded()
            self.centered = true
            split.setPosition((split.bounds.width - split.dividerThickness) / 2, ofDividerAt: 0)
            return
          }
          parent = view.superview
        }
      }
    }
  }
  func makeNSView(context: Context) -> Anchor { Anchor() }
  func updateNSView(_ view: Anchor, context: Context) {}
}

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
  var update: String? = nil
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
        }.buttonStyle(.plain).actionPointer().onHover { hovered = $0 ? mode : nil }
      }
      if let update {
        Divider()
        Button { FoldUpdates.showRelease(update) } label: {
          Label("Fold \(update)", systemImage: "arrow.down.circle")
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).frame(height: 33).contentShape(Rectangle())
        }.buttonStyle(.plain).actionPointer().foregroundStyle(look.accent)
          .help("View release notes and download Fold \(update)")
      }
      if let artwork {
        Divider()
        Button(action: artwork) {
          Label("Post images", systemImage: "photo").frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 10).frame(height: 33).contentShape(Rectangle())
        }.buttonStyle(.plain).actionPointer()
      }
    }.padding(7).frame(width: 184).background(look.rail).foregroundStyle(look.text)
  }
}
private struct SaveLabel: View {
  let status: Model.SaveStatus
  var body: some View { Text(status.text) }
}

struct Desk: View {
  @State private var more = false
  @ObservedObject var m: Model
  var update: String? = nil
  var installing = false
  var ready = false
  var install: () -> Void = {}
  var restart: () -> Void = {}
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
            .overlay(alignment: .topTrailing) {
              if update != nil {
                Circle().fill(look.accent).frame(width: 8, height: 8)
                  .background(Circle().fill(look.rail).padding(-1.5)).offset(x: 3, y: -2)
              }
            }
          Text(m.allSites ? "All sites" : m.displayName(m.site)).lineLimit(1).truncationMode(.middle).font(
            .custom("InterVariable", size: 14).weight(.semibold))
          Spacer()
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)).foregroundStyle(
            muted)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).actionPointer()
      .accessibilityValue(update == nil ? "" : ready ? "Update ready" : installing ? "Downloading update" : "Update available")
      .popover(isPresented: $choosingSite, arrowEdge: .bottom) {
        VStack(alignment: .leading, spacing: 6) {
          SiteChoices(m: m) { target in
            choosingSite = false
            m.switchLibrary(to: target)
          }
          Divider()
          Button {
            choosingSite = false
            m.perform(.maintenance)
          } label: {
            Label("Site maintenance", systemImage: "heart.text.square")
              .frame(maxWidth: .infinity, alignment: .leading).padding(7).contentShape(Rectangle())
          }.buttonStyle(.plain).actionPointer().disabled(!m.canSwitchSite || m.posts.isEmpty)
          .help("Check " + m.displayName(m.site))
          Button {
            choosingSite = false
            m.setup()
          } label: {
            Label("Add new website", systemImage: "plus")
              .frame(maxWidth: .infinity, alignment: .leading).padding(7).contentShape(Rectangle())
          }.buttonStyle(.plain).actionPointer().foregroundStyle(look.accent)
          if let update {
            Divider()
            if ready {
              VStack(alignment: .leading, spacing: 10) {
                Text("Fold \(update) is ready").fontWeight(.semibold)
                Text("Fold will save your draft and restart.").foregroundStyle(look.subtle)
                  .fixedSize(horizontal: false, vertical: true)
                HStack {
                  Spacer()
                  Button("Later") { choosingSite = false }.buttonStyle(.foldSecondary)
                  Button("Restart Now") {
                    choosingSite = false
                    restart()
                  }.buttonStyle(.foldPrimary)
                }
              }.padding(7)
            } else {
              Button(action: install) {
                HStack {
                  Label(installing ? "Downloading…" : "Update Available", systemImage: "arrow.down.circle")
                  Spacer()
                  Text(update).foregroundStyle(look.subtle)
                }.padding(7).contentShape(Rectangle())
              }.buttonStyle(.plain).actionPointer().foregroundStyle(look.accent).disabled(installing)
            }
          }
        }.frame(width: 298).padding(10)
      }
      .onChange(of: m.site) { choosingSite = false }
      .onChange(of: m.allSites) { choosingSite = false }
      .padding(.horizontal, 19).frame(height: 44)
      LibraryList(m: m, look: look).equatable()
      Divider()
      HStack {
        Image(systemName: m.site.offline ? "internaldrive" : "arrow.triangle.branch")
        if m.allSites { Text(m.displayName(m.site)).lineLimit(1).truncationMode(.middle) }
        Text(m.site.branch).lineLimit(1)
        Spacer()
        if !m.allSites && m.query.isEmpty {
          Text("\(m.posts.count { !m.blogs || m.site.isArticle($0.path) || m.dirty.contains($0.path) }) files")
        }
        if !m.site.offline { Button {
          m.load(m.site, refresh: true)
        } label: {
          ViewThatFits(in: .horizontal) {
            Label("Refresh", systemImage: "arrow.clockwise").fixedSize()
            Image(systemName: "arrow.clockwise").accessibilityLabel("Refresh from GitHub")
          }
        }.buttonStyle(.plain).actionPointer().help("Refresh from GitHub  ⌘R") }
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
      }.toolbarHint("Toggle library", .library, align: .leading).keyboardShortcut(
        "b", modifiers: .command)
      Button {
        m.creating = true
      } label: {
        Image(systemName: "square.and.pencil")
      }.toolbarHint("New post", .newPost)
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
        }.toolbarHint(mode == .split ? "Split preview" : "Write", mode == .split ? .split : .write)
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
      }.accessibilityLabel("More views")
        .toolbarHint("More views").popover(
        isPresented: $more, arrowEdge: .bottom
      ) {
        MoreViews(current: m.mode, look: look, choose: { next in
          more = false
          m.navigate(next)
        }, artwork: {
          more = false
          m.perform(.hero)
        }, update: update)
      }
      if m.selected != nil && m.mode != .topics {
        PostTitle(post: m.post, site: m.site, color: muted)
          .frame(minWidth: 0, maxWidth: .infinity).layoutPriority(-1)
      } else { Spacer() }
      Button {
        if m.mode == .topics {
          m.mode = .write
          m.assistant = false
        }
        m.ask()
      } label: {
        Image(systemName: m.assistant ? "bubble.left.fill" : "bubble.left")
          .frame(width: 24, height: 30).contentShape(Rectangle())
      }.foregroundStyle(m.assistant ? look.accent : look.text)
        .accessibilityLabel("Chat").toolbarHint("Toggle chat or quote selection")
      Button { m.showHistory() } label: {
        Image(systemName: "clock.arrow.circlepath")
          .frame(width: 24, height: 30).contentShape(Rectangle())
      }.accessibilityLabel("Revision history")
        .toolbarHint("Revision history", .history).keyboardShortcut("h", modifiers: [.command, .shift])
      Button { m.perform(.distribute) } label: {
        Image(systemName: "paperplane").frame(width: 24, height: 30).contentShape(Rectangle())
      }.accessibilityLabel("Social posts").toolbarHint("Plan social posts for X and LinkedIn")
        .disabled(m.selected == nil || m.busy)
      Button("Review") { m.perform(.polish) }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(look.accent).toolbarHint("Review & Polish").disabled(m.selected == nil)
      if !m.site.offline {
      let count = m.changeCount(m.site)
      Button {
        m.perform(.push)
      } label: {
        HStack(spacing: 6) {
          Label("Push", systemImage: "arrow.up")
          if count > 0 {
            Text(String(count)).font(.system(size: 11, weight: .bold)).monospacedDigit()
              .padding(.horizontal, 4).frame(minWidth: 17, minHeight: 17)
              .background(.white.opacity(0.22), in: Capsule())
          }
        }.font(.system(size: 12, weight: .medium)).fixedSize()
          .padding(.leading, 12).padding(.trailing, count > 0 ? 7 : 12).frame(height: 29)
          .foregroundStyle(.white).background(
          look == .midnight ? .indigo : ink, in: RoundedRectangle(cornerRadius: 6))
      }.accessibilityLabel("Push to GitHub")
        .accessibilityValue(count == 1 ? "1 unpushed post" : "\(count) unpushed posts")
        .toolbarHint("Push to GitHub", .push, align: .trailing).disabled(!m.changed && m.dirty.isEmpty)
      }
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
        DraftComparison(before: m.selected?.text ?? "", after: m.draft.text, look: look,
          beforeLabel: m.site.offline || m.selected?.localOnly == true ? "Original" : "GitHub")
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
              get: { source ? m.draft.text : m.post.body },
              set: { m.edit((source ? "" : m.prefix) + $0, typing:true) }), source: source,
            model: m, chat: m.chat, look: look, highlight: m.highlights, style: m.highlightStyle, stats: m.stats, analyzed: m.analyzed
          )
          .id(source)
        }.frame(maxWidth: source ? .infinity : look == .paper ? 666 : look == .studio ? 700 : 780)
          .padding(.horizontal, m.assistant || m.mode == .split ? 18 : 32).frame(
            minWidth: 280, maxWidth: .infinity)
        if m.mode == .split {
          WebsitePreview(site: m.site, post: p, look: look, model: m, live: true).id(
            m.session
          ).frame(minWidth: 280, maxWidth: .infinity)
            .background(CenterPreviewDivider())
        }
      }
    }
  }
  func markKey(_ labels: Bool, countColor: Color? = nil) -> some View {
    HStack(spacing: 12) {
      ForEach(Mark.allCases.filter { m.highlightStyle.shows($0) && ($0 != .tells || !m.stats.tells.isEmpty) }, id: \.self) { mark in
        let count = m.stats.marks[mark]?.count ?? 0
        Button {
          guard let view = m.editor as? WritingView, view.string == m.analyzed, let matches = m.stats.marks[mark],
            let first = matches.first
          else { return }
          let next = matches.first { $0.location >= NSMaxRange(view.selectedRange()) } ?? first
          view.focusMark(next, mark: mark, style: m.highlightStyle)
        } label: {
          HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(Color(nsColor: m.highlightStyle.color(mark))).frame(
              width: 10, height: 10)
            if labels { Text(["Long", "Passive", "Adverb", "Filler", "AI tells"][mark.rawValue]) }
            Text(String(count)).monospacedDigit().foregroundStyle(countColor ?? look.text)
          }.fixedSize().contentShape(Rectangle())
        }.buttonStyle(.plain).actionPointer().disabled(count == 0).help("Jump to next " + mark.name.lowercased())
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
          Label("Highlights", systemImage: "highlighter").fixedSize()
        }.buttonStyle(.plain).actionPointer().help("Toggle writing highlights").foregroundStyle(m.highlights && Mark.allCases.contains(where: m.highlightStyle.shows) ? look.accent : muted)
        .contextMenu { Button("Remove AI tells…") { m.perform(.cleanup) }; Button("Customize highlights…") { m.perform(.highlightSettings) } }
        if m.highlights {
          ViewThatFits(in: .horizontal) {
            markKey(true)
            markKey(false)
            Color.clear.frame(width: 0, height: 0)
          }
          if m.highlightStyle.shows(.tells) && !m.stats.tells.isEmpty {
            Button { m.perform(.cleanup) } label: {
              ViewThatFits(in: .horizontal) {
                Label("Remove AI tells", systemImage: "eraser").fixedSize()
                Image(systemName: "eraser")
              }
            }.buttonStyle(.plain).actionPointer().foregroundStyle(look.accent)
              .accessibilityLabel("Remove AI tells").help("Preview changes to this post").disabled(m.busy)
          }
        }
      }
      ViewThatFits(in: .horizontal) {
        Text("\(m.stats.words) words   ·   \(max(1,(m.stats.words+219)/220)) min").fixedSize()
        Text("\(m.stats.words) words").fixedSize()
      }
      Divider().frame(height: 14)
      if m.busy { ProgressView().controlSize(.small) }
      if m.busy { Text("Working with Git…") } else { SaveLabel(status: m.saveStatus) }
    }.font(.system(size: 12)).foregroundStyle(muted).padding(.horizontal, 20).frame(height: 42)
  }
  var body: some View {
    HStack(spacing: 0) {
      if m.sidebar && m.mode != .topics {
        sidebar
        LibraryDivider(width: $libraryWidth, look: look)
      }
      VStack(spacing: 0) {
        toolbar.disabled(m.selected == nil).zIndex(1)
        Divider()
        if m.selected != nil {
          if m.tabPaths.count > 1 {
            EditorTabs(m: m, look: look).disabled(m.busy)
            Divider()
          }
          if m.firstPostTip {
            HStack(spacing: 12) {
              Button("⌘K") { m.commandK() }.buttonStyle(.foldPrimary)
              Text("Press ⌘K to find a post, or select text first to ask for an edit.")
              Spacer()
              Button { m.firstPostTip = false } label: { Image(systemName: "xmark") }
                .buttonStyle(.plain).accessibilityLabel("Dismiss shortcut tip")
            }.padding(.horizontal, 18).padding(.vertical, 10)
              .foregroundStyle(look.text).background(look.selection)
          }
          HStack(spacing: 0) {
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
              .modifier(EvalLayer(model:m,chat:m.chat,look:look))
            if m.assistant && m.mode != .topics {
              Divider()
              AssistantPanel(m: m, chat: m.chat, look: look).id(m.site.name + m.post.path).frame(
                width: 348)
            }
          }
        } else {
          Spacer()
          if !m.busy && m.site.offline { Button("New draft") { m.creating = true }.buttonStyle(.foldPrimary) }
          if !m.busy { Button("Connect GitHub repository…") { m.setup() }.controlSize(.large) }
          Spacer()
        }
        if m.mode != .topics {
          Divider()
          footer
        }
      }
    }.disabled(m.busy || m.palette).accessibilityHidden(m.palette)
      .foregroundStyle(look.text).background(look.canvas).tint(look.accent)
      .overlay(alignment: .top) {
        if m.palette {
          Color.black.opacity(0.18).ignoresSafeArea().onTapGesture { m.palette = false }
          CommandPalette(look: look, model: m) { action in
            m.pendingCommand = action
            m.palette = false
          }
          .clipShape(RoundedRectangle(cornerRadius: 16))
          .overlay(RoundedRectangle(cornerRadius: 16).stroke(look.subtle.opacity(0.3)))
          .shadow(color: .black.opacity(0.24), radius: 24, y: 10)
          .padding(.top, 56)
        }
      }
      .onChange(of: m.palette) { _, visible in
        guard !visible else { return }
        if m.pendingEmbed != nil { m.insertPendingEmbed() }
        else if let article = m.pendingArticle {
          m.pendingArticle = nil
          m.jump(to: article.hit, inNewTab: article.newTab)
        } else if let action = m.pendingCommand {
          m.pendingCommand = nil
          m.perform(action)
        } else if let editor = m.editor { editor.window?.makeFirstResponder(editor) }
      }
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
      .sheet(item: $m.maintenance) { _ in MaintenanceView(m:m,look:look) }
      .sheet(item: $m.clickedEmbed) { item in EmbedViewer(items: [item], initial: item) }
      .sheet(isPresented: $m.onboarding) { Onboarding(m: m) }
      .sheet(isPresented: $m.showSettings) { WritingSettings(m: m, tab: m.settingsTab) }
      .sheet(item: $m.localReview) { kind in LocalReviewSheet(m: m, kind: kind) }
      .sheet(item: $m.artworkPanel) { kind in ArtworkPanel(m: m, initial: kind) }
      .sheet(isPresented: $m.showingHistory) { History(m: m) }
      .sheet(isPresented: $m.showingSocial, onDismiss: {
        if let action = m.afterSocial {
          m.afterSocial = nil
          m.perform(action)
        }
      }) { SocialSheet(m: m, look: look) }
      .sheet(isPresented: $m.showingLearnedPhrases) {
        LearnedHistory(model: m, look: look, style: $m.highlightStyle)
      }
      .sheet(item: $m.voiceSession) { PersonalVoice(model: m, look: look, session: $0) }
      .sheet(item: $m.cleanup) { VoiceCleanupSheet(m: m, look: look, plan: $0) }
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

@main struct Fold: App {
  @State private var access = FoldLicense.access()
  @State private var showingLicense = false
  private var unlocked: Bool { access.unlocked }
  @StateObject var model = Model()
  @State private var update: String?
  @State private var downloadProgress: Progress?
  @State private var verifying = false
  @State private var updateIssue: String?
  private var installing: Bool { downloadProgress != nil }

  @State private var staged: (version: String, folder: URL)?

  private func install() {
    guard !installing, staged == nil, let update,
      let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    else { return }
    let app = Bundle.main.bundleURL
    let progress = Progress(totalUnitCount: -1)
    updateIssue = nil
    downloadProgress = progress
    Task { @MainActor in
      defer { downloadProgress = nil; verifying = false }
      do {
        let folder = try await FoldInstaller.prepare(app: app, installed: installed,
          version: update, progress: progress) { verifying = true }
        staged = (update, folder)
      } catch {
        if model.showingUpdateCheck { updateIssue = error.localizedDescription }
        else { model.error = error.localizedDescription + " You can also download Fold from More views." }
      }
    }
  }

  private func restart() {
    guard let staged, !installing,
      let installed = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String
    else { return }
    guard !FoldInstaller.restartBlocked else {
      model.error = "Close the open dialog and try restarting again. Your update is still ready."
      return
    }
    guard model.canRestartForUpdate else {
      model.error = "Finish your current task and send or clear any unsent chat messages before restarting. The update is ready when you are."
      return
    }
    guard model.save(true) else { return }
    do {
      _ = try FoldInstaller.process(FoldInstaller.restart,
        [staged.folder.path, Bundle.main.bundleURL.path, String(ProcessInfo.processInfo.processIdentifier), installed])
      self.staged = nil
      NSApp.terminate(nil)
    } catch {
      model.error = error.localizedDescription
    }
  }
  @AppStorage("folioLook") private var iconTheme = Look.midnight
  init() {
    if let url = Bundle.main.url(forResource: "InterVariable", withExtension: "ttf") {
      CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
    }
  }
  var body: some Scene {
    Window("Fold", id: "folio") {
      Group {
      if !unlocked {
        ActivateFold(look: iconTheme, access: access) { access = $0 }
      } else {
      Desk(m: model, update: staged?.version ?? update, installing: installing, ready: staged != nil,
        install: install, restart: restart).buttonStyle(.foldSecondary).onAppear { model.start() }
        .sheet(isPresented: $showingLicense) {
          ActivateFold(look: iconTheme, access: access) { access = $0; showingLicense = false }
            .frame(width: 510, height: 500)
        }
        .modifier(UpdateSheet(presented: $model.showingUpdateCheck, look: iconTheme,
          available: $update, staged: staged?.version, progress: downloadProgress,
          verifying: verifying, issue: updateIssue, install: install, restart: restart))
        .onChange(of: model.showingUpdateCheck) {
          if !model.showingUpdateCheck { updateIssue = nil }
        }
        .task(priority: .background) {
          #if !FOLD_PREVIEW
          guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String else { return }
          let releases = FoldUpdates(installed: version, defaults: .standard)
          update = releases.available
          do { try await Task.sleep(for: .seconds(5)) } catch { return }
          while !Task.isCancelled {
            await releases.refresh()
            update = releases.available
            do { try await Task.sleep(for: .seconds(releases.delay())) } catch { return }
          }
          #endif
        }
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
        ) { _ in
          if let staged { try? FileManager.default.removeItem(at: staged.folder) }
          model.save(true)
          model.voiceWriter.flush()
        }
        .onDisappear { model.save(true) }
      }
      }.foldControls(iconTheme)
    }.defaultSize(width: 1220, height: 830)
    .onChange(of: iconTheme, initial: true) { _, theme in
      (FoldIcon(rawValue: theme.rawValue) ?? .midnight).applyToDock()
    }
    .commands {
      if unlocked { SiteCommands(m: model) }
      CommandGroup(after: .appInfo) {
        if unlocked {
          Button("Check for Updates…") { model.perform(.checkUpdates) }
            .disabled(model.showingUpdateCheck || model.showSettings || model.onboarding)
        }
        if case .trial(let end) = access {
          Button("Activate Fold… (Trial ends " + end.formatted(date: .abbreviated, time: .omitted) + ")") {
            showingLicense = true
          }
        }
        if let staged {
          Button("Restart to Install Fold \(staged.version)…") { model.showingUpdateCheck = true }
            .disabled(model.showingUpdateCheck || model.showSettings || model.onboarding)
        } else if let update {
          Button(installing ? "Downloading Fold…" : "Download Fold \(update)", action: install).disabled(installing)
        }
      }
      CommandGroup(replacing: .newItem) {
        Button("Open Post in New Tab…") { model.commandT() }.keyboardShortcut("t")
          .disabled(model.selected == nil || !model.canSwitchSite)
        Button("New Post…") { model.creating = true }.keyboardShortcut("n").disabled(
          model.site == .empty || model.busy || model.creating || model.onboarding
            || model.showSettings)
        Button("Add New Website…") { model.setup() }.keyboardShortcut(
          "o", modifiers: [.command, .shift]
        ).disabled(!unlocked || model.busy || model.onboarding || model.showSettings)
      }
      CommandGroup(after: .toolbar) {
        Button("Site maintenance…") { model.perform(.maintenance) }.disabled(!model.canSwitchSite || model.posts.isEmpty)
        Button("Find across site…") { if model.save(true) { model.maintenance = .search } }
          .keyboardShortcut("f",modifiers:[.command,.shift]).disabled(!model.canSwitchSite || model.posts.isEmpty)
        Button("Commands or Quote Selection") { model.commandK() }.keyboardShortcut("k")
          .disabled(model.selected == nil || (!model.canSwitchSite && !model.palette))
        Divider()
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
          ",", modifiers: .command).disabled(!unlocked)
      }
      CommandGroup(replacing: .printItem) {
        Button("Push to GitHub…") { model.perform(.push) }
          .keyboardShortcut("p")
          .disabled(model.site.offline || !model.canSwitchSite || (!model.changed && model.dirty.isEmpty))
      }
      CommandGroup(replacing: .saveItem) {
        Button("Refresh from GitHub") { model.load(model.site, refresh: true) }
          .keyboardShortcut("r").disabled(model.site.offline || model.site == .empty || !model.canSwitchSite)
        Button("Your Voice Profile…") { model.perform(.personalVoice) }
          .disabled(model.selected == nil || !model.canSwitchSite)
        Button("Save Revision") { model.save(true) }.disabled(!unlocked).keyboardShortcut("s")
      }
    }
  }
}
