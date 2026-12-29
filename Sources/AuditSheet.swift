import SwiftUI

struct AuditSheet: View {
  @ObservedObject var m: Model
  @ObservedObject var chat: Conversation
  let look: Look
  let provider: Provider
  let choice: EngineChoice
  @Environment(\.dismiss) private var dismiss

  @State private var submission: (id: UUID, session: UUID, notes: String, answers: [Int: String])?

  var body: some View {
    if let turn = chat.turns.last, turn.hasChange, turn.quotes.isEmpty {
      RefreshReview(m: m, turn: turn, look: look)
    } else {
      VStack(spacing: 0) {
        HStack {
          Label("Refresh post", systemImage: "arrow.triangle.2.circlepath").font(.headline)
          Spacer()
          Text(choice.model.isEmpty ? provider.rawValue : choice.label).foregroundStyle(look.subtle)
        }.padding(20)
        Divider()
        if chat.active != nil {
          let drafting = chat.turns.last?.target != nil
          VStack(spacing: 15) {
            RefreshRibbon(look: look).padding(.bottom, 8)
            Text(drafting ? "Preparing edits" : "Auditing your post").font(.title.bold())
            Text(drafting ? "You’ll review each change beside the original." : "Checking headings, structure, quotes and dates.")
              .foregroundStyle(look.subtle)
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let audit = chat.previousAudit, !audit.answer.isEmpty {
          AuditFindings(report: AuditReport(audit.answer), chat: chat, look: look).id(audit.id)
        } else {
          let last = chat.turns.last
          VStack(spacing: 12) {
            Text(last?.complete == true && last?.answer.isEmpty == false ? "No changes suggested" : "Refresh paused").font(.title2.bold())
            Text(last.flatMap { $0.note.isEmpty ? nil : $0.note } ?? "Your draft is unchanged.").textSelection(.enabled)
          }.padding().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        Divider()
        HStack(spacing: 12) {
          if chat.active != nil {
            Spacer()
            Button("Stop") { chat.stop() }.buttonStyle(.foldSecondary)
          } else {
            Button("Close") { dismiss() }.buttonStyle(.foldSecondary)
            Spacer()
            if !chat.notice.isEmpty { Text(chat.notice).foregroundStyle(look.accent) }
            if let submission, let last = chat.turns.last, last.id == submission.id,
               !last.complete || last.answer.isEmpty {
              Button("Back to audit") {
                chat.turns.removeLast()
                chat.auditSession = submission.session
                chat.request = submission.notes
                chat.auditAnswers = submission.answers
                self.submission = nil
              }.buttonStyle(.foldSecondary)
            }
            if let audit = chat.previousAudit, !audit.answer.isEmpty {
              Button("Update audit") { submit(audit, draft: false) }.buttonStyle(.foldSecondary)
              Button("Prepare edits") { submit(audit, draft: true) }.buttonStyle(.foldPrimary)
            }
          }
        }.padding(18)
      }
      .frame(width: min(1000, (NSScreen.main?.visibleFrame.width ?? 1100) - 80),
             height: min(720, (NSScreen.main?.visibleFrame.height ?? 840) - 120))
      .background(look.canvas).foregroundStyle(look.text)
      .interactiveDismissDisabled(chat.active != nil)
    }
  }

  private func submit(_ audit: Turn, draft: Bool) {
    let notes = chat.request
    chat.request = AuditReport(audit.answer).response(chat.auditAnswers, notes: notes)
    chat.rewrite = draft
    chat.send(provider, m, choice)
    if chat.active == nil {
      chat.request = notes
      chat.rewrite = false
    } else if let id = chat.turns.last?.id, let session = audit.audit?.session {
      submission = (id, session, notes, chat.auditAnswers)
      chat.auditAnswers = [:]
    }
  }
}

private struct RefreshRibbon: View {
  let look: Look
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let icon = FoldIcon(rawValue: look.rawValue) ?? .midnight
    let ribbon = Image(decorative: icon.image(288, tile: false), scale: 3)
    Group {
      if reduceMotion {
        ribbon
      } else {
        // Keep the silhouette visible while the color rises, holds, then fades.
        ribbon.opacity(0.22).overlay {
          ribbon.keyframeAnimator(initialValue: 0.0, repeating: true) { mark, phase in
            let edge = 1.15 - 1.4 * min(1, phase / 0.72)
            mark.mask {
              LinearGradient(colors: [.clear, .white],
                             startPoint: UnitPoint(x: 0, y: edge),
                             endPoint: UnitPoint(x: 0.02, y: edge + 0.16))
            }
            .opacity(min(1, (1 - phase) / 0.18))
          } keyframes: { _ in
            LinearKeyframe(1.0, duration: 3.2)
          }
        }
      }
    }
    .frame(width: 96, height: 96)
    .accessibilityHidden(true)
  }
}

private struct AuditFindings: View {
  let report: AuditReport
  @ObservedObject var chat: Conversation
  let look: Look

  private func formatted(_ line: String) -> Text {
    let value = line.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
    guard let text = try? AttributedString(markdown: value, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))
    else { return Text(verbatim: value) }
    return Text(text)
  }

  var body: some View {
    HStack(spacing: 0) {
      ScrollView {
        VStack(alignment: .leading, spacing: 12) {
          Text("Post audit").font(.title.bold())
          ForEach(report.findings.indices, id: \.self) { i in
            let line = report.findings[i]
            let heading = line.hasPrefix("#") || (line.hasPrefix("**") && line.hasSuffix("**"))
            formatted(line).font(heading ? .system(size: 17, weight: .semibold) : .system(size: 15))
              .foregroundStyle(heading ? look.accent : look.text)
              .lineSpacing(4).padding(.top, heading ? 8 : 0)
          }
        }.textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(26)
      }
      Divider()
      ScrollView {
        VStack(alignment: .leading, spacing: 14) {
          Text(report.questions.isEmpty ? "Add context" : "Questions for you").font(.title2.bold())
          Text("Answer what you can. Unverified claims stay unchanged.").foregroundStyle(look.subtle)
          ForEach(report.questions.indices, id: \.self) { i in
            formatted(report.questions[i]).font(.system(size: 14, weight: .medium)).lineSpacing(3)
            field("Your answer", Binding(get: { chat.auditAnswers[i] ?? "" }, set: { chat.auditAnswers[i] = $0 }))
          }
          Text("Notes and sources").font(.headline).padding(.top, 6)
          field("Add a goal, fact or dated source…", $chat.request)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
      }.frame(width: min(390, (NSScreen.main?.visibleFrame.width ?? 1100) * 0.4)).background(look.rail)
    }
  }

  private func field(_ label: String, _ value: Binding<String>) -> some View {
    TextField(label, text: value, axis: .vertical).textFieldStyle(.plain).lineLimit(2...8)
      .padding(11).background(look.canvas, in: RoundedRectangle(cornerRadius: 9))
      .overlay(RoundedRectangle(cornerRadius: 9).stroke(look.subtle.opacity(0.25)))
  }
}
