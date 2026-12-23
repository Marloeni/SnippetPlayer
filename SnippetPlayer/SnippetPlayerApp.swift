import ComposableArchitecture
import SwiftUI

@main
struct SnippetPlayerApp: App {

  // MARK: Lifecycle

  init() {
    // Not tied to a view: playback goes on if iOS removes the scene in the background, and a new
    // scene must not interrupt listening to it.
    if !isTesting {
      Self.store.send(.task)
    }
  }

  // MARK: Internal

  static let store = Store(initialState: AppFeature.State()) {
    AppFeature()
  }

  var body: some Scene {
    WindowGroup {
      // Tests drive their own stores, so the host app must stay idle.
      if !isTesting {
        AppView(store: Self.store)
      }
    }
  }

}
