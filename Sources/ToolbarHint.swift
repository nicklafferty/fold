import SwiftUI

// Keep the cursor local to the control so it yields to the editor's I-beam.
private struct ActionPointer: ViewModifier {
  @Environment(\.isEnabled) private var enabled
  func body(content: Content) -> some View {
    content.pointerStyle(enabled ? .link : nil)
  }
}

extension View {
  func actionPointer() -> some View { modifier(ActionPointer()) }

  func toolbarHint(_ title: String, _ action: DeskAction? = nil,
                   align: Alignment = .center) -> some View {
    buttonStyle(ToolbarHint(title: title, keys: action?.shortcut ?? "", align: align))
  }
}

private struct ToolbarHint: ButtonStyle {
  let title: String
  let keys: String
  let align: Alignment
  @Environment(\.isEnabled) private var enabled
  @Environment(\.controlActiveState) private var active
  @State private var inside = false
  @State private var visible = false

  func makeBody(configuration: Configuration) -> some View {
    let eligible = inside && enabled && active != .inactive && !configuration.isPressed
    return configuration.label
      .opacity(!enabled ? 0.5 : configuration.isPressed ? 0.6 : 1)
      .actionPointer()
      .accessibilityHint(keys.isEmpty ? title : title + " " + keys)
      .onHover { inside = $0 }
      .onChange(of: configuration.isPressed) { if configuration.isPressed { inside = false } }
      .task(id: eligible) {
        visible = false
        guard eligible else { return }
        do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
        if !Task.isCancelled { visible = true }
      }
      .overlay(alignment: align) {
        if visible && eligible {
          HStack(spacing: 8) {
            Text(title)
            if !keys.isEmpty {
              Text(keys).fontWeight(.medium).padding(.horizontal, 5).padding(.vertical, 2)
                .background(Color(nsColor: .labelColor).opacity(0.09), in: RoundedRectangle(cornerRadius: 4))
            }
          }
          .font(.system(size: 12)).foregroundStyle(Color(nsColor: .labelColor))
          .fixedSize().padding(.horizontal, 9).frame(height: 31)
          .background(Color(nsColor: .windowBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
          .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(nsColor: .labelColor).opacity(0.12)))
          .shadow(color: .black.opacity(0.14), radius: 5, y: 2)
          .offset(y: 47).allowsHitTesting(false).accessibilityHidden(true)
        }
      }
  }
}
