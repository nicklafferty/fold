import SwiftUI

enum HighlightPalette: String, CaseIterable {
  case fold = "Fold"
  case snow = "Snowy Timber"
  case beach = "Beach Umbrella"
  case twilight = "Twilight"
  case citrus = "Citrus"

  // In Mark order: long sentences, passive voice, adverbs, filler, AI tells.
  var colors: [Int] {
    switch self {
    case .fold: return [0xFFBA54, 0x6BE7B7, 0x83CAFF, 0xF3A1F5, 0xFF9292]
    case .snow: return [0xC2B29B, 0x4C6158, 0xE1DACA, 0x6A5746, 0xAB7969]
    case .beach: return [0xEFD47B, 0x71B1BA, 0xEEB57E, 0xE47D5E, 0xBCA1E7]
    case .twilight: return [0xAC98F3, 0x83D3E1, 0xE8B4DD, 0x6487CC, 0xFFB685]
    case .citrus: return [0xD4E968, 0x27835C, 0xFFAE55, 0xEE7167, 0xBDB1F6]
    }
  }
}

struct HighlightStyle: Codable, Equatable {
  static let key = "fold.highlights.v1"
  var colors = HighlightPalette.fold.colors
  var hidden = Set<Int>()
  var custom: [Int]?
  var keptPhrases: Set<String>?
  var customPhrases: Set<String>?

  mutating func setKept(_ phrase: String, _ keep: Bool) {
    var kept = keptPhrases ?? []
    if keep { kept.insert(phrase) } else { kept.remove(phrase) }
    keptPhrases = kept.isEmpty ? nil : kept
  }

  mutating func setCustom(_ phrase: String, _ add: Bool) {
    var custom = customPhrases ?? []
    if add { custom.insert(phrase) } else { custom.remove(phrase) }
    customPhrases = custom.isEmpty ? nil : custom
    setKept(phrase, false)
  }

  static func load(_ defaults: UserDefaults = .standard) -> Self {
    guard let data = defaults.data(forKey: key),
      var style = try? JSONDecoder().decode(Self.self, from: data) else { return Self() }
    func migrate(_ colors: [Int]) -> [Int] {
      guard colors.count == Mark.tells.rawValue else { return colors }
      return HighlightPalette.allCases.first { Array($0.colors.dropLast()) == colors }?.colors
        ?? colors + [HighlightPalette.fold.colors[Mark.tells.rawValue]]
    }
    style.colors = migrate(style.colors)
    style.custom = style.custom.map(migrate)
    guard [style.colors, style.custom].compactMap({ $0 }).allSatisfy({ values in
        values.count == Mark.allCases.count && values.allSatisfy { (0...0xFFFFFF).contains($0) }
      })
    else { return Self() }
    return style
  }
  func save(_ defaults: UserDefaults = .standard) {
    defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
  }
  func shows(_ mark: Mark) -> Bool { !hidden.contains(mark.rawValue) }
  static func paint(_ hex: Int) -> NSColor {
    NSColor(
      srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat(hex >> 8 & 255) / 255,
      blue: CGFloat(hex & 255) / 255, alpha: 1)
  }
  func color(_ mark: Mark) -> NSColor { Self.paint(colors[mark.rawValue]) }
  mutating func set(_ color: NSColor, for mark: Mark) {
    guard let rgb = color.usingColorSpace(.sRGB) else { return }
    func byte(_ c: CGFloat) -> Int { Int((min(1, max(0, c)) * 255).rounded()) }
    colors[mark.rawValue] =
      byte(rgb.redComponent) << 16 | byte(rgb.greenComponent) << 8 | byte(rgb.blueComponent)
    custom = colors
  }
  func ink(_ mark: Mark) -> NSColor {
    let c = color(mark)
    func linear(_ v: CGFloat) -> CGFloat {
      v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
    }
    let light =
      0.2126 * linear(c.redComponent) + 0.7152 * linear(c.greenComponent) + 0.0722
      * linear(c.blueComponent)
    if light < 0.179 { return .white }
    return NSColor(white: light < 0.21 ? 0 : 0.07, alpha: 1)
  }
  func tint(_ look: Look) -> NSColor {
    color(.long).withAlphaComponent(look == .midnight ? 0.20 : 0.32)
  }
}

