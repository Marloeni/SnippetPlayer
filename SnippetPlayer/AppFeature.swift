import ComposableArchitecture
import SwiftUI

// MARK: - AppFeature

@Reducer
struct AppFeature {
  @ObservableState
  struct State: Equatable { }

  enum Action { }

  var body: some ReducerOf<Self> {
    EmptyReducer()
  }
}

// MARK: - AppView

struct AppView: View {
  let store: StoreOf<AppFeature>

  var body: some View {
    Color(.systemBackground)
      .ignoresSafeArea()
  }
}
