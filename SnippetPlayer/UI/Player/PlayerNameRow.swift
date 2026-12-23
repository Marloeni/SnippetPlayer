import SwiftUI

/// The name, which opens renaming, and the favorite button. The pencil only invites to add a name,
/// because an existing one is rarely changed. The ••• button offers that, too.
struct PlayerNameRow: View {

  // MARK: Internal

  let name: String?
  let isFavorite: Bool
  let rename: () -> Void
  let toggleFavorite: () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Button(action: rename) {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          Text(name ?? "Add Name")
            .font(.title3.weight(.semibold))
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
            .multilineTextAlignment(.leading)

          if name == nil {
            Image(systemName: "pencil")
              .font(.body.weight(.semibold))
              .foregroundStyle(.secondary)
          }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(.rect)
      }
      .accessibilityLabel(name ?? "Add Name")
      .accessibilityHint(name == nil ? "" : "Renames this snippet")

      Button(action: toggleFavorite) {
        Image(systemName: isFavorite ? "heart.fill" : "heart")
          .font(.title2)
          .contentTransition(.symbolEffect(.replace))
          .frame(minWidth: 44, minHeight: 44)
          .contentShape(.rect)
      }
      .accessibilityLabel("Favorite")
      .accessibilityAddTraits(isFavorite ? .isSelected : [])
    }
    .buttonStyle(.plain)
  }

  // MARK: Private

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

}
