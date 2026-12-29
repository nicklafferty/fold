import SwiftUI

private extension WritingTask {
  var purpose: String {
    switch self {
    case .general: return "Answer a question about the text"
    case .proof: return "Fix spelling, grammar and punctuation"
    case .edit: return "Cut filler and clarify sentences"
    case .voice: return "Match your writing style"
    case .review: return "Flag gaps, weak claims and repetition"
    case .seo: return "Work on SEO, titles and internal links"
    case .social: return "Adapt a passage for social media"
    }
  }
}

struct GuidancePicker: View {
  let look: Look
  @ObservedObject var chat: Conversation
  var body: some View {
    let tasks = WritingTask.allCases
    let rows = [ChatPicker.Row("Auto","Choose based on your request")] + tasks.map { ChatPicker.Row($0.rawValue,$0.purpose) }
    ChatPicker(look:look,title:"Writing guidance",rows:rows,
      selected:chat.forcedTask.flatMap { tasks.firstIndex(of:$0) }.map { $0+1 } ?? 0,
      width:312,height:400) { i in chat.forcedTask = i == 0 ? nil : tasks[i-1] }
  }
}

struct GuideSummary: View {
  @State private var showGuidance = false
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  let provider: Provider
  let look: Look
  @State var guidance = ""
  @State var details = false
  @State var count: Int?
  @State var included: [String] = []
  @State var omitted: [String] = []
  @State var error = ""
  var key: String {
    [
      provider.rawValue, chat.request, chat.task.rawValue, String(chat.rewrite), String(chat.evalsEnabled),
      String(chat.turns.count), String(chat.active == nil),
      (chat.contextOverride ?? m.settings.passageContext).rawValue, String(chat.wantsVoice(m.settings)),
      chat.refs.map { $0.id }.joined(), chat.quotes.map { $0.id.uuidString }.joined(), m.status,
      String(m.showSettings),
    ].joined(separator: "|")
  }
  func update() {
    do {
      let packet = try chat.build(provider, m, m.settings)
      count =
        provider == .agy
        ? packet.combined.count + WritingRequest.bridge.count
        : packet.system.count + packet.message.count
      guidance = packet.guidance
      included = packet.reasons
      omitted = packet.skipped
      error = ""
    } catch {
      self.error = error.localizedDescription
      guidance = ""
      count = nil
      included = []
      omitted = []
    }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 7) {
      HStack {
        Button { showGuidance.toggle() } label: {
          HStack(spacing:5) {
            Image(systemName:"slider.horizontal.3")
            Text((chat.forcedTask == nil ? "Auto · " : "") + chat.task.rawValue)
            Image(systemName:"chevron.down").font(.system(size:9,weight:.semibold))
          }.foregroundStyle(look.accent).contentShape(Rectangle())
        }.fixedSize().actionPointer()
          .help("Choose which guidance and context Fold sends. Auto follows your request.\n" + chat.task.purpose)
          .popover(isPresented:$showGuidance,arrowEdge:.top) { GuidancePicker(look:look,chat:chat) }
        Spacer()
        Button {
          update()
          details = true
        } label: {
          HStack(spacing: 4) {
            if let count {
              Text("\(count) chars").monospacedDigit()
            } else {
              Text(error.isEmpty ? "Context" : "Check files")
            }
            Image(systemName: "info.circle")
          }
        }.foregroundStyle(error.isEmpty ? look.subtle : Color.orange).popover(isPresented: $details)
        {
          VStack(alignment: .leading, spacing: 12) {
            Text("What goes to " + provider.rawValue).font(.headline)
            Text(m.site.name + " · " + chat.task.rawValue).foregroundStyle(look.accent)
            Text(chat.task.advice).fixedSize(horizontal: false, vertical: true)
            Text(guidance).fixedSize(horizontal: false, vertical: true)
            if !error.isEmpty { Text(error).foregroundStyle(.orange) }
            ScrollView {
              VStack(alignment: .leading, spacing: 9) {
                Text("Writing prompt and current request")
                ForEach(Array(included.enumerated()), id: \.offset) { _, line in
                  Label(line, systemImage: "checkmark").fixedSize(horizontal: false, vertical: true)
                }
                ForEach(Array(omitted.enumerated()), id: \.offset) { _, line in
                  Label(line, systemImage: "minus").foregroundStyle(look.subtle)
                }
              }.frame(maxWidth: .infinity, alignment: .leading)
            }.frame(maxHeight: 176)
            Button("Preview exact request") {
              details = false
              m.settingsTab = .preview
              m.showSettings = true
            }.buttonStyle(.foldSecondary)
          }.padding(18).frame(width: 326)
        }
      }.font(.system(size: 12))
      if chat.task == .seo, let guide = m.settings.files(m.site).first(where: { $0.id == "seo" }),
        m.settings.policy(guide, m.site) == "Off"
      {
        Button("SEO guide available · Review settings") {
          m.settingsTab = .files
          m.showSettings = true
        }.foregroundStyle(look.accent)
      }
      if !chat.request.isEmpty {
        if chat.quotes.isEmpty && (chat.contextOverride ?? m.settings.passageContext) != .full {
          if chat.request.localizedCaseInsensitiveContains("opening")
            || chat.request.localizedCaseInsensitiveContains("intro")
          {
            Button("Add the opening as a quote") { chat.addOpening(m.post) }.foregroundStyle(
              look.accent)
          } else if !chat.evalsEnabled && !chat.rewrite
            && (chat.task != .general
              || chat.request.range(
                of: #"(?i)\b(article|draft|post|this)\b"#, options: .regularExpression) != nil)
          {
            Button("No passage attached · Add article") { chat.contextOverride = .full }
              .foregroundStyle(look.accent)
          }
        } else if chat.quotes.count > 0 && (chat.contextOverride ?? m.settings.passageContext) == .full {
          Button("Working on one passage? Send quotes only") { chat.contextOverride = .selection }
            .foregroundStyle(look.accent)
        }
      }
    }.font(.caption).task(id: key) {
      do { try await Task.sleep(for: .milliseconds(220)) } catch { return }
      update()
    }
  }
}
extension Conversation {
  func addOpening(_ post: Post) {
    let body = post.body as NSString
    guard let start = post.body.firstIndex(where: { !$0.isWhitespace }) else { return }
    let offset = start.utf16Offset(in: post.body)
    let end = body.paragraphRange(for: NSRange(location: offset, length: 0))
    let range = NSRange(location: offset, length: NSMaxRange(end) - offset)
    add(Quote(text: body.substring(with: range), range: range))
  }
  func suggestions(_ audience: Audience) -> [String] {
    if !quotes.isEmpty {
      return [
        quotes.count > 1
          ? "Where do these passages repeat each other?" : "Tighten this passage in my voice.",
        "Check the grammar without changing the meaning.", "Which claims need evidence?",
      ]
    }
    let first: String
    switch audience {
    case .personal: first = "Does the opening sound like me?"
    case .community: first = "Is the next step clear for a new member?"
    case .professional: first = "Which claims need stronger evidence?"
    case .neutral: first = "What is the main point of this draft?"
    }
    return [first, "Where do I lose the reader?", "Tighten the opening in my voice."]
  }
}
