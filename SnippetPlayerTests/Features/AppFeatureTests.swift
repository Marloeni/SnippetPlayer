import ComposableArchitecture
import Testing

@testable import SnippetPlayer

@MainActor
struct AppFeatureTests {
  @Test
  func `starts without pending work`() async {
    let store = TestStore(initialState: AppFeature.State()) {
      AppFeature()
    }

    await store.finish()
  }
}
