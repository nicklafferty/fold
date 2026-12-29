import SwiftUI

struct ProviderMark: View {
  let provider: Provider
  var size: CGFloat = 16
  private static let images: [Provider: NSImage] = {
    var marks = [Provider: NSImage]()
    for item in Provider.allCases {
      if let url = Bundle.main.url(forResource: item.command, withExtension: "svg"),
        let image = NSImage(contentsOf: url) { marks[item] = image }
    }
    return marks
  }()
  var body: some View {
    Group {
      if provider == .agy {
        Image(systemName: "sparkle").resizable().scaledToFit()
          .foregroundStyle(LinearGradient(colors: [Color(red:0.25,green:0.54,blue:1), .indigo],
            startPoint:.topLeading,endPoint:.bottomTrailing))
      } else if let image = Self.images[provider] {
        Image(nsImage: image).renderingMode(provider == .codex ? .template : .original)
          .resizable().scaledToFit()
      } else { Image(systemName: "sparkles") }
    }.frame(width: size, height: size).accessibilityHidden(true)
  }
}

struct ModelMenu: View {
  let look: Look
  let provider: Provider
  let engines: [EngineInfo]
  let choice: EngineChoice
  let providers: Bool
  let selectProvider: (Provider) -> Void
  let selectModel: (EngineChoice) -> Void
  let more: () -> Void
  @State private var cursor: Int?
  @FocusState private var focused: Bool
  @Environment(\.dismiss) private var dismiss
  private var items: [Provider] { Provider.allCases }
  private var count: Int { providers ? items.count : engines.count + 1 }
  private var selected: Int {
    if providers { return items.firstIndex(of: provider) ?? 0 }
    if let index = engines.firstIndex(where: { $0.id == choice.model || $0.variants.values.contains(choice.model) }) {
      return index + 1
    }
    return 0
  }
  private func pick(_ i: Int) {
    dismiss()
    if providers { selectProvider(items[i]) }
    else { selectModel(i == 0 ? EngineChoice() : engines[i-1].choice()) }
  }
  private func row(_ i: Int) -> some View {
    let item = providers ? items[i] : provider
    let saved = providers ? EngineChoice.saved(item) : choice
    let name = providers ? item.rawValue : (i == 0 ? "Automatic" : engines[i-1].title)
    let subtitle = item == provider ? engines.first(where: { $0.isDefault })?.title : nil
    return Button { pick(i) } label: {
      HStack(spacing: 11) {
        if providers { ProviderMark(provider: item, size: 21) }
        VStack(alignment: .leading, spacing: 2) {
          Text(name).font(.system(size: 13, weight: i == selected ? .semibold : .regular))
          if providers {
            Text(saved.model.isEmpty ? subtitle ?? "Automatic" : saved.title)
              .font(.caption).foregroundStyle(look.subtle)
          } else if i == 0 {
            Text(subtitle.map { "Default · " + $0 } ?? "Chosen by " + provider.rawValue)
              .font(.caption).foregroundStyle(look.subtle)
          }
        }
        Spacer(minLength: 4)
        if !providers && i > 0 && engines[i-1].isDefault {
          Text("Default").font(.caption).foregroundStyle(look.subtle)
        }
        if selected == i {
          Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(look.accent)
        }
      }.padding(.horizontal, 10).padding(.vertical, providers ? 9 : 7)
        .background(cursor == i ? look.selection : selected == i ? look.accent.opacity(0.09) : .clear,
                    in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }.accessibilityAddTraits(i == selected ? .isSelected : [])
      .onHover { inside in if inside { cursor = i } else if cursor == i { cursor = nil } }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 7) {
        if !providers { ProviderMark(provider: provider, size: 14) }
        Text(providers ? "Chat provider" : provider.rawValue + " models")
          .font(.system(size: 12, weight: .semibold))
      }.foregroundStyle(look.subtle).padding(.horizontal, 10).padding(.vertical, 6)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { i in row(i).id(i) }
          }
        }.scrollBounceBehavior(.basedOnSize).frame(height: providers ? 154 : min(340, 50 + CGFloat(engines.count) * 32))
          .focusable().focusEffectDisabled().focused($focused)
          .onAppear { focused = true; proxy.scrollTo(selected) }
          .onKeyPress(.downArrow) { cursor = min(count - 1, (cursor ?? selected) + 1); proxy.scrollTo(cursor!); return .handled }
          .onKeyPress(.upArrow) { cursor = max(0, (cursor ?? selected) - 1); proxy.scrollTo(cursor!); return .handled }
          .onKeyPress(.return) { pick(cursor ?? selected); return .handled }
          .onKeyPress(.escape) { dismiss(); return .handled }
      }
      Divider()
      Button { dismiss(); more() } label: {
        Label(providers ? "Manage models…" : "Refresh models", systemImage: providers ? "gearshape" : "arrow.clockwise")
          .font(.system(size: 12, weight: .medium)).foregroundStyle(look.accent)
          .frame(maxWidth: .infinity, alignment: .leading).padding(9).contentShape(Rectangle())
      }
    }.buttonStyle(.plain).foregroundStyle(look.text).padding(7).frame(width: providers ? 224 : 260)
      .background(look.canvas)
  }
}
