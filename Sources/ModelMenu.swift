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
  private var items: [Provider] { Provider.allCases }
  private var count: Int { providers ? items.count : engines.count + 1 }
  private var selected: Int {
    if providers { return items.firstIndex(of: provider) ?? 0 }
    if let index = engines.firstIndex(where: { $0.id == choice.model || $0.variants.values.contains(choice.model) }) {
      return index + 1
    }
    return 0
  }
  var body: some View {
    let defaultName = engines.first(where: { $0.isDefault })?.title
    let rows = (0..<count).map { i -> ChatPicker.Row in
      if providers {
        let item = items[i]
        let saved = EngineChoice.saved(item)
        let fallback = item == provider ? defaultName : nil
        return .init(item.rawValue, saved.model.isEmpty ? fallback ?? "Automatic" : saved.title, icon:item)
      }
      if i == 0 { return .init("Automatic", defaultName.map { "Default · " + $0 } ?? "Chosen by " + provider.rawValue) }
      return .init(engines[i-1].title, isDefault:engines[i-1].isDefault)
    }
    ChatPicker(look:look, title:providers ? "Chat provider" : provider.rawValue + " models",
      icon:providers ? nil : provider, rows:rows, selected:selected, width:providers ? 224 : 260,
      height:providers ? 154 : min(340, 50 + CGFloat(engines.count) * 32), more:more) { i in
      if providers { selectProvider(items[i]) }
      else { selectModel(i == 0 ? EngineChoice() : engines[i-1].choice()) }
    }
  }
}

struct EffortMenu: View {
  let look: Look
  let provider: Provider
  let engine: EngineInfo
  let choice: EngineChoice
  let choose: (EngineChoice) -> Void
  var body: some View {
    let levels = engine.effortOptions
    let rows = levels.map { level in
      level.isEmpty ? ChatPicker.Row("Automatic", "Use the model’s default effort")
        : ChatPicker.Row(level == "xhigh" ? "Extra high" : level.capitalized)
    }
    ChatPicker(look:look,title:provider.rawValue + " effort",icon:provider,rows:rows,
      selected:levels.firstIndex(of:choice.effort) ?? 0,width:260,
      height:min(340,CGFloat(levels.count)*32 + (engine.variants.isEmpty ? 18 : 0))) { i in
      choose(engine.choice(levels[i]))
    }
  }
}

struct ChatPicker: View {
  struct Row {
    let title: String
    let detail: String?
    let icon: Provider?
    let isDefault: Bool
    init(_ title:String, _ detail:String? = nil, icon:Provider? = nil, isDefault:Bool = false) {
      self.title = title
      self.detail = detail
      self.icon = icon
      self.isDefault = isDefault
    }
  }
  let look: Look
  let title: String
  var icon: Provider? = nil
  let rows: [Row]
  let selected: Int
  let width, height: CGFloat
  var more: (() -> Void)? = nil
  let select: (Int) -> Void
  @State private var cursor: Int?
  @FocusState private var focused: Bool
  @Environment(\.dismiss) private var dismiss
  private var count: Int { rows.count }
  private func pick(_ i:Int) {
    guard rows.indices.contains(i) else { return }
    dismiss()
    select(i)
  }
  private func row(_ i:Int) -> some View {
    let item = rows[i]
    return Button { pick(i) } label: {
      HStack(spacing: 11) {
        if let icon = item.icon { ProviderMark(provider: icon, size: 21) }
        VStack(alignment: .leading, spacing: 2) {
          Text(item.title).font(.system(size: 13, weight: i == selected ? .semibold : .regular))
          if let detail = item.detail {
            Text(detail).font(.caption).foregroundStyle(look.subtle).fixedSize(horizontal:false,vertical:true)
          }
        }
        Spacer(minLength: 4)
        if item.isDefault {
          Text("Default").font(.caption).foregroundStyle(look.subtle)
        }
        if selected == i {
          Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(look.accent)
        }
      }.padding(.horizontal, 10).padding(.vertical, item.icon != nil ? 9 : 7)
        .background(cursor == i ? look.selection : selected == i ? look.accent.opacity(0.09) : .clear,
                    in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }.accessibilityAddTraits(i == selected ? .isSelected : [])
      .onHover { inside in if inside { cursor = i } else if cursor == i { cursor = nil } }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 7) {
        if let icon { ProviderMark(provider: icon, size: 14) }
        Text(title)
          .font(.system(size: 12, weight: .semibold))
      }.foregroundStyle(look.subtle).padding(.horizontal, 10).padding(.vertical, 6)
      ScrollViewReader { proxy in
        ScrollView {
          VStack(spacing: 2) {
            ForEach(0..<count, id: \.self) { i in row(i).id(i) }
          }
        }.scrollBounceBehavior(.basedOnSize).frame(height: height)
          .focusable().focusEffectDisabled().focused($focused)
          .onAppear { focused = true; proxy.scrollTo(selected) }
          .onKeyPress(.downArrow) { cursor = min(count - 1, (cursor ?? selected) + 1); proxy.scrollTo(cursor!); return .handled }
          .onKeyPress(.upArrow) { cursor = max(0, (cursor ?? selected) - 1); proxy.scrollTo(cursor!); return .handled }
          .onKeyPress(.return) { pick(cursor ?? selected); return .handled }
          .onKeyPress(.escape) { dismiss(); return .handled }
      }
      if let more {
        Divider()
        Button { dismiss(); more() } label: {
          Label(icon == nil ? "Manage models…" : "Refresh models", systemImage: icon == nil ? "gearshape" : "arrow.clockwise")
            .font(.system(size: 12, weight: .medium)).foregroundStyle(look.accent)
            .frame(maxWidth: .infinity, alignment: .leading).padding(9).contentShape(Rectangle())
        }
      }
    }.buttonStyle(.plain).foregroundStyle(look.text).padding(7).frame(width: width)
      .background(look.canvas)
  }
}