struct HighlightSettings: View {
  @Binding var style: HighlightStyle
  let look: Look
  let model: Model
  var postPhrases: () -> Set<String> = { [] }
  @State private var current = Set<String>()
  @State private var managing = false
  static let sample =
    "In conclusion, the draft was written in a rush, so I quickly cut a little bit of it to make it fit on one page."
  static let analysis = Analysis(sample)
  var preview: AttributedString {
    var text = AttributedString(Self.sample)
    var sample = Self.analysis
    sample.filterTells(in: Self.sample, keeping: style.keptPhrases, custom: style.customPhrases)
    for mark in Mark.allCases where style.shows(mark) {
      for span in sample.marks[mark] ?? [] {
        guard let range = Range(span, in: Self.sample), let r = Range(range, in: text) else {
          continue
        }
        if mark == .long {
          text[r].backgroundColor = Color(nsColor: style.tint(look))
          text[r].underlineStyle = Text.LineStyle(
            pattern: .solid, color: Color(nsColor: style.color(mark)))
        } else {
          text[r].backgroundColor = Color(nsColor: style.color(mark))
          text[r].foregroundColor = Color(nsColor: style.ink(mark))
        }
      }
    }
    return text
  }
  func swatch(_ name: String, _ values: [Int]) -> some View {
    let selected = style.colors == values
    return Button {
      style.colors = values
    } label: {
      VStack(spacing: 6) {
        HStack(spacing: 0) {
          ForEach(values.indices, id: \.self) { i in Color(nsColor: HighlightStyle.paint(values[i]))
          }
        }.frame(height: 26).clipShape(RoundedRectangle(cornerRadius: 5)).padding(4)
          .overlay(
            RoundedRectangle(cornerRadius: 8).stroke(selected ? look.accent : .clear, lineWidth: 2))
        Text(name).font(.caption).foregroundStyle(selected ? look.text : look.subtle).lineLimit(1)
          .minimumScaleFactor(0.85)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).accessibilityLabel(name).accessibilityAddTraits(
      selected ? .isSelected : [])
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 18) {
      Text(preview).font(Font(look.font)).lineSpacing(6).frame(
        maxWidth: .infinity, alignment: .leading
      )
      .padding(16).background(look.rail, in: RoundedRectangle(cornerRadius: 10))
      HStack(spacing: 8) {
        ForEach(HighlightPalette.allCases, id: \.self) { swatch($0.rawValue, $0.colors) }
        if let custom = style.custom,
          !HighlightPalette.allCases.contains(where: { $0.colors == custom })
        {
          swatch("Custom", custom)
        }
      }
      VStack(spacing: 0) {
        ForEach(Mark.allCases, id: \.self) { mark in
          HStack(spacing: 14) {
            Text(mark.name)
            if mark == .tells {
              Button("Manage phrases…") {
                current = postPhrases()
                managing = true
              }.buttonStyle(.foldSecondary)
                .sheet(isPresented: $managing) { TellPreferences(style: $style, look: look, current: current, model: model) }
            }
            if mark == .long { Text("25+ words").font(.callout).foregroundStyle(look.subtle) }
            Spacer()
            Toggle(
              mark.name,
              isOn: Binding(
                get: { style.shows(mark) },
                set: { value in
                  if value {
                    style.hidden.remove(mark.rawValue)
                  } else {
                    style.hidden.insert(mark.rawValue)
                  }
                })
            ).labelsHidden().toggleStyle(.switch).controlSize(.small)
          }.frame(height: 40)
          if mark != .tells { Divider() }
        }
      }
      Spacer(minLength: 0)
    }
  }
}

struct TellPreferences: View {
  @Binding var style: HighlightStyle
  let look: Look
  @Environment(\.dismiss) private var dismiss
  var current = Set<String>()
  var model: Model?
  @State private var showingLearned = false
  @State private var query = ""
  @State private var tab = Tab.common
  private enum Tab: String, CaseIterable {
    case common = "Common phrases", custom = "My phrases", kept = "Always keep"
  }

