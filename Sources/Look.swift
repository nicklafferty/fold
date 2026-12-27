import SwiftUI

enum Look: String, CaseIterable {
  case paper = "Paper"
  case studio = "Studio"
  case midnight = "Midnight"
  func tone(_ paper: Int, _ studio: Int, _ night: Int) -> Color {
    let n = self == .paper ? paper : self == .studio ? studio : night
    return Color(
      red: Double(n >> 16) / 255, green: Double(n >> 8 & 255) / 255, blue: Double(n & 255) / 255)
  }
  var canvas: Color { tone(0xFFFEF9, 0xFFFFFF, 0x1B1C22) }
  var rail: Color { tone(0xF5F2EA, 0xFAFAFA, 0x15161A) }
  var selection: Color { tone(0xE9E4D8, 0xECEEF1, 0x2D2F3A) }
  var accent: Color { tone(0x994426, 0x2054BA, 0xBBB3FF) }
  var text: Color { tone(0x2B2822, 0x18181A, 0xE9E8F0) }
  var subtle: Color { tone(0x706B60, 0x62636A, 0xACADBD) }
  var font: NSFont {
    switch self {
    case .paper: return NSFont(name: "Georgia", size: 18) ?? face(18)
    case .studio: return face(16.5)
    case .midnight: return NSFont.monospacedSystemFont(ofSize: 15, weight: .regular)
    }
  }
  var headline: Font {
    switch self {
    case .paper: return .custom("Baskerville-SemiBold", size: 39)
    case .studio: return .custom("InterVariable", size: 32).weight(.semibold)
    case .midnight: return .system(size: 27, weight: .semibold, design: .monospaced)
    }
  }
}

struct Bookplate: View {
  let color: Color
  var body: some View {
    if let mark = Self.mark {
      Image(nsImage: mark).resizable().interpolation(.high).frame(width: 23, height: 23)
        .accessibilityHidden(true)
    } else {
      Text("F").font(.headline).foregroundStyle(color)
    }
  }
  static let mark: NSImage? = {
    let url =
      Bundle.main.url(forResource: "FolioMark", withExtension: "png")
      ?? URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent(
        "Resources/FolioMark.png")
    return NSImage(contentsOf: url)
  }()
}

extension Post {
  var displayDate: String {
    let parts = date.split(separator: "-")
    guard parts.count == 3, let month = Int(parts[1]), (1...12).contains(month),
      let day = Int(parts[2])
    else { return date }
    return Calendar.current.shortMonthSymbols[month - 1] + " " + String(day) + ", " + parts[0]
  }
}
