import SwiftUI

struct ThemeChoices: View {
  static let themes: [Look] = [.midnight, .paper, .studio]
  let current: Look
  var cursor: Int?
  let choose: (Look) -> Void

  var body: some View {
    HStack(spacing: 12) {
      ForEach(Self.themes.indices, id: \.self) { index in
        let theme = Self.themes[index]
        let selected = current == theme
        Button {
          choose(theme)
        } label: {
          VStack(alignment: .leading, spacing: 10) {
            HStack {
              Text("Aa").font(Font(NSFontManager.shared.convert(theme.font, toSize: 28)))
              Spacer()
              if selected { Image(systemName: "checkmark.circle.fill") }
            }.foregroundStyle(theme.accent)
            Text(theme.rawValue).font(Font(theme.font)).foregroundStyle(theme.text)
          }.padding(16).frame(maxWidth: .infinity)
            .background(theme.canvas, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
              RoundedRectangle(cornerRadius: 10).strokeBorder(
                cursor == index || (cursor == nil && selected)
                  ? current.accent : current.subtle.opacity(0.38),
                lineWidth: cursor == index || (cursor == nil && selected) ? 2 : 1)
            )
            .contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(theme.rawValue)
          .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
  }
}

struct AppearancePage: View {
  @Binding var look: Look
  @AppStorage("fold.dockIcon") private var dockIcon = FoldIcon.midnight
  private static let previews = FoldIcon.allCases.map {
    NSImage(cgImage: $0.image(192), size: NSSize(width: 96, height: 96))
  }
  var body: some View {
    Text("Editor theme").font(.headline)
    ThemeChoices(current: look) { look = $0 }
    Divider().padding(.vertical, 6)
    Text("Dock icon").font(.headline)
    HStack(spacing: 12) {
      ForEach(FoldIcon.allCases.indices, id: \.self) { index in
        let icon = FoldIcon.allCases[index]
        let selected = icon == dockIcon
        Button {
          dockIcon = icon
        } label: {
          VStack(spacing: 4) {
            Image(nsImage: Self.previews[index])
            HStack(spacing: 5) {
              if selected { Image(systemName: "checkmark.circle.fill") }
              Text(icon.rawValue)
            }.foregroundStyle(selected ? look.accent : look.text)
          }.padding(.vertical, 12).frame(maxWidth: .infinity)
            .background(look.rail, in: RoundedRectangle(cornerRadius: 10))
            .overlay(
              RoundedRectangle(cornerRadius: 10).strokeBorder(
                selected ? look.accent : .clear, lineWidth: 2)
            ).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(icon.rawValue + " Dock icon")
          .accessibilityAddTraits(selected ? .isSelected : [])
      }
    }
    Text("Your icon appears in the Dock while Fold is running.").foregroundStyle(look.subtle)
    Spacer(minLength: 0)
  }
}
