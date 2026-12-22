import ComposableArchitecture
import SwiftUI

@main
struct SnippetPlayerApp: App {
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