  private var key: String { VoiceCleanup.phrase(query) }
  private var rows: [String] {
    let phrases: [String]
    switch tab {
    case .common: phrases = current.sorted() + VoiceCleanup.commonPhrases.filter { !current.contains($0) }
    case .custom: phrases = (style.customPhrases ?? []).sorted()
    case .kept: phrases = (style.keptPhrases ?? []).sorted()
    }
    return key.isEmpty ? phrases : phrases.filter { $0.contains(key) }
  }
  private var canAdd: Bool {
    guard tab != .common, !key.isEmpty, key.count <= 120,
          !key.contains(where: \.isNewline), !rows.contains(key) else { return false }
    return tab == .kept || !VoiceCleanup.commonPhrases.contains(key)
  }
  private func add() {
    guard canAdd else { return }
    if tab == .kept { style.setKept(key, true) }
    else { style.setCustom(key, true) }
    query = ""
  }
  private func enabled(_ phrase: String) -> Binding<Bool> {
    Binding(get: { style.keptPhrases?.contains(phrase) != true },
            set: { style.setKept(phrase, !$0) })
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack {
        Text("AI tells").font(.title2.bold())
        Spacer()
        Button("What Fold has learned") { showingLearned = true }
          .buttonStyle(.foldSecondary)
          .sheet(isPresented: $showingLearned) {
            if let model { LearnedHistory(model: model, look: look, style: $style) }
          }
        Button("Done") { dismiss() }.buttonStyle(.foldSecondary).keyboardShortcut(.cancelAction)
      }
      Picker("Phrases", selection: $tab) {
        ForEach(Tab.allCases, id: \.self) { Text($0.rawValue).tag($0) }
      }.pickerStyle(.segmented).labelsHidden().onChange(of: tab) { query = "" }
      Group {
        switch tab {
        case .common: Text("Turn off a phrase to always keep it. Fold skips named sources like “Profound’s research shows” automatically.")
        case .custom: Text("Add a word or phrase to flag for review. You decide how to rewrite it.")
        case .kept: Text("Fold skips these exact matches. Remove a phrase to let Fold check it again.")
        }
      }.foregroundStyle(look.subtle).frame(height: 40, alignment: .topLeading)
      HStack {
        TextField(tab == .common ? "Search common phrases" : "Type a phrase", text: $query)
          .onSubmit { add() }
        if tab != .common {
          Button(tab == .custom ? "Add phrase" : "Always keep", action: add)
            .buttonStyle(.foldPrimary).disabled(!canAdd)
        }
      }
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if rows.isEmpty {
            Text(key.count > 120 ? "Use up to 120 characters." :
              tab == .common ? "No results. Use My phrases to add a check or Always keep to skip a match." :
              tab == .custom && VoiceCleanup.commonPhrases.contains(key) ? "Already in Common phrases." :
              key.isEmpty ? "No phrases added yet." : "Press Return to add this phrase.")
              .foregroundStyle(look.subtle).padding(12)
          }
          ForEach(rows, id: \.self) { phrase in
            HStack {
              Text(phrase)
              Spacer()
              if tab == .common && current.contains(phrase) {
                Text("In this post").font(.caption).foregroundStyle(look.subtle)
              }
              if tab != .kept {
                Toggle("Flag “\(phrase)”", isOn: enabled(phrase)).labelsHidden().toggleStyle(.switch).controlSize(.small)
              }
              if tab != .common {
                Button(tab == .kept ? "Check again" : "Remove") {
                  if tab == .kept { style.setKept(phrase, false) }
                  else { style.setCustom(phrase, false) }
                }.buttonStyle(.foldSecondary)
              }
            }.frame(minHeight: 42).padding(.horizontal, 12)
            Divider()
          }
        }
      }.background(look.rail, in: RoundedRectangle(cornerRadius: 10))
      Text("Applies to all sites on this Mac. Capitalization doesn’t matter.")
        .font(.callout).foregroundStyle(look.subtle)
    }.padding(24).frame(width: 510, height: 490).foregroundStyle(look.text).background(look.canvas)
  }
}
