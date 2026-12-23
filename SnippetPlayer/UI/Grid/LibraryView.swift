import ComposableArchitecture
import SwiftUI

// MARK: - LibraryView

/// The main screen: title bar, grid, player bar and empty states.
struct LibraryView: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>

  /// The player bar is the source of the zoom into the full player. See ``PlayerTransition``.
  let playerNamespace: Namespace.ID

  @Binding var picker: ClipPicker?

  var body: some View {
    NavigationStack {
      LibraryContent(store: store, picker: $picker, scrollPosition: $scrollPosition)
        .navigationTitle(store.filter == .favorites ? "Favorites" : "Snippets")
        .toolbarTitleDisplayMode(.inlineLarge)
        .toolbar {
          if store.isLoaded {
            ToolbarItem(placement: .topBarTrailing) {
              Menu("Add", systemImage: "plus") {
                AddButtons(picker: $picker)
              }
            }
          }
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
          BottomBar(store: store, playerNamespace: playerNamespace)
        }
    }
    .clipPickers($picker) { sources in
      store.send(.imports(.picked(sources)))

      withAnimation(reduceMotion ? nil : .default) {
        scrollPosition.scrollTo(edge: .top)
      }
    }
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var scrollPosition = ScrollPosition(edge: .top)

}

// MARK: - LibraryContent

private struct LibraryContent: View {
  let store: StoreOf<AppFeature>

  @Binding var picker: ClipPicker?
  @Binding var scrollPosition: ScrollPosition

  var body: some View {
    if !store.isLoaded {
      Color.clear
    } else if store.library.items.isEmpty {
      EmptyLibraryView(picker: $picker)
    } else {
      ScrollView {
        VStack(spacing: 20) {
          ListHeader(store: store)

          if store.visibleItems.isEmpty {
            EmptyFavoritesView {
              store.send(.grid(.showAllButtonTapped))
            }
            .padding(.bottom, LibraryGrid.bottomMargin)
          } else {
            LibraryGrid(store: store)
          }
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
      }
      .scrollPosition($scrollPosition)
    }
  }
}

// MARK: - ListHeader

/// Belongs to the grid below and scrolls with it.
private struct ListHeader: View {

  let store: StoreOf<AppFeature>

  var body: some View {
    let isFiltered = store.filter == .favorites

    HStack(spacing: 8) {
      ToggleButton.shuffle(isOn: store.queue.isShuffled, style: .filled) {
        store.send(.player(.shuffleButtonTapped))
      }

      // A heart alone would look like the ones on the clips.
      ToggleButton(
        title: "Favorites",
        symbol: isFiltered ? "heart.fill" : "heart",
        isOn: isFiltered,
        style: .labeled,
      ) {
        store.send(.grid(.filterButtonTapped))
      }
      .accessibilityHint("Shows only favorites")
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }

}
