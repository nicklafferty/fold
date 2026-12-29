import SwiftUI

// Standard action geometry across sheets, settings and editor tools.
// Icon controls, selectable rows and toolbar tabs keep their own hit areas.
struct FoldButton: ButtonStyle {
  enum Role { case secondary, primary, merge }
  let role: Role
  @Environment(\.isEnabled) private var enabled
  @AppStorage("folioLook") private var look = Look.midnight
  func makeBody(configuration:Configuration) -> some View {
    let secondary = role == .secondary
    let fill = role == .merge ? Color(red:0.43,green:0.28,blue:0.82) : look.accent
    let label = role == .merge ? Color.white : look.canvas
    configuration.label
      .font(.system(size:13,weight:secondary ? .medium : .semibold))
      .foregroundStyle(secondary ? look.text : label)
      .padding(.horizontal,11).frame(minHeight:30)
      .background(secondary ? look.text.opacity(0.08) : fill,in:RoundedRectangle(cornerRadius:7))
      .contentShape(Rectangle())
      .opacity(!enabled ? 0.48 : configuration.isPressed ? 0.73 : 1)
      .actionPointer()
  }
}
extension ButtonStyle where Self == FoldButton {
  static var foldPrimary:Self { Self(role:.primary) }
  static var foldSecondary:Self { Self(role:.secondary) }
  static var foldMerge:Self { Self(role:.merge) }
}

private struct FoldMenuStyle: ViewModifier {
  @AppStorage("folioLook") private var look = Look.midnight
  func body(content:Content) -> some View {
    content.menuStyle(.borderlessButton).menuIndicator(.visible).fixedSize()
      .font(.system(size:13,weight:.medium)).foregroundStyle(look.text)
      .padding(.horizontal,11).frame(minHeight:30)
      .background(look.text.opacity(0.08),in:RoundedRectangle(cornerRadius:7))
      .actionPointer()
  }
}

extension View {
  func foldMenu() -> some View { modifier(FoldMenuStyle()) }
}
