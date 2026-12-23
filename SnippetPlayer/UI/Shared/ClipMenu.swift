import SwiftUI

/// The items of the ••• button in the full player, of the long-press menu in the grid and of
/// VoiceOver's actions.
struct ClipMenu: View {

  // MARK: Internal

  let clip: Clip

  /// Left out where a favorite button is already beside the menu.
  var includesFavorite = true
  let send: (AppFeature.Player) -> Void

  var body: some View {
    ForEach(items, id: \.title) { item in
      Button(item.title, systemImage: item.symbol, role: item.isDestructive ? .destructive : nil) {
        send(item.action)
      }
    }
  }

  /// The same items for ``HoldMenu``.
  var actions: [UIAction] {
    items.map { item in
      UIAction(
        title: item.title,
        image: UIImage(systemName: item.symbol),
        attributes: item.isDestructive ? .destructive : [],
      ) { _ in
        send(item.action)
      }
    }
  }

  // MARK: Private

  private struct Item {
    let title: String
    let symbol: String
    var isDestructive = false
    let action: AppFeature.Player
  }

  private var items: [Item] {
    let favorite = Item(
      title: clip.isFavorite ? "Remove from Favorites" : "Favorite",
      symbol: clip.isFavorite ? "heart.slash" : "heart",
      action: .favoriteButtonTapped(clip.id),
    )

    return (includesFavorite ? [favorite] : []) + [
      Item(title: "Rename", symbol: "pencil", action: .renameButtonTapped(clip.id)),
      Item(title: "Delete", symbol: "trash", isDestructive: true, action: .deleteButtonTapped(clip.id)),
    ]
  }

}
