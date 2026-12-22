import ComposableArchitecture
import SwiftUI

/// Two columns of clips. The system's reordering starts from a long press, also out of the menu.
struct LibraryGrid: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>

  var body: some View {
    let items = store.visibleItems
    let positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0 + 1) })

    LazyVGrid(columns: Self.columns, spacing: 16) {
      ForEach(items) { item in
        switch item {
        case .clip(let clip):
          ClipTile(
            store: store,
            clip: clip,
            activity: activity(of: clip),
            position: positions[clip.id] ?? 1,
            count: items.count,
          )

        case .importing(let importing):
          ImportingTile(progress: importing.progress)
        }
      }
      .reorderable()
    }
    .reorderContainer(for: LibraryItem.self) { difference in
      let target: MoveTarget =
        switch difference.destination.position {
        case .before(let id): .before(id)
        case .end: .end
        }

      store.send(.grid(.moved(difference.sources, target)))
    }
    .animation(reduceMotion ? nil : .default, value: items.map(\.id))
  }

  // MARK: Private

  private static let columns = Array(
    repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
    count: 2,
  )

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  private func activity(of clip: Clip) -> ClipTile.Activity {
    guard clip.id == store.queue.currentID else { return .none }
    return store.isPlaying ? .playing : .paused
  }

}
