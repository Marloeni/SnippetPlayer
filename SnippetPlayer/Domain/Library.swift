import Foundation
import IdentifiedCollections

// MARK: - ImportingClip

/// Holds a clip's place in the order while it is being copied.
struct ImportingClip: Equatable, Identifiable, Sendable {
  let id: UUID

  /// `nil` while the amount of work isn't known.
  var progress: Double?
}

// MARK: - LibraryItem

enum LibraryItem: Equatable, Identifiable, Sendable {
  case clip(Clip)
  case importing(ImportingClip)

  var id: UUID {
    switch self {
    case .clip(let clip): clip.id
    case .importing(let importing): importing.id
    }
  }

  var clip: Clip? {
    guard case .clip(let clip) = self else { return nil }
    return clip
  }
}

// MARK: - MoveTarget

enum MoveTarget: Equatable, Sendable {
  case before(UUID)
  case end
}

// MARK: - Library

/// The one shared order of all clips, including places held for running imports.
struct Library: Equatable, Sendable {

  // MARK: Lifecycle

  init(clips: [Clip] = []) {
    items = IdentifiedArray(clips.map(LibraryItem.clip), uniquingIDsWith: { first, _ in first })
  }

  // MARK: Internal

  private(set) var items: IdentifiedArrayOf<LibraryItem>

  /// All finished clips in the shared order.
  var clips: [Clip] {
    items.compactMap(\.clip)
  }

  var isImporting: Bool {
    items.contains { $0.clip == nil }
  }

  subscript(id: UUID) -> Clip? {
    items[id: id]?.clip
  }

  /// What the grid shows. Running imports aren't favorites yet, so only the full grid has them.
  func visibleItems(in scope: ClipScope) -> [LibraryItem] {
    switch scope {
    case .all: items.elements
    case .favorites: items.filter { $0.clip?.isFavorite == true }
    }
  }

  /// Holds places at the top, in the order in which the clips were picked.
  mutating func insertPlaceholders(_ ids: [UUID]) {
    for id in ids.reversed() {
      items.insert(.importing(ImportingClip(id: id)), at: 0)
    }
  }

  mutating func setProgress(_ progress: Double?, for id: UUID) {
    guard case .importing = items[id: id] else { return }
    items[id: id] = .importing(ImportingClip(id: id, progress: progress))
  }

  /// Replaces the place held for the clip, wherever it was moved in the meantime.
  mutating func finishImport(_ clip: Clip) {
    guard items[id: clip.id] != nil else { return }
    items[id: clip.id] = .clip(clip)
  }

  mutating func remove(_ id: UUID) {
    items.remove(id: id)
  }

  mutating func rename(_ id: UUID, to name: String) {
    let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
    update(id) { $0.name = trimmed.isEmpty ? nil : trimmed }
  }

  mutating func toggleFavorite(_ id: UUID) {
    update(id) { $0.isFavorite.toggle() }
  }

  /// Moves items within the view and carries the move over to the shared order.
  ///
  /// The moved items go directly before the visible item that now follows them. At the end of the
  /// view, they go directly after the one that now precedes them.
  /// - Returns: `false` if the visible order stays the same or the target isn't in the view. Nothing
  ///   is changed in that case.
  @discardableResult
  mutating func move(_ ids: [UUID], to target: MoveTarget, in scope: ClipScope) -> Bool {
    let visible = visibleItems(in: scope).map(\.id)
    let moving = visible.filter(ids.contains)
    guard !moving.isEmpty else { return false }

    var following: UUID?
    if case .before(let id) = target {
      guard let index = visible.firstIndex(of: id) else { return false }
      following = visible[index...].first { !moving.contains($0) }
    }

    var reordered = visible.filter { !moving.contains($0) }
    let index = following.flatMap(reordered.firstIndex(of:)) ?? reordered.endIndex
    let preceding = index > reordered.startIndex ? reordered[index - 1] : nil
    reordered.insert(contentsOf: moving, at: index)
    guard reordered != visible else { return false }

    let movedItems = moving.compactMap { items[id: $0] }
    items.removeAll { moving.contains($0.id) }

    let destination =
      if let following, let index = items.index(id: following) {
        index
      } else if let preceding, let index = items.index(id: preceding) {
        index + 1
      } else {
        items.endIndex
      }

    for (offset, item) in movedItems.enumerated() {
      items.insert(item, at: destination + offset)
    }

    return true
  }

  // MARK: Private

  private mutating func update(_ id: UUID, _ change: (inout Clip) -> Void) {
    guard var clip = self[id] else { return }
    change(&clip)
    items[id: id] = .clip(clip)
  }

}
