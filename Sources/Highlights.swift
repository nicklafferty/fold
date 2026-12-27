import SwiftUI

enum HighlightPalette: String, CaseIterable {
  case fold = "Fold"
  case snow = "Snowy Timber"
  case beach = "Beach Umbrella"
  case twilight = "Twilight"
  case citrus = "Citrus"

  // In Mark order: long sentences, passive voice, adverbs, filler.
  var colors: [Int] {
    switch self {
    case .fold: return [0xFFBA54, 0x6BE7B7, 0x83CAFF, 0xF3A1F5]
    case .snow: return [0xC2B29B, 0x4C6158, 0xE1DACA, 0x6A5746]
    case .beach: return [0xEFD47B, 0x71B1BA, 0xEEB57E, 0xE47D5E]
    case .twilight: return [0xAC98F3, 0x83D3E1, 0xE8B4DD, 0x6487CC]
    case .citrus: return [0xD4E968, 0x27835C, 0xFFAE55, 0xEE7167]
    }
  }
}

struct HighlightStyle: Codable, Equatable {
  static let key = "fold.highlights.v1"
  var colors = HighlightPalette.fold.colors
  var hidden = Set<Int>()
  var custom: [Int]?
  static func load(_ defaults: UserDefaults = .standard) -> Self {
    guard let data = defaults.data(forKey: key),
      let style = try? JSONDecoder().decode(Self.self, from: data),
      [style.colors, style.custom].compactMap({ $0 }).allSatisfy({ values in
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
  static let sample =
    "The first draft was written in a hurry, so I quickly cut the parts that felt a little bit too long and sent it to my editor."
  static let analysis = Analysis(sample)
  var preview: AttributedString {
    var text = AttributedString(Self.sample)
    for mark in Mark.allCases where style.shows(mark) {
      for span in Self.analysis.marks[mark] ?? [] {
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
            if mark == .long { Text("25+ words").font(.callout).foregroundStyle(look.subtle) }
            Spacer()
            ColorPicker(
              mark.name + " color",
              selection: Binding(
                get: { Color(nsColor: style.color(mark)) },
                set: { style.set(NSColor($0), for: mark) }), supportsOpacity: false
            ).labelsHidden().help("Change color")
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
          }.frame(height: 46)
          if mark != .filler { Divider() }
        }
      }
      Spacer(minLength: 0)
    }
  }
}
