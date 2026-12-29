import SwiftUI

struct AssistantPanel: View {
  @State private var checkMeaning = false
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
  var enginePicker: some View {
    HStack(spacing: 8) {
      Menu {
        Button("Provider default") { choose(EngineChoice()) }
        ForEach(engines) { e in Button(e.title) { choose(e.choice()) } }
        Divider()
        Button("Refresh models") { reload = UUID() }
      } label: {
        Text(choice.model.isEmpty ? "Default model" : choice.title).lineLimit(1)
      }
      .menuStyle(.borderlessButton).fixedSize()
      Spacer()
      if let engine = current, !engine.efforts.isEmpty {
        Menu {
          if engine.variants.isEmpty { Button("Default effort") { choose(engine.choice()) } }
          ForEach(engine.efforts, id: \.self) { e in
            Button(e.capitalized) { choose(engine.choice(e)) }
          }
        } label: {
          Text(choice.effort.isEmpty ? "Effort" : choice.effort.capitalized)
        }
        .menuStyle(.borderlessButton).fixedSize()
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
          do {
            let list = try await Task.detached { try EngineInfo.list(engine) }.value
            guard !Task.isCancelled else { return }
            engines = list
            if current == nil && !choice.model.isEmpty { choose(EngineChoice()) }
          } catch { if !Task.isCancelled { catalogError = error.localizedDescription } }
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
        }.help("Writing settings · ⌘,")
        Button {
          chat.turns = []
          chat.quotes = []
          chat.refs = []
          chat.fullOverride = nil
          chat.voiceOverride = nil
          chat.request = ""
          chat.notice = ""
          chat.rewrite = false
          chat.forcedTask = nil
        } label: {
          Image(systemName: "square.and.pencil")
        }.help("Clear conversation").disabled(chat.active != nil)
        Button {
          m.assistant = false
        } label: {
          Image(systemName: "xmark")
        }.help("Hide chat")
      }.frame(height: 51).padding(.horizontal, 17)
      Divider()
      ScrollViewReader { proxy in
        ScrollView {
          LazyVStack(alignment: .leading, spacing: 19) {
            if chat.turns.isEmpty {
              VStack(alignment: .leading, spacing: 12) {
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
                        chat.fullOverride = true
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
                  }.help("Attach one sentence without sending anything")
                }
              }.padding(.top, 16)
            }
            ForEach(chat.turns) { t in
              VStack(alignment: .trailing, spacing: 6) {
                ForEach(t.quotes) { q in
                  Text(q.text).lineLimit(3).font(.caption).foregroundStyle(look.subtle)
                }
                if !t.sources.isEmpty {
                  Text(t.sources.joined(separator: " · ")).font(.caption).foregroundStyle(
                    look.subtle
                  ).lineLimit(2)
                }
                Text(t.request).textSelection(.enabled).lineSpacing(3)
              }.padding(12).background(look.selection, in: RoundedRectangle(cornerRadius: 13))
                .frame(maxWidth: .infinity, alignment: .trailing)
              VStack(alignment: .leading, spacing: 9) {
                Text(t.provider.rawValue + (t.choice.model.isEmpty ? "" : " · " + t.choice.label))
                  .font(.system(size: 12, weight: .semibold))
                  .foregroundStyle(look.accent)
                if t.answer.isEmpty && t.note.isEmpty { ProgressView().controlSize(.small) }
                Text(t.answer).textSelection(.enabled).lineSpacing(4).fixedSize(
                  horizontal: false, vertical: true)
                if !t.note.isEmpty {
                  Text(t.note).foregroundStyle(look.subtle).textSelection(.enabled)
                }
                HStack(spacing: 12) {
                  if t.complete && t.target != nil { editActions(t) }
                  if !t.answer.isEmpty {
                    Button {
                      NSPasteboard.general.clearContents()
                      NSPasteboard.general.setString(t.answer, forType: .string)
                    } label: {
                      Image(systemName: "doc.on.doc")
                    }.help("Copy response")
                  }
                  if !t.note.isEmpty {
                    Button("Reuse prompt") {
                      chat.request = t.request
                      chat.quotes = t.quotes
                      chat.rewrite = t.target != nil
                    }
                  }
                }
              }
            }
            Color.clear.frame(height: 2).id("end")
          }.padding(17).frame(maxWidth: .infinity, alignment: .leading)
        }.onChange(of: chat.turns.last?.answer) { proxy.scrollTo("end", anchor: .bottom) }
          .onChange(of: chat.turns.last?.complete) { proxy.scrollTo("end", anchor: .bottom) }
          .onAppear { proxy.scrollTo("end", anchor: .bottom) }
      }
      composer
    }.font(.system(size: 13)).buttonStyle(.plain).background(look.rail)
      .onAppear { focused = true }
      .onChange(of: chat.focus) { focused = true }
      .sheet(item: $review) { t in rewriteReview(t) }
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
        Text("Approve").fontWeight(.semibold).foregroundStyle(look.canvas)
          .padding(.horizontal, 12).padding(.vertical, 6)
          .background(look.accent, in: RoundedRectangle(cornerRadius: 7))
      }.help("Replace only the selected text")
      Button("Decline") { chat.decide(t, .declined) }
      Spacer()
      Button("Compare") { review = t }.foregroundStyle(look.accent)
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
          Button("Apply edit") {
            m.accept(t)
            review = nil
          }.keyboardShortcut(.defaultAction)
        } else {
          Text("Draft changed. Quote the current passage and try again.")
        }
      }
    }.buttonStyle(.automatic).padding(24).frame(width: 650, height: 480)
  }
  var full: Bool { chat.fullOverride ?? m.settings.full }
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
            if full { chip("doc.text", "Full post") { chat.fullOverride = false } }
            if voice { chip("waveform", "Voice examples") { chat.voiceOverride = false } }
          }
        }.frame(
          height: min(
            115,
            CGFloat(
              chat.quotes.count + chat.refs.count + (full ? 1 : 0) + (voice ? 1 : 0)) * 35
          ))
      }
      if chat.rewrite {
        Text(
          chat.quotes.isEmpty
            ? "Rewrite entire post" : (chat.quotes.count == 1 ? "Only your selection will change" : "Only the first quote will change")
        ).foregroundStyle(look.accent).font(.caption)
      }
      TextField(
        chat.rewrite ? "Describe the edit…" : "Ask a question…", text: $chat.request,
        axis: .vertical
      ).lineLimit(3...8).textFieldStyle(.plain).focused($focused).onSubmit {
        chat.send(provider, m, choice)
      }
      if !catalogError.isEmpty { Text(catalogError).font(.caption).lineLimit(2) }
      enginePicker
      Divider()
      HStack(spacing: 10) {
        Button {
          context.toggle()
        } label: {
          Image(systemName: "plus.circle").font(.system(size: 17))
        }.help("Add context").popover(isPresented: $context) { ContextPicker(m: m, chat: chat) }
        Picker("Provider", selection: $provider) {
          ForEach(Provider.allCases, id: \.self) { Text($0.rawValue) }
        }.labelsHidden().pickerStyle(.menu).fixedSize().buttonStyle(.automatic).controlSize(.small)
        Menu {
          Button("Ask a question") { chat.rewrite = false }
          Button(chat.quotes.isEmpty ? "Rewrite entire post" : "Edit selection") { chat.rewrite = true }
            .disabled(chat.quotes.first?.range.location == NSNotFound)
        } label: {
          Text(chat.rewrite ? "Rewrite" : "Ask")
        }
        .menuStyle(.borderlessButton).fixedSize().help("Ask or rewrite")
        Spacer()
        if chat.active != nil {
          Button {
            chat.stop()
          } label: {
            Image(systemName: "stop.circle.fill").font(.title2)
          }.help("Stop response")
        } else {
          Button {
            chat.send(provider, m, choice)
          } label: {
            Image(systemName: "arrow.up.circle.fill").font(.system(size: 25)).foregroundStyle(
              chat.canSend ? look.accent : look.subtle)
          }.disabled(!chat.canSend).keyboardShortcut(.return, modifiers: .command).help(
            "Send ⌘Return")
        }
      }
    }.padding(13).background(look.canvas, in: RoundedRectangle(cornerRadius: 14)).overlay(
      RoundedRectangle(cornerRadius: 14).stroke(
        focused ? look.accent.opacity(0.6) : look.text.opacity(0.16))
    )
    .padding(12)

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
      Toggle(
        "Full post",
        isOn: Binding(
          get: { chat.fullOverride ?? m.settings.full }, set: { chat.fullOverride = $0 }))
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
          let posts = try await Task.detached { try Git(site).posts() }.value
          for p in posts where site != m.site || p.path != m.post.path {
            let d = try m.store.draft(site, p.path)
            refs.append(
              Reference(
                site: site, post: d != nil && d?.base != d?.text ? Post(p.path, d!.text) : p))
          }
        } catch { chat.notice = error.localizedDescription }
      }
    }
  }
}
