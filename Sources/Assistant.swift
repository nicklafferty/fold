import SwiftUI

private struct ImageContextNote: View {
  let look: Look
  var label = "Markdown only · No image attached"
  var body: some View {
    Label(label, systemImage: "photo")
      .font(.caption).foregroundStyle(look.subtle)
      .help("Chat includes the image description and path. The model can’t see the image itself.")
  }
}

private struct MessageOverflow: PreferenceKey {
  static let defaultValue = false
  static func reduce(value: inout Bool, nextValue: () -> Bool) {
    value = nextValue() || value
  }
}

private struct SentMessage: View {
  let turn: Turn
  let look: Look
  let expanded: Bool
  let toggle: () -> Void
  @State private var clipped = false

  // Compare the actual line-limited layout with the full text at the same width.
  private func passage(_ value: String, lines: Int, caption: Bool = true) -> some View {
    let text = Text(verbatim: value).font(caption ? .caption : .system(size: 13))
      .lineSpacing(caption ? 0 : 3)
    return text.lineLimit(expanded ? nil : lines).fixedSize(horizontal: false, vertical: true)
      .foregroundStyle(caption ? look.subtle : look.text).textSelection(.enabled)
      .background {
        if !expanded {
          GeometryReader { visible in
            text.lineLimit(nil).fixedSize(horizontal: false, vertical: true)
              .background {
                GeometryReader { full in
                  Color.clear.preference(key: MessageOverflow.self,
                    value: full.size.height > visible.size.height + 0.5)
                }
              }.hidden().accessibilityHidden(true)
          }
        }
      }
  }

  var body: some View {
    VStack(alignment: .trailing, spacing: 6) {
      if clipped || expanded {
        Button(action: toggle) {
          HStack(spacing: 4) {
            Text(expanded ? "Collapse" : "Expand")
            Image(systemName: expanded ? "chevron.up" : "chevron.down")
          }.font(.caption.weight(.semibold)).foregroundStyle(look.accent)
            .padding(.vertical, 3).contentShape(Rectangle())
        }.accessibilityLabel(expanded ? "Collapse message" : "Expand message")
      }
      ForEach(turn.quotes) { quote in passage(quote.text, lines: 3) }
      if !turn.imageNames.isEmpty {
        Label(turn.imageNames.joined(separator: ", "), systemImage: "photo")
          .font(.caption).foregroundStyle(look.subtle).textSelection(.enabled)
          .fixedSize(horizontal: false, vertical: true)
      } else if turn.quotes.contains(where: \.containsMarkdownImage) { ImageContextNote(look: look) }
      if !turn.sources.isEmpty { passage(turn.sources.joined(separator: " · "), lines: 2) }
      passage(turn.request, lines: 5, caption: false)
    }.onPreferenceChange(MessageOverflow.self) { clipped = $0 }
      .padding(12).background(look.selection, in: RoundedRectangle(cornerRadius: 13))
      .frame(maxWidth: .infinity, alignment: .trailing)
  }
}

private struct CopyAnswer: View {
  let text: () -> String
  var body: some View {
    Button {
      NSPasteboard.general.clearContents()
      NSPasteboard.general.setString(text(), forType: .string)
    } label: {
      Image(systemName: "doc.on.doc")
    }.actionPointer().help("Copy response")
  }
}

private struct StreamingAnswer: View {
  @ObservedObject var reply: LiveReply
  let look: Look
  let proxy: ScrollViewProxy
  var body: some View {
    if reply.length == 0 {
      ProgressView().controlSize(.small)
    } else {
      IncrementalText(reply: reply, length: reply.length, look: look)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in
          proxy.scrollTo("end", anchor: .bottom)
        }
      CopyAnswer { reply.text as String }
    }
  }
}

