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

// Native segmented controls can ignore tint and use the Mac's accent instead.
struct FoldSegments<Value: Hashable>: View {
  let title: String
  @Binding var selection: Value
  let values: [Value]
  let name: (Value) -> String
  let symbol: ((Value) -> String)?
  @AppStorage("folioLook") private var look = Look.midnight
  @FocusState private var focus: Value?

  init(_ title: String, selection: Binding<Value>, values: [Value],
       symbol: ((Value) -> String)? = nil, name: @escaping (Value) -> String) {
    self.title = title
    _selection = selection
    self.values = values
    self.name = name
    self.symbol = symbol
  }

  var body: some View {
    HStack(spacing: 2) {
      ForEach(values, id: \.self) { value in
        Button {
          selection = value
        } label: {
          Group {
            if let symbol { Image(systemName: symbol(value)) }
            else { Text(name(value)).lineLimit(1) }
          }
          .font(.system(size: 13, weight: selection == value ? .semibold : .medium))
          .foregroundStyle(selection == value ? look.canvas : look.text)
          .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: 26)
          .background(selection == value ? look.accent : .clear, in: RoundedRectangle(cornerRadius: 6))
          .contentShape(Rectangle())
        }.buttonStyle(.plain).actionPointer().focused($focus, equals: value)
          .accessibilityLabel(name(value)).accessibilityAddTraits(selection == value ? .isSelected : [])
      }
    }.padding(3).background(look.text.opacity(0.08), in: RoundedRectangle(cornerRadius: 9))
      .accessibilityElement(children: .contain).accessibilityLabel(title)
      .onMoveCommand { direction in
        guard direction == .left || direction == .right,
          let current = values.firstIndex(of: focus ?? selection) else { return }
        let next = current + (direction == .left ? -1 : 1)
        if values.indices.contains(next) { selection = values[next]; focus = values[next] }
      }
  }
}

struct FoldToggle: ToggleStyle {
  var isSwitch = false
  var iconOnly = false
  @AppStorage("folioLook") private var look = Look.midnight
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.controlSize) private var size
  func makeBody(configuration: Configuration) -> some View {
    let on = configuration.isOn
    let height: CGFloat = size == .small ? 17 : 20
    Button {
      configuration.isOn.toggle()
    } label: {
      HStack(spacing: 7) {
        if isSwitch {
          if !iconOnly { configuration.label }
          Capsule().fill(on ? look.accent : look.text.opacity(0.25))
            .frame(width: height * 1.8, height: height)
            .overlay(alignment: on ? .trailing : .leading) {
              Circle().fill(on ? look.canvas : look.text).padding(2).frame(width: height)
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: on)
        } else {
          RoundedRectangle(cornerRadius: 4).fill(on ? look.accent : look.canvas)
            .frame(width: 16, height: 16)
            .overlay {
              if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .bold)).foregroundStyle(look.canvas) }
              else { RoundedRectangle(cornerRadius: 4).strokeBorder(look.subtle) }
            }
          if !iconOnly { configuration.label }
        }
      }.contentShape(Rectangle())
    }.buttonStyle(.plain).actionPointer()
      .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label }.toggleStyle(.checkbox) }
  }
}

extension View {
  func foldControls(_ look: Look) -> some View {
    buttonStyle(.foldSecondary).toggleStyle(FoldToggle()).tint(look.accent).accentColor(look.accent)
  }
}
