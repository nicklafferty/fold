import SwiftUI

// All examples are built in. Practice never edits the user's draft or contacts a provider.
struct WelcomeExamples: View {
  let look: Look
  let eval: Bool
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State var accepted = false
  @State var selected: Int?
  @State var blind = false
  @State private var order = [0, 1, 2]
  private let versions: [(provider: Provider, name: String, text: String)] = [
    (.claude, "Opus 5.6", "I checked 48 pages. Eleven had no links pointing to them."),
    (.agy, "Neon", "Eleven of the 48 pages I checked had no incoming links."),
    (.codex, "Astra 6.3", "I found 11 pages with no incoming links out of 48 I checked.")
  ]
  var body: some View {
    VStack(spacing: 18) {
      Text(eval ? "Which rewrite sounds like you?" : "Edit one line in Split")
        .font(.custom("InterVariable", size: 30).weight(.semibold))
      Text(eval ? "Compare multiple AI responses at once and pick your favorite." :
        "Ask AI to make the line shorter. Accept the edit to update the preview.")
        .foregroundStyle(look.subtle)
      if eval {
        Toggle("Blind comparison", isOn: $blind)
          .toggleStyle(FoldToggle(isSwitch: true)).controlSize(.small).font(.body)
          .help("Hide the model names until you pick a rewrite.")
          .onChange(of: blind) {
            selected = nil
            order = blind ? versions.indices.shuffled() : Array(versions.indices)
          }
      }
      HStack(alignment: .top, spacing: 0) {
        if eval {
          ForEach(versions.indices, id: \.self) { i in
            let version = versions[order[i]]
            let letter = ["A", "B", "C"][i]
            if i > 0 { Divider() }
            Button { selected = i } label: {
              VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                  if !blind || selected != nil {
                    ProviderMark(provider: version.provider, size: 18)
                    Text(version.name)
                  } else {
                    Text(letter)
                  }
                }.font(.headline).foregroundStyle(look.accent).frame(height: 20)
                Text(version.text).font(.system(size: 15)).lineSpacing(4)
                Spacer()
                Text(selected == i ? "✓ Your pick" : "Pick " + (blind && selected == nil ? letter : version.name))
                  .font(.headline).foregroundStyle(look.accent)
              }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                .background(selected == i ? look.selection : .clear).contentShape(Rectangle())
            }.buttonStyle(.plain)
          }
        } else {
          VStack(alignment: .leading, spacing: 12) {
            Text("Write").font(.system(size: 16, weight: .semibold)).foregroundStyle(look.accent)
            if !accepted {
              Text("I was able to check 48 pages.").strikethrough().foregroundStyle(.pink)
            }
            Text("I checked 48 pages.").foregroundStyle(accepted ? look.text : .green)
            Spacer()
            Button(accepted ? "Undo" : "Accept") { accepted.toggle() }.buttonStyle(.foldPrimary)
          }.padding(20).frame(maxWidth:.infinity, alignment:.leading)
          Divider()
          VStack(alignment: .leading, spacing: 12) {
            Text("Preview").font(.system(size: 16, weight: .semibold)).foregroundStyle(look.accent)
            Text(accepted ? "I checked 48 pages." : "I was able to check 48 pages.")
          }.padding(20).frame(maxWidth:.infinity, alignment:.leading)
        }
      }.animation(reduceMotion ? nil : .smooth(duration: 0.32), value: accepted)
        .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: selected)
        .font(eval ? .body : .system(size: 18)).multilineTextAlignment(.leading).frame(height: 210)
        .background(look.canvas, in: RoundedRectangle(cornerRadius: 14))
    }.frame(width: min(eval ? 750 : 660, (NSScreen.main?.visibleFrame.width ?? 1200) - 130))
  }
}

struct WritingChart: View {
  let look: Look
  let counts: [Int]
  @State private var revealed = false
  @Environment(\.accessibilityReduceMotion) var reduce
  var body: some View {
    let peak = max(1, counts.max() ?? 0)
    HStack(alignment: .bottom, spacing: 5) {
      ForEach(counts.indices, id: \.self) { i in
        let ratio = Double(counts[i]) / Double(peak)
        RoundedRectangle(cornerRadius: 3).fill(look.accent.opacity(0.25 + 0.75 * ratio))
          .frame(height: 4 + (revealed || reduce ? 82 * ratio : 0))
          .animation(reduce ? nil : .easeOut(duration: 0.46).delay(Double(i) * 0.013), value: revealed)
          .help("\(counts[i]) words")
      }
    }.frame(width: min(440, CGFloat(counts.count) * 21), height: 88, alignment:.bottom)
      .onAppear { revealed = true }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Word counts for the first \(counts.count) files, up to \(peak) words each")
  }
}
