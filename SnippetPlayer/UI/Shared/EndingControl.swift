import SwiftUI

// MARK: - EndingControl

/// "When a snippet ends", with its three visible choices.
struct EndingControl: View {

  // MARK: Internal

  let selection: EndingMode
  let select: (EndingMode) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      Text(Self.title)
        .font(.subheadline)
        .fontWeight(.semibold)
        .padding(.horizontal, 4)
        .accessibilityHidden(true)

      choices
        .padding(3)
        .background(.fill.tertiary, in: trackShape)
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: selection)
    .accessibilityElement(children: .contain)
    .accessibilityLabel(Self.title)
  }

  // MARK: Private

  private static let title = "When a snippet ends"

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize
  @Namespace private var namespace

  private var trackShape: RoundedRectangle {
    RoundedRectangle(cornerRadius: 25)
  }

  @ContentBuilder
  private var choices: some View {
    if dynamicTypeSize.isAccessibilitySize {
      rows
    } else {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: 0) {
          options(fillsWidth: true)
        }

        rows
      }
    }
  }

  private var rows: some View {
    VStack(spacing: 0) {
      options(fillsWidth: false)
    }
  }

  private func options(fillsWidth: Bool) -> some View {
    ForEach(EndingMode.allCases, id: \.self) { mode in
      EndingOption(
        mode: mode,
        isSelected: mode == selection,
        isCentered: fillsWidth,
        namespace: namespace,
      ) {
        select(mode)
      }
    }
  }

}

// MARK: - EndingOption

private struct EndingOption: View {

  let mode: EndingMode
  let isSelected: Bool
  let isCentered: Bool
  let namespace: Namespace.ID
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      HStack(spacing: 6) {
        Image(systemName: mode.symbol)
          .imageScale(.small)
          .foregroundStyle(isSelected ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))

        Text(mode.title)
          .fixedSize(horizontal: isCentered, vertical: true)
      }
      .font(.subheadline)
      .fontWeight(isSelected ? .semibold : .regular)
      .padding(.horizontal, isCentered ? 6 : 16)
      .padding(.vertical, 8)
      .frame(maxWidth: .infinity, minHeight: 44, alignment: isCentered ? .center : .leading)
      .background {
        if isSelected {
          RoundedRectangle(cornerRadius: 22)
            .fill(Color(uiColor: .selectedChoice))
            .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
            .matchedGeometryEffect(id: "selection", in: namespace)
        }
      }
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }

}

extension EndingMode {
  fileprivate var title: String {
    switch self {
    case .playNext: "Play next"
    case .repeatOne: "Repeat it"
    case .shuffle: "Shuffle"
    }
  }

  fileprivate var symbol: String {
    switch self {
    case .playNext: "arrow.right"
    case .repeatOne: "repeat"
    case .shuffle: "shuffle"
    }
  }
}

extension UIColor {
  /// Raised above the track in both appearances, like the system's segmented control.
  fileprivate static let selectedChoice = UIColor { traits in
    traits.userInterfaceStyle == .dark ? .systemGray4 : .white
  }
}

#Preview {
  @Previewable @State var selection = EndingMode.playNext

  EndingControl(selection: selection) { selection = $0 }
    .padding()
}

#Preview("Accessibility size") {
  EndingControl(selection: .repeatOne) { _ in }
    .padding()
    .environment(\.dynamicTypeSize, .accessibility3)
}
