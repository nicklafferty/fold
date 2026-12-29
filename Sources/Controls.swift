import SwiftUI

// Standard action geometry across sheets, settings and editor tools.
// Icon controls, selectable rows and toolbar tabs keep their own hit areas.
struct FoldButton: ButtonStyle {
  enum Role { case secondary, primary }
  let role: Role
  var selected = false
  @Environment(\.isEnabled) private var enabled
  @AppStorage("folioLook") private var look = Look.midnight
  func makeBody(configuration: Configuration) -> some View {
    let secondary = role == .secondary
    configuration.label
      .font(.system(size: 13, weight: secondary && !selected ? .medium : .semibold))
      .foregroundStyle(selected ? look.accent : secondary ? look.text : look.canvas)
      .padding(.horizontal, 11).frame(minHeight: 30)
      .background(
        selected ? look.selection : secondary ? look.text.opacity(0.08) : look.accent,
        in: RoundedRectangle(cornerRadius: 7)
      )
      .overlay { if selected { RoundedRectangle(cornerRadius: 7).strokeBorder(look.accent) } }
      .contentShape(Rectangle())
      .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.73 : 1)
      .actionPointer()
  }
}
extension ButtonStyle where Self == FoldButton {
  static var foldPrimary: Self { Self(role: .primary) }
  static var foldSecondary: Self { Self(role: .secondary) }
}

private struct FoldMenuStyle: ViewModifier {
  @AppStorage("folioLook") private var look = Look.midnight
  func body(content: Content) -> some View {
    content.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
      .font(.system(size: 13, weight: .medium)).foregroundStyle(look.text)
      .padding(.horizontal, 11).frame(minHeight: 30)
      .background(look.text.opacity(0.08), in: RoundedRectangle(cornerRadius: 7))
      .actionPointer()
  }
}

extension View {
  func foldMenu() -> some View { modifier(FoldMenuStyle()) }
}
