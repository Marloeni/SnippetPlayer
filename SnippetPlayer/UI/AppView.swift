import ComposableArchitecture
import SwiftUI

// MARK: - AppView

struct AppView: View {

  // MARK: Internal

  @Bindable var store: StoreOf<AppFeature>

  var body: some View {
    LibraryView(store: store, playerNamespace: namespace)
      .clipDialogs(store: store, isInFront: !store.isPlayerPresented)
      .fullScreenCover(isPresented: isPlayerPresented) {
        FullPlayerView(store: store)
          .clipDialogs(store: store, isInFront: store.isPlayerPresented)
          .navigationTransition(.zoom(sourceID: PlayerTransition.id, in: namespace))
      }
      .task { await store.send(.task).finish() }
  }

  // MARK: Private

  @Namespace private var namespace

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
