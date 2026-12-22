import ComposableArchitecture
import SwiftUI

// MARK: - ClipDialogs

/// Presents rename, delete and the import summary.
struct ClipDialogs: ViewModifier {

  // MARK: Internal

  enum Surface {
    /// Covered by the full player, also while that is still closing.
    case library(isCovered: Bool)
    case player
  }

  let store: StoreOf<AppFeature>
  let surface: Surface

  func body(content: Content) -> some View {
    content
      .alert(renameTitle, item: renamedID) { _ in
        TextField("Name", text: draft)
          .textInputAutocapitalization(.words)
          .submitLabel(.done)

        Button("Cancel", role: .cancel) {
          store.send(.dialog(.dismissed))
        }

        Button("Save") {
          store.send(.dialog(.renameConfirmed))
        }
        .keyboardShortcut(.defaultAction)
      }
      .alert(summaryTitle, item: summary) { _ in
        Button("OK") {
          store.send(.imports(.summaryDismissed))
        }
      } message: { summary in
        Text(summary.message)
      }
      .sheet(item: deletedClip, onDismiss: { isSheetOnScreen = false }) { clip in
        DeleteSheet(
          clip: clip,
          confirm: { store.send(.dialog(.deleteConfirmed)) },
          cancel: { store.send(.dialog(.dismissed)) },
        )
        .onAppear { isSheetOnScreen = true }
      }
  }

  // MARK: Private

  /// Stays `true` until the closing animation ends.
  @State private var isSheetOnScreen = false

  /// Only the surface in front may present, otherwise a dialog would open behind the full player.
  private var isInFront: Bool {
    switch surface {
    case .library(let isCovered): !store.isPlayerPresented && !isCovered
    case .player: store.isPlayerPresented
    }
  }

  private var renameTitle: String {
    guard case .rename(let id, _) = store.dialog, store.library[id]?.name == nil else {
      return "Rename Snippet"
    }

    return "Add Name"
  }

  /// An alert closes only through its buttons, and each of them sends its own action. Reporting the
  /// dismissal here as well could discard the draft before "Save" arrives.
  private var renamedID: Binding<UUID?> {
    Binding {
      guard isInFront, case .rename(let id, _) = store.dialog else { return nil }
      return id
    } set: { _ in }
  }

  private var draft: Binding<String> {
    Binding {
      guard case .rename(_, let draft) = store.dialog else { return "" }
      return draft
    } set: { draft in
      guard case .rename = store.dialog else { return }
      store.send(.dialog(.draftChanged(draft)))
    }
  }

  private var deletedClip: Binding<Clip?> {
    Binding {
      guard isInFront, case .delete(let id) = store.dialog else { return nil }
      return store.library[id]
    } set: { clip in
      guard clip == nil, isInFront, case .delete = store.dialog else { return }
      store.send(.dialog(.dismissed))
    }
  }

  private var summaryTitle: String {
    store.importSummary?.title ?? ""
  }

  /// Waits for an open dialog, because only one can be shown at a time.
  private var summary: Binding<ImportSummary?> {
    Binding {
      isInFront && store.dialog == nil && !isSheetOnScreen ? store.importSummary : nil
    } set: { _ in }
  }

}

extension View {
  func clipDialogs(store: StoreOf<AppFeature>, surface: ClipDialogs.Surface) -> some View {
    modifier(ClipDialogs(store: store, surface: surface))
  }
}
