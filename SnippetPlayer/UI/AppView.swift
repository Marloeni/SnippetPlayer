import ComposableArchitecture
import SwiftUI

// MARK: - AppView

struct AppView: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>

  var body: some View {
    LibraryView(store: store, playerNamespace: namespace, picker: $picker)
      .clipDialogs(store: store, surface: .library(isCovered: isPlayerOnScreen || picker != nil))
      .fullScreenCover(isPresented: isPlayerPresented, onDismiss: { isPlayerOnScreen = false }) {
        FullPlayerView(store: store)
          .onAppear { isPlayerOnScreen = true }
          .clipDialogs(store: store, surface: .player)
          .navigationTransition(.zoom(sourceID: PlayerTransition.id, in: namespace))
      }
      // Not tied to the view's lifetime: playback goes on if iOS removes the scene in the background.
      .onAppear { store.send(.task) }
  }

  // MARK: Private

  @Namespace private var namespace
  @State private var picker: ClipPicker?

  /// Stays `true` until the closing animation ends. UIKit crashes if a dialog opens before that.
  @State private var isPlayerOnScreen = false

  private var isPlayerPresented: Binding<Bool> {
    Binding {
      store.isPlayerPresented
    } set: { isPresented in
      if !isPresented {
        store.send(.player(.dismissed))
      }
    }
  }

}

// MARK: - PlayerTransition

/// Connects the player bar with the full player that grows out of it.
enum PlayerTransition {
  static let id = "player"
}
