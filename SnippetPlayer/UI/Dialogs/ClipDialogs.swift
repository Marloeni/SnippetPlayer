import ComposableArchitecture
import SwiftUI

// MARK: - ClipDialogs

/// Presents rename, delete and the import summary.
struct ClipDialogs: ViewModifier {
  let store: StoreOf<AppFeature>

  /// Only the surface in front may present, otherwise a dialog would open behind the full player.
  let isInFront: Bool

  func body(content: Content) -> some View {
    content
  }
}

extension View {
  func clipDialogs(store: StoreOf<AppFeature>, isInFront: Bool) -> some View {
    modifier(ClipDialogs(store: store, isInFront: isInFront))
  }
}
