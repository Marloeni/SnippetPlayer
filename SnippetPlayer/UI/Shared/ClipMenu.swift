import SwiftUI

/// The items of the long-press menu in the grid and of the ••• button in the full player.
struct ClipMenu: View {
  let clip: Clip
  let send: (AppFeature.Player) -> Void

  var body: some View {
    Button(
      clip.isFavorite ? "Remove from Favorites" : "Favorite",
      systemImage: clip.isFavorite ? "heart.slash" : "heart",
    ) {
      send(.favoriteButtonTapped(clip.id))
    }

    Button("Rename", systemImage: "pencil") {
      send(.renameButtonTapped(clip.id))
    }

    Button("Delete", systemImage: "trash", role: .destructive) {
      send(.deleteButtonTapped(clip.id))
    }
  }
}
