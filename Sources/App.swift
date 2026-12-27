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
  var sidebar: some View {
    VStack(spacing: 12) {
      Button {
        choosingSite.toggle()
      } label: {
        HStack(spacing: 10) {
          Bookplate(color: look.accent)
          Text(m.site.name).lineLimit(1).truncationMode(.middle).font(
            .custom("InterVariable", size: 14).weight(.semibold))
          Spacer()
          Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)).foregroundStyle(
            muted)
        }.contentShape(Rectangle())
      }.buttonStyle(.plain).popover(isPresented: $choosingSite) {
        VStack(alignment: .leading, spacing: 6) {
          ForEach(m.sites, id: \.self) { site in
            Button {
              choosingSite = false
              m.load(site)
            } label: {
              HStack {
                Text(site.name)
                Spacer()
                if m.site == site { Image(systemName: "checkmark") }
              }.padding(7).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
          Divider()
          Button("Connect repository…") {
            choosingSite = false
            m.setup()
          }
          if !m.posts.isEmpty {
            Button("Voice studio…") {
              choosingSite = false
              m.openStudio()
            }
            Button("Build voice profile…") {
              choosingSite = false
              m.setup(profile: true)
            }
          }
        }.frame(width: 238).padding(10)
      }
      .padding(.horizontal, 19).frame(height: 44)
      HStack(spacing: 8) {
        Image(systemName: "magnifyingglass").foregroundStyle(muted)
        TextField("Search writing", text: $m.query).textFieldStyle(.plain)
        if !m.query.isEmpty {
          Button {
            m.query = ""
          } label: {
            Image(systemName: "xmark.circle.fill")
          }.buttonStyle(.plain)
        }
      }.padding(.horizontal, 10).frame(height: 32).background(
        look.canvas, in: RoundedRectangle(cornerRadius: 7)
      )
      .overlay(RoundedRectangle(cornerRadius: 7).stroke(look.text.opacity(0.1))).padding(
        .horizontal, 15)
      HStack(spacing: 18) {
        if let folders = m.site.folders {
          Text(folders.count == 1 ? "1 selected folder" : "\(folders.count) selected folders").font(
            .caption
          ).foregroundStyle(muted)
        } else if m.site != .empty {
          ForEach([true, false], id: \.self) { value in
            Button(value ? "Blog" : "All content") { m.blogs = value }
              .buttonStyle(.plain).foregroundStyle(m.blogs == value ? look.accent : muted)
              .font(.system(size: 12, weight: m.blogs == value ? .semibold : .regular))
          }
        }
        Spacer()
      }.padding(.horizontal, 21).padding(.top, 7)
      let items = m.filtered
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 2) {
            if items.isEmpty && !m.busy {
              Text("No matching files").foregroundStyle(muted).padding()
            }
            ForEach(items) { p in
              Button {
                m.open(p)
              } label: {
                VStack(alignment: .leading, spacing: 6) {
                  Text(p.title).font(
                    .custom("InterVariable", size: 13).weight(
                      p.path == m.selected?.path ? .semibold : .regular)
                  ).lineLimit(
                    look == .midnight ? 1 : 2
                  ).lineSpacing(2).multilineTextAlignment(.leading)
                  HStack(spacing: 5) {
                    if m.dirty.contains(p.path) {
                      Circle().fill(.blue).frame(width: 6, height: 6)
                      Text("Draft")
                    }
                    Text(p.date.isEmpty ? p.path : p.displayDate).lineLimit(1)
                    if !m.blogs && !p.date.isEmpty {
                      Text(
                        "·  "
                          + String(
                            p.path.dropFirst(m.site.root.count).split(separator: "/").first ?? ""))
                    }
                  }.foregroundStyle(muted).font(.system(size: 11))
                }.padding(11).frame(maxWidth: .infinity, alignment: .leading).background(
                  p.path == m.selected?.path ? look.selection : .clear,
                  in: RoundedRectangle(cornerRadius: 7)
                ).contentShape(Rectangle())
              }.buttonStyle(.plain).help(p.path).id(p.path)
            }
          }.padding(.horizontal, 9)
        }.onChange(of: m.site) { proxy.scrollTo(items.first?.id, anchor: .top) }
      }
      Divider()
      HStack {
        Image(systemName: "arrow.triangle.branch")
        Text(m.site.branch)
        Spacer()
        Text("\(items.count) files")
        Button {
          m.load(m.site, refresh: true)
        } label: {
          Image(systemName: "arrow.clockwise")
        }.buttonStyle(.plain).help("Fetch from GitHub").keyboardShortcut("r")
      }.font(.system(size: 12)).foregroundStyle(muted).padding(.horizontal, 16).padding(.bottom, 13)
    }.padding(.top, 7).frame(width: look == .midnight ? 239 : 276).background(look.rail)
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
            ? "Write alongside the live preview. Runs local builds for supported blogs."
            : mode.rawValue)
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
      Button {
        if m.draft.sent == m.draft.text, let link = m.draft.review, let url = URL(string: link) {
          NSWorkspace.shared.open(url)
        } else if m.save(true) {
          m.mode = .changes
          m.confirm = true
        }
      } label: {
        Label(m.draft.sent == m.draft.text ? "Open PR form" : "Push", systemImage: "arrow.up").font(
          .system(size: 12, weight: .medium)
        ).padding(.horizontal, 12).padding(.vertical, 7).foregroundStyle(.white).background(
          look == .midnight ? .indigo : ink, in: RoundedRectangle(cornerRadius: 6))
      }.buttonStyle(.plain).disabled(!m.changed || m.conflict)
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
        Divider()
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
      .alert(m.pendingArtwork.isEmpty ? "Push this file to a new branch?" : "Push this post and its images?", isPresented: $m.confirm) {
        Button("Push and open PR form") { m.push() }
        Button("Cancel", role: .cancel) {}
      } message: {
        Text(
          m.site.slug + "\n" + ([m.post.path] + m.pendingArtwork.keys.sorted()).joined(separator: "\n")
            + "\nGitHub will open for review. Each push creates a separate branch.")
      }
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
        .onReceive(
          NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)
        ) { _ in model.save(true) }
        .onDisappear { model.save(true) }
    }.defaultSize(width: 1220, height: 830).commands {
      CommandGroup(replacing: .newItem) {
        Button("New Post…") { model.creating = true }.keyboardShortcut("n").disabled(
          model.site == .empty || model.busy || model.creating || model.onboarding
            || model.showSettings)
        Button("Connect Repository…") { model.setup() }.keyboardShortcut(
          "o", modifiers: [.command, .shift]
        ).disabled(model.busy || model.onboarding || model.showSettings)
      }
      CommandGroup(replacing: .appSettings) {
        Button("Writing Settings…") {
          model.settingsTab = .highlights
          model.showSettings = true
        }.keyboardShortcut(
          ",", modifiers: .command)
      }
      CommandGroup(replacing: .saveItem) {
        Button("Save Revision") { model.save(true) }.keyboardShortcut("s")
      }
    }
  }
}
