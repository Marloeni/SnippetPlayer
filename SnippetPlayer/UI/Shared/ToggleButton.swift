import SwiftUI

// MARK: - ToggleButton

/// Turns something on and off. When on, it is filled with the accent color.
struct ToggleButton: View {

  // MARK: Internal

  let title: String
  let symbol: String
  let isOn: Bool
  var style = Style.plain
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: symbol)
          .contentTransition(.symbolEffect(.replace))

        if style == .labeled {
          Text(title)
        }
      }
      .modifier(ToggleShape(isOn: isOn, style: style))
    }
    .buttonStyle(.plain)
    .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: isOn)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(title)
    .accessibilityValue(isOn ? "On" : "Off")
    .accessibilityAddTraits([.isButton, .isToggle])
    .accessibilityAction(.default, action)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: ToggleButton.Style

extension ToggleButton {
  enum Style {
    /// Only the symbol, for a row of player controls.
    case plain

    /// The symbol on a visible background, for use above the grid.
    case filled

    /// Like ``filled``, with the title beside the symbol.
    case labeled
  }
}

// MARK: ToggleButton.repeatOne and .shuffle

extension ToggleButton {
  /// The "1" only appears when it is on, because it would otherwise look as if it already was.
  static func repeatOne(isOn: Bool, action: @escaping () -> Void) -> ToggleButton {
    ToggleButton(title: "Repeat", symbol: isOn ? "repeat.1" : "repeat", isOn: isOn, action: action)
  }

  static func shuffle(isOn: Bool, style: Style, action: @escaping () -> Void) -> ToggleButton {
    ToggleButton(title: "Shuffle", symbol: "shuffle", isOn: isOn, style: style, action: action)
  }
}

// MARK: - ToggleShape

private struct ToggleShape: ViewModifier {

  // MARK: Internal

  let isOn: Bool
  let style: ToggleButton.Style

  func body(content: Content) -> some View {
    switch style {
    case .plain:
      content
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(foreground)
        .frame(width: 34, height: 34)
        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.clear), in: .circle)
        .frame(width: 44, height: 48)
        .contentShape(.rect)

    case .filled,
         .labeled:
      content
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(foreground)
        .padding(.horizontal, 14)
        .frame(minWidth: 52, minHeight: 44)
        .background(isOn ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.tertiary), in: .capsule)
        .contentShape(.capsule)
    }
  }

  // MARK: Private

  private var foreground: AnyShapeStyle {
    isOn ? AnyShapeStyle(.white) : AnyShapeStyle(.primary)
  }

}

#Preview {
  VStack(spacing: 20) {
    ForEach([false, true], id: \.self) { isOn in
      HStack {
        ToggleButton.shuffle(isOn: isOn, style: .filled) { }
        ToggleButton(title: "Favorites", symbol: "heart", isOn: isOn, style: .labeled) { }
        ToggleButton.repeatOne(isOn: isOn) { }
      }
    }
  }
}