// Keep a single selectable text storage so TextKit only lays out appended text.
private struct IncrementalText: NSViewRepresentable {
  let reply: LiveReply
  let length: Int
  let look: Look
  func makeNSView(context: Context) -> NSTextView {
    let view = NSTextView(frame: .zero)
    view.isEditable = false
    view.isVerticallyResizable = false
    view.isSelectable = true
    view.drawsBackground = false
    view.textContainerInset = .zero
    view.textContainer?.lineFragmentPadding = 0
    view.textContainer?.widthTracksTextView = false
    view.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
    return view
  }
  func updateNSView(_ view: NSTextView, context: Context) {
    guard let storage = view.textStorage, storage.length < length else { return }
    let paragraph = NSMutableParagraphStyle()
    paragraph.lineSpacing = 4
    let range = NSRange(location: storage.length, length: length - storage.length)
    storage.append(NSAttributedString(string: reply.text.substring(with: range), attributes: [
      .font: NSFont.systemFont(ofSize: 13), .foregroundColor: NSColor(look.text), .paragraphStyle: paragraph
    ]))
    view.invalidateIntrinsicContentSize()
  }
  func sizeThatFits(_ proposal: ProposedViewSize, nsView: NSTextView, context: Context) -> CGSize? {
    guard let width = proposal.width, width.isFinite, width > 0,
      let container = nsView.textContainer, let layout = nsView.layoutManager else { return nil }
    if container.containerSize.width != width {
      container.containerSize = NSSize(width: width, height: .greatestFiniteMagnitude)
    }
    layout.ensureLayout(for: container)
    return CGSize(width: width, height: ceil(layout.usedRect(for: container).height))
  }
}

