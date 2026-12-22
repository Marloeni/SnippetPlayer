import ComposableArchitecture
import SwiftUI

/// The main screen: title bar, "When a snippet ends", grid, player bar and empty states.
struct LibraryView: View {
  let store: StoreOf<AppFeature>

  /// The player bar is the source of the zoom into the full player. See ``PlayerTransition``.
  let playerNamespace: Namespace.ID

  var body: some View {
    EmptyView()
  }
}
