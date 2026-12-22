import ComposableArchitecture
import SwiftUI

// MARK: - LibraryGrid

/// Two columns of clips. The system's reordering starts from a long press, also with ``HoldMenu`` open.
struct LibraryGrid: View {

  // MARK: Internal

  static let bottomMargin = 24.0

  let store: StoreOf<AppFeature>

  var body: some View {
    let items = store.visibleItems
    let positions = Dictionary(uniqueKeysWithValues: items.enumerated().map { ($1.id, $0 + 1) })

    LazyVGrid(columns: Self.columns, spacing: 16) {
      ForEach(items.map(Cell.item) + [.end]) { cell in
        switch cell {
        case .item(.clip(let clip)):
          ClipTile(
            store: store,
            clip: clip,
            activity: activity(of: clip),
            position: positions[clip.id] ?? 1,
            count: items.count,
          )

        case .item(.importing(let importing)):
          ImportingTile(progress: importing.progress)

        case .end:
          EndCell(isBesideClip: !items.count.isMultiple(of: 2))
        }
      }
      .reorderable()
    }
    // Inside the container, because a drop outside of it is cancelled.
    .padding(.bottom, Self.bottomMargin)
    .reorderContainer(for: Cell.self) { difference in
      let target: MoveTarget =
        switch difference.destination.position {
        case .before(let id) where id != Cell.end.id: .before(id)
        case .before,
             .end: .end
        }

      store.send(.grid(.moved(difference.sources, target)))
    }
    .animation(reduceMotion ? nil : .default, value: items.map(\.id))
  }

  // MARK: Private

  private enum Cell: Identifiable {
    case item(LibraryItem)
    case end

    // MARK: Internal

    var id: UUID {
      switch self {
      case .item(let item): item.id
      case .end: Self.endID
      }
    }

    // MARK: Private

    private static let endID = UUID()
  }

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

// MARK: - EndCell

/// Invisible, and lets clips be dropped after the last one. The system only accepts drops on cells.
private struct EndCell: View {
  let isBesideClip: Bool

  var body: some View {
    Group {
      if isBesideClip {
        Color.clear.aspectRatio(3 / 4, contentMode: .fit)
      } else {
        Color.clear.frame(height: 44)
      }
    }
    .contentShape(.rect)
    .accessibilityHidden(true)
  }
}