struct AssistantPanel: View {
  @AppStorage("fold.blindEval") private var blind = true
  @State private var showEval = false
  private func compareModels() {
    guard !preparing, chat.active == nil, chat.evaluation?.pending != true else { return }
    m.captureComparisonSelection()
    chat.evalsEnabled = true
    showBoard = false
    showEval = true
  }
  private var evalControls: some View {
    HStack(spacing: 6) {
      HStack(spacing: 6) {
        Button(action: compareModels) {
          Label((chat.evaluation?.pending == true ? chat.evaluation?.blind ?? blind : blind)
            ? "Evals on · Blind" : "Evals on · Named", systemImage: "rectangle.split.2x1")
        }.actionPointer().help("Choose models and comparison mode")
        Button { chat.evalsEnabled = false } label: {
          Image(systemName: "xmark").font(.system(size: 10, weight: .semibold))
            .frame(width: 18, height: 22).contentShape(Rectangle())
        }.actionPointer().accessibilityLabel("Turn off Evals").help("Turn off Evals")
      }.font(.system(size: 12, weight: .semibold)).foregroundStyle(look.accent)
        .padding(.leading, 9).padding(.trailing, 5).frame(height: 28)
        .background(look.accent.opacity(0.13), in: Capsule())
      Spacer(minLength: 0)
      Button(action: compareModels) {
        Text("Compare…").fontWeight(.semibold).padding(.horizontal, 10).frame(height: 28)
          .foregroundStyle(look.canvas).background(look.accent, in: Capsule())
      }.actionPointer().disabled(preparing).keyboardShortcut(.return, modifiers: .command)
        .help("Review models before sending  ⌘Return")
    }
  }
  @State private var showBoard = false
  @State private var checkMeaning = false
  @State private var imageEdit: ImageEdit?
  @State private var attachments = ChatAttachments()
  private var imageQuotes: [Quote] { chat.quotes.filter(\.containsMarkdownImage) }
  private var imageIDs: [UUID] { imageQuotes.map(\.id) }
  private var preparing: Bool { !imageIDs.isEmpty && imageIDs != attachments.ids }
  @State private var imageOverride: Bool?
  private var checkedPhotos: [ChatImage] {
    guard !imageIDs.isEmpty, imageIDs == attachments.ids else { return [] }
    return attachments.photos.filter { !chat.excludedImages.contains($0.id) }
  }
  private var editingImage: Bool {
    guard !chat.evalsEnabled, !imageQuotes.isEmpty, chat.refining == nil else { return false }
    if let imageOverride { return imageOverride }
    let text = chat.quotes.first?.text.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
    return ImageIntent.matches(chat.request, imageOnly:chat.quotes.count == 1 && text.hasPrefix("![") && text.hasSuffix(")"))
  }
  private func sendMessage() {
    if chat.evalsEnabled { compareModels(); return }
    guard !preparing, chat.canSend else { return }
    if editingImage {
      guard provider == .codex, checkedPhotos.count == 1, let photo = checkedPhotos.first else { return }
      do { imageEdit = try ImageEdit(photo,quotes:chat.quotes,model:m,start:true) }
      catch { chat.notice = error.localizedDescription }
      return
    }
    chat.send(provider, m, choice, images: imageIDs.isEmpty ? [] : attachments.photos)
  }
  @ViewBuilder private var imageContext: some View {
    if !imageQuotes.isEmpty {
      if preparing {
        Text("Checking quoted images…").font(.caption).foregroundStyle(look.subtle)
      } else {
        ForEach(attachments.photos) { photo in
          let excluded = chat.excludedImages.contains(photo.id)
          HStack {
            Button {
              if excluded { chat.excludedImages.remove(photo.id) }
              else { chat.excludedImages.insert(photo.id) }
            } label: {
              HStack {
                Image(systemName: excluded ? "circle" : "checkmark.circle.fill").foregroundStyle(look.accent)
                if let image = NSImage(data: photo.data) {
                  Image(nsImage: image).resizable().scaledToFit().frame(width: 34,height: 26)
                }
                Text(photo.name).lineLimit(1).truncationMode(.middle)
                Spacer()
              }.contentShape(Rectangle()).font(.caption)
            }.actionPointer().help((excluded ? "Attach " : "Exclude ") + photo.id)
              .accessibilityValue(excluded ? "Excluded" : "Attached")
            if !chat.evalsEnabled && !excluded && provider == .codex {
              Button("Edit image…") {
                do { imageEdit = try ImageEdit(photo, quotes: chat.quotes, model: m) }
                catch { chat.notice = error.localizedDescription }
              }.foregroundStyle(look.accent).actionPointer().disabled(chat.active != nil)
            }
          }
        }
        if attachments.photos.isEmpty { ImageContextNote(look: look) }
        else if attachments.skipped > 0 {
          Text("\(attachments.skipped) more · Markdown only").font(.caption).foregroundStyle(look.subtle)
        }
      }
    }
  }
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  let look: Look
  @AppStorage("provider") var provider = Provider.codex
  @State var context = false
  @State var engines: [EngineInfo] = []
  @State var choice = EngineChoice()
  @State var catalogError = ""
  @State var reload = UUID()
  var current: EngineInfo? {
    if choice.model.isEmpty, let item = engines.first(where: { $0.isDefault }) {
      return EngineInfo(id: "", title: item.title, efforts: item.efforts)
    }
    if choice.model.isEmpty && provider != .agy && !engines.isEmpty {
      let common = engines[0].efforts.filter { level in
        engines.allSatisfy { $0.efforts.contains(level) }
      }
      return EngineInfo(id: "", title: "Default", efforts: common)
    }
    return engines.first { $0.id == choice.model || $0.variants.values.contains(choice.model) }
  }
  func choose(_ value: EngineChoice) {
    choice = value
    value.save(provider)
  }
  @State private var showProviders = false
  @State private var showModels = false
  @State private var showEffort = false
  private func choices(_ providers: Bool) -> some View {
    ModelMenu(look: look, provider: provider, engines: engines, choice: choice, providers: providers,
      selectProvider: { provider = $0 }, selectModel: choose, more: {
        if providers { m.settingsTab = .models; m.showSettings = true }
        else { m.catalog.refresh(provider); reload = UUID() }
      })
  }
  private var modelTitle: String {
    if !choice.model.isEmpty { return choice.title }
    return engines.first(where: { $0.isDefault })?.title ?? "Automatic"
  }
  var enginePicker: some View {
    HStack(spacing: 8) {
      Button { showModels.toggle() } label: {
        HStack(spacing: 5) {
          Text(modelTitle).lineLimit(1).truncationMode(.middle)
          if choice.model.isEmpty && modelTitle != "Automatic" {
            Text("Default").font(.caption).foregroundStyle(look.subtle)
          }
          Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
        }.foregroundStyle(look.text).contentShape(Rectangle())
      }.actionPointer().help("Choose a model").popover(isPresented: $showModels, arrowEdge: .top) { choices(false) }
      Spacer(minLength: 0)
      if let engine = current, !engine.efforts.isEmpty {
        Button { showEffort.toggle() } label: {
          HStack(spacing:5) {
            Text(choice.effort.isEmpty ? "Effort" : choice.effort == "xhigh" ? "Extra high" : choice.effort.capitalized)
            Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold))
          }.foregroundStyle(look.accent).contentShape(Rectangle())
        }.fixedSize().actionPointer().help("Choose how much effort the model uses")
          .popover(isPresented:$showEffort,arrowEdge:.top) {
            EffortMenu(look:look,provider:provider,engine:engine,choice:choice,choose:choose)
          }
      } else if engines.isEmpty && catalogError.isEmpty {
        ProgressView().controlSize(.mini)
      } else {
        Text(choice.model.isEmpty ? "Choose model for effort" : "Fixed effort").font(.caption)
      }
    }.font(.system(size: 12)).foregroundStyle(look.subtle)
      .task(id: provider.command + reload.uuidString) {
        #if VISUAL_TESTS
          engines = [
            EngineInfo(id: "demo", title: "Sample model", efforts: ["low", "medium", "high"])
          ]
          choice = EngineChoice(model: "demo", effort: "medium", title: "Sample model")
        #else
          let engine = provider
          choice = EngineChoice.saved(engine)
          engines = []
          catalogError = ""
          let entry = await m.catalog.load(engine)
          guard !Task.isCancelled else { return }
          engines = entry.models
          if engines.isEmpty {
            catalogError = entry.problem ?? "Check " + engine.rawValue + " in Settings → Models."
          } else if current == nil && !choice.model.isEmpty { choose(EngineChoice()) }
        #endif
      }
  }
  @State var review: Turn?
  @FocusState var focused: Bool
  var body: some View {
    VStack(spacing: 0) {
      HStack(spacing: 14) {
        Image(systemName: "bubble.left.and.text.bubble.right").foregroundStyle(look.accent)
        Text("Chat").font(.headline)
        Spacer()
        Button {
          m.settingsTab = .context
          m.showSettings = true
        } label: {
          Image(systemName: "gearshape")
        }.actionPointer().help("Writing settings · ⌘,")
        Button {
          chat.skipEval()
          chat.evaluation = nil
          chat.evalsEnabled = false
          chat.refiningID = nil
          chat.turns = []
          chat.expandedMessages = []
          chat.excludedImages = []
          chat.quotes = []
          chat.refs = []
          chat.contextOverride = nil
          chat.voiceOverride = nil
          chat.request = ""
          chat.notice = ""
          chat.rewrite = false
          chat.forcedTask = nil
        } label: {
          Image(systemName: "square.and.pencil")
        }.actionPointer().help("Clear conversation").disabled(chat.active != nil)
        Button {
          m.assistant = false
        } label: {
          Image(systemName: "xmark")
        }.actionPointer().help("Hide chat")
      }.frame(height: 51).padding(.horizontal, 17)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          if chat.live != nil {
            VStack(alignment: .leading, spacing: 19) {
              // Keep history lazy, but give the growing reply an exact height so
              // scrolling to the end never depends on an estimated row size.
              if chat.turns.count > 1 {
                LazyVStack(alignment: .leading, spacing: 19) {
                  ForEach(chat.turns.dropLast()) { turn in message(turn, proxy: proxy) }
                }
              }
              if let last = chat.turns.last {
                message(last, proxy: proxy).id(last.id)
              }
              if let round = chat.evaluation {
                EvalStatus(m:m,chat:chat,round:round,look:look) { showBoard = true; showEval = true }
              }
              Color.clear.frame(height: 2).id("end")
            }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
          } else {
            LazyVStack(alignment: .leading, spacing: 19) {
              if chat.turns.isEmpty && chat.evaluation == nil && chat.evalsEnabled {
                Text("Compare rewrites").font(.system(size: 19, weight: .semibold))
                Text("Select a passage and choose Compare. You can review the instructions and models before sending.")
                  .foregroundStyle(look.subtle).lineSpacing(3)
              } else if chat.turns.isEmpty && chat.evaluation == nil {
                LazyVStack(alignment: .leading, spacing: 12) {
                  Text(chat.rewrite ? "Edit your selection" : "Ask about this draft").font(.system(size: 19, weight: .semibold))
                  Text(chat.rewrite ? "Describe the change. You’ll see the new wording before you approve it." : "Select text and press ⌘K to edit it here. Choose Ask to discuss it instead.")
                    .foregroundStyle(look.subtle).lineSpacing(3)
                  ForEach(chat.suggestions(m.settings.rules(m.site).audience), id: \.self) { idea in
                    Button {
                      chat.request = idea
                      if idea.hasSuffix("?") { chat.rewrite = false }
                      if chat.quotes.isEmpty {
                        if idea.contains("opening") {
                          chat.addOpening(m.post)
                        } else {
                          chat.contextOverride = .full
                        }
                      }
                      focused = true
                    } label: {
                      HStack {
                        Text(idea)
                        Spacer()
                        Image(systemName: "arrow.up.left").font(.caption)
                      }.padding(.vertical, 7).contentShape(Rectangle())
                    }.foregroundStyle(look.accent)
                  }
                  if chat.quotes.isEmpty, let long = m.stats.marks[.long], let first = long.first,
                    m.analyzed == m.post.body
                  {
                    Divider()
                    Button {
                      chat.select(
                        Quote(text: (m.analyzed as NSString).substring(with: first), range: first), in: m.post.body)
                      chat.request = "Tighten this sentence without losing any specifics."
                      focused = true
                    } label: {
                      Label(
                        "Quote first long sentence (\(long.count) found)", systemImage: "highlighter"
                      )
                      .font(.callout).foregroundStyle(look.accent).lineLimit(2)
                    }.actionPointer().help("Attach one sentence without sending anything")
                  }
                }.padding(.top, 16)
              }
              ForEach(chat.turns) { turn in message(turn, proxy: proxy) }
              if let round = chat.evaluation {
                EvalStatus(m:m,chat:chat,round:round,look:look) { showBoard = true; showEval = true }
              }
              Color.clear.frame(height: 2).id("end")
            }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
          }
        }.onChange(of: chat.turns.last?.answer) { proxy.scrollTo("end", anchor: .bottom) }
          .onChange(of: chat.evaluation?.id) { proxy.scrollTo("end", anchor:.bottom) }
          .onChange(of: chat.turns.last?.complete) { proxy.scrollTo("end", anchor: .bottom) }
          .onAppear { proxy.scrollTo("end", anchor: .bottom) }
      }
      composer.disabled(chat.evaluation?.pending == true)
    }.font(.system(size: 13)).buttonStyle(.plain).background(look.rail)
      .task(id: imageIDs) {
        let ids = imageIDs, quotes = imageQuotes, site = m.site, post = m.post.path
        guard !ids.isEmpty else { attachments = ChatAttachments(); return }
        let pending = m.pendingArtwork.mapValues(m.store.artURL)
        let result = await Task.detached { ChatAttachments.prepare(quotes, site: site, post: post, pending: pending) }.value
        if !Task.isCancelled { attachments = result }
      }
      .onChange(of: imageIDs) { imageOverride = nil }
      .onChange(of: m.showSettings) { if !m.showSettings { reload = UUID() } }
      .onAppear { focused = true }
      .onChange(of: chat.focus) { focused = true }
      .onChange(of: preparing && chat.requestedEvalSheet == .comparison ? nil : chat.requestedEvalSheet,
                initial: true) { _, sheet in
        guard let sheet else { return }
        chat.requestedEvalSheet = nil
        switch sheet {
        case .comparison: compareModels()
        case .scorecard: showBoard = true; showEval = true
        }
      }
      .sheet(isPresented: $showEval) {
        EvalSetup(m:m, chat:chat, look:look,
          images: imageIDs == attachments.ids ? attachments.photos.filter { !chat.excludedImages.contains($0.id) } : [],
          catalog: m.catalog, board: showBoard)
      }
      .sheet(item: $imageEdit) { target in
        ImageEditPanel(m: m, target: target, choice: choice, instruction: chat.request)
      }
      .sheet(item: $review) { t in rewriteReview(t) }
  }
  @ViewBuilder private func message(_ t: Turn, proxy: ScrollViewProxy) -> some View {
    SentMessage(turn: t, look: look, expanded: chat.expandedMessages.contains(t.id)) {
      if !chat.expandedMessages.insert(t.id).inserted { chat.expandedMessages.remove(t.id) }
    }
    VStack(alignment: .leading, spacing: 9) {
      Text(t.provider.rawValue + (t.choice.model.isEmpty ? "" : " · " + t.choice.label))
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(look.accent)
      if let live = chat.live, live.turnID == t.id {
        StreamingAnswer(reply: live, look: look, proxy: proxy).id(look)
      } else {
        if t.answer.isEmpty && t.note.isEmpty { ProgressView().controlSize(.small) }
        Text(t.answer).textSelection(.enabled).lineSpacing(4).fixedSize(
          horizontal: false, vertical: true)
      }
      if !t.note.isEmpty {
        Text(t.note).foregroundStyle(look.subtle).textSelection(.enabled)
      }
      HStack(spacing: 12) {
        if t.complete && t.target != nil { editActions(t) }
        if !t.answer.isEmpty && chat.live?.turnID != t.id { CopyAnswer { t.answer } }
        if !t.complete, t.note == t.missingParagraphs, !t.answer.isEmpty {
          Button("Review shorter edit") {
            var proposal = t
            proposal.complete = true
            proposal.note = ""
            proposal.allowShorter = true
            review = proposal
          }.foregroundStyle(look.accent)
        }
        if !t.note.isEmpty {
          Button("Reuse prompt") {
            chat.refiningID = t.refinedFrom
            chat.excludedImages = t.omittedImages
            chat.request = t.request
            chat.quotes = t.quotes
            chat.rewrite = t.target != nil
          }
        }
      }
    }
  }
  @ViewBuilder func editActions(_ t: Turn) -> some View {
    if let result = t.decision {
      Label(result == .applied ? "Applied to draft" : "Declined",
            systemImage: result == .applied ? "checkmark.circle" : "xmark.circle")
        .foregroundStyle(look.subtle)
    } else if !t.hasChange {
      Text("No changes suggested").foregroundStyle(look.subtle)
    } else if !m.canApply(t) {
      Text("Draft changed. Select the passage again.").foregroundStyle(look.subtle)
    } else if t.quotes.isEmpty {
      Button("Review edit") { review = t }.foregroundStyle(look.accent)
    } else {
      Button { m.accept(t) } label: {
        Text("Approve").fixedSize().fontWeight(.semibold).foregroundStyle(look.canvas)
          .padding(.horizontal, 12).padding(.vertical, 6)
          .background(look.accent, in: RoundedRectangle(cornerRadius: 7))
      }.actionPointer().help("Replace only the selected text")
      Button("Decline") { chat.decide(t, .declined) }.actionPointer()
      Button("Refine…") { m.refine(t) }.actionPointer().disabled(chat.active != nil)
      Spacer()
      Button { review = t } label: { Image(systemName: "rectangle.split.2x1") }
        .actionPointer().help("Compare with original").accessibilityLabel("Compare")
    }
  }
  func rewriteReview(_ t: Turn) -> some View {
    VStack(alignment: .leading, spacing: 16) {
      Text("Review rewrite").font(.title2.bold())
      DiffView(before: t.target?.text ?? "", after: t.replacement)
      HStack {
        Button("Check meaning") { checkMeaning = true }
          .sheet(isPresented:$checkMeaning) { LocalReviewSheet(m:m,kind:.meaning,rewrite:t) }
        Button("Cancel") { review = nil }.keyboardShortcut(.cancelAction)
        Spacer()
        if m.canApply(t) {
          Button(t.allowShorter ? "Replace with shorter edit" : "Apply edit") {
            m.accept(t)
            review = nil
          }.buttonStyle(.foldPrimary).keyboardShortcut(.defaultAction)
        } else {
          Text("Draft changed. Quote the current passage and try again.")
        }
      }
    }.buttonStyle(.foldSecondary).padding(24).frame(width: 650, height: 480)
  }
  var scope: PassageContext { chat.contextOverride ?? m.settings.passageContext }
  var full: Bool { scope == .full }
  var nearby: Bool { scope == .nearby && (chat.rewrite || chat.evalsEnabled) && !chat.quotes.isEmpty && !editingImage }
  var voice: Bool {
    chat.voiceOverride == true
      && FileManager.default.fileExists(
        atPath: m.store.root.appendingPathComponent("Voice.md").path)
  }
  var composer: some View {
    VStack(alignment: .leading, spacing: 10) {
      GuideSummary(m: m, chat: chat, provider: provider, look: look)
      if !chat.notice.isEmpty { Text(chat.notice).foregroundStyle(.orange) }
      if !chat.quotes.isEmpty || !chat.refs.isEmpty || voice || full {
        ScrollView {
          VStack(spacing: 6) {
            ForEach(Array(chat.quotes.enumerated()), id: \.element.id) { i, q in
              chip(chat.rewrite && i == 0 ? "scope" : "quote.opening", q.text) {
                chat.remove(q)
              }
            }
            ForEach(chat.refs) { ref in
              chip("doc", ref.post.title) { chat.refs.removeAll { $0.id == ref.id } }
            }
            if full || nearby {
              chip("doc.text", full ? "Full post" : "Nearby text") { chat.contextOverride = .selection }
            }
            if voice { chip("waveform", "Voice examples") { chat.voiceOverride = false } }
          }
        }.frame(
          height: min(
            115,
            CGFloat(
              chat.quotes.count + chat.refs.count + (full || nearby ? 1 : 0) + (voice ? 1 : 0)) * 35
          ))
      }
      imageContext
      if editingImage {
        Text(provider != .codex ? "Select Codex for image edits or switch to Ask for text feedback." :
          checkedPhotos.count != 1 ? "Check one image to edit it." :
          "Edit image · Only the image and instructions go to Codex. Uses image generation. Preview before applying.")
          .font(.caption).foregroundStyle(look.accent).fixedSize(horizontal:false,vertical:true)
      } else if let prior = chat.refining {
        HStack {
          Text("Refining " + prior.provider.rawValue + "’s suggestion").font(.caption).foregroundStyle(look.accent)
          Spacer()
          Button("Cancel") { chat.cancelRefinement() }.actionPointer()
        }
        if chat.request.isEmpty {
          Button {
            chat.request = Conversation.freshRewrite
            sendMessage()
          } label: {
            Label("Rewrite from scratch in my voice", systemImage: "arrow.clockwise")
              .padding(.horizontal, 9).padding(.vertical, 6)
              .background(look.selection, in: RoundedRectangle(cornerRadius: 6))
          }.actionPointer().disabled(preparing || chat.active != nil || !m.canApply(prior))
            .help("Send a new request for the entire selection using your enabled voice context")
        }
      } else if chat.evalsEnabled || chat.rewrite {
        HStack {
          Text(chat.quotes.isEmpty ? (chat.evalsEnabled ? "Highlight a passage to compare rewrites" : "Rewrite entire post") :
            (chat.quotes.count == 1 ? "Only your selection will change" : "Only the first quote will change"))
            .foregroundStyle(look.accent).font(.caption)
          Spacer()
        }
      }
      TextField(
        chat.evalsEnabled ? "Describe the rewrite or use the default…" : editingImage ? "Describe the image change…" : chat.refining != nil ? "What should change this time?" : chat.rewrite ? "Describe the edit…" : "Ask a question…", text: $chat.request,
        axis: .vertical
      ).lineLimit(3...8).textFieldStyle(.plain).focused($focused).onSubmit {
        sendMessage()
      }
      if !chat.evalsEnabled {
        if !catalogError.isEmpty { Text(catalogError).font(.caption).lineLimit(2) }
        enginePicker
      }
      Divider()
      HStack(spacing: 10) {
        Button {
          context.toggle()
        } label: {
          Image(systemName: "plus.circle").font(.system(size: 17))
        }.actionPointer().help("Add context").popover(isPresented: $context) { ContextPicker(m: m, chat: chat) }
        if chat.evalsEnabled {
          evalControls
        } else {
          singleSendControls
        }
      }
    }.padding(13).background(look.canvas, in: RoundedRectangle(cornerRadius: 14)).overlay(
      RoundedRectangle(cornerRadius: 14).stroke(
        focused ? look.accent.opacity(0.6) : look.text.opacity(0.16))
    )
    .padding(12)
  }

  @ViewBuilder private var singleSendControls: some View {
    Button { showProviders.toggle() } label: {
      HStack(spacing: 6) {
        ProviderMark(provider: provider, size: 15)
        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
      }.padding(.horizontal, 8).frame(height: 26)
        .background(look.selection, in: RoundedRectangle(cornerRadius: 7))
    }.actionPointer().accessibilityLabel("Choose a chat provider").accessibilityValue(provider.rawValue)
      .help("\(provider.rawValue) · Choose a chat provider")
      .popover(isPresented: $showProviders, arrowEdge: .top) { choices(true) }
    Menu {
      if !imageQuotes.isEmpty {
        Button("Edit image") { chat.refiningID = nil; imageOverride = true }
        Button("Detect automatically") { imageOverride = nil }
      }
      Button("Ask a question") { imageOverride = false; chat.refiningID = nil; chat.rewrite = false }
      Button(chat.quotes.isEmpty ? "Rewrite entire post" : "Edit selection") { imageOverride = false; chat.rewrite = true }
        .disabled(chat.quotes.first?.range.location == NSNotFound)
    } label: {
      Text(editingImage ? "Edit image" : chat.rewrite ? "Rewrite" : "Ask")
    }
    .menuStyle(.borderlessButton).fixedSize().help("Ask or rewrite")
    Spacer()
    if editingImage && provider != .codex {
      Button("Use Codex") { provider = .codex }.foregroundStyle(look.accent)
    } else if chat.active != nil {
      Button {
        chat.stop()
      } label: {
        Image(systemName: "stop.circle.fill").font(.title2)
      }.actionPointer().help("Stop response")
    } else {
      HStack(spacing: 2) {
        if !editingImage {
          Menu {
            Button(action: compareModels) { Label("Compare models…", systemImage: "rectangle.split.2x1") }
              .disabled(preparing)
            Button {
              showBoard = true
              showEval = true
            } label: { Label("Model scorecard…", systemImage: "chart.bar") }
          } label: {
            Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold))
              .frame(width: 22, height: 26).contentShape(Rectangle())
          }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .actionPointer().accessibilityLabel("Send options")
            .help("Compare models (⌘E) or view your scorecard")
        }
        Button {
          sendMessage()
        } label: {
          Image(systemName: "arrow.up.circle.fill").font(.system(size: 25)).foregroundStyle(
            chat.canSend && !preparing && (!editingImage || checkedPhotos.count == 1) ? look.accent : look.subtle)
        }.actionPointer().disabled(!chat.canSend || preparing || (editingImage && checkedPhotos.count != 1)).keyboardShortcut(.return, modifiers: .command).help(
          "Send ⌘Return")
      }
      .padding(.leading, editingImage ? 0 : 5)
      .padding(.trailing, editingImage ? 0 : 2)
      .background(editingImage ? Color.clear : look.selection, in: Capsule())
    }
  }
  func chip(_ symbol: String, _ label: String, remove: @escaping () -> Void) -> some View {
    HStack {
      Image(systemName: symbol).foregroundStyle(look.accent)
      Text(label).lineLimit(1)
      Spacer()
      Button(action: remove) { Image(systemName: "xmark") }
    }.font(.system(size: 12)).padding(.horizontal, 8).frame(height: 29).background(
      look.selection, in: RoundedRectangle(cornerRadius: 6)
    ).help(label)
  }
}
struct ContextPicker: View {
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  @State var filter = ""
  @State var refs: [Reference] = []
  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Text("Include with each message").font(.headline)
      PassagePicker(scope: Binding(get: { chat.contextOverride ?? m.settings.passageContext },
        set: { chat.contextOverride = $0 }))
      Toggle(
        "Voice examples",
        isOn: Binding(
          get: { chat.wantsVoice(m.settings) }, set: { chat.voiceOverride = $0 })
      ).disabled(
        !FileManager.default.fileExists(atPath: library.appendingPathComponent("Voice.md").path))
      TextField("Search all sites", text: $filter).textFieldStyle(.roundedBorder)
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 9) {
          ForEach(
            refs.filter {
              filter.isEmpty || ($0.id + $0.post.title).localizedCaseInsensitiveContains(filter)
            }
          ) { r in
            Toggle(
              isOn: Binding(
                get: { chat.refs.contains { $0.id == r.id } },
                set: {
                  if $0 { chat.refs.append(r) } else { chat.refs.removeAll { $0.id == r.id } }
                })
            ) {
              VStack(alignment: .leading) {
                Text(r.post.title).lineLimit(2)
                Text(r.site.name).font(.caption).foregroundStyle(.secondary)
              }
            }
          }
        }
      }
      Text(
        "Writing Settings controls the prompt, files and recent messages sent to this provider."
      ).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.padding(16).frame(width: 330, height: 390).task {
      for site in m.sites {
        do {
          let posts = try await m.repositories.posts(site)
          let store = m.store
          let rows = try await Task.detached {
            try posts.map { p in
              let draft = try store.draft(site,p.path)
              let value = draft.flatMap { $0.base != $0.text ? Post(p.path,$0.text) : nil }
              return Reference(site:site,post:value ?? p)
            }
          }.value
          guard !Task.isCancelled else { return }
          refs += rows.filter { site != m.site || $0.post.path != m.selected?.path }
        } catch { chat.notice = error.localizedDescription }
      }
    }
  }
}

struct PassagePicker: View {
  @Binding var scope: PassageContext
  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Picker("Article context", selection: $scope) {
        ForEach(PassageContext.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.pickerStyle(.segmented).labelsHidden()
      Text(scope.guidance).font(.caption).foregroundStyle(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
  }
}
