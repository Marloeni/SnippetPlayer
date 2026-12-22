import Foundation

/// Decides which clip follows which. Every function takes all clips in the shared order.
///
/// In shuffle, the coming clips are drawn in advance, so "Up next" always names the clip that
/// really follows.
struct PlaybackQueue: Equatable, Sendable {

  // MARK: Internal

  private(set) var currentID: UUID?

  /// The view playback was started from.
  private(set) var scope = ClipScope.all
  private(set) var ending = EndingMode.playNext

  /// Clips already drawn in shuffle. Empty in the other modes.
  private(set) var upcoming = [UUID]()

  /// Clips heard in shuffle, for going back. Empty in the other modes.
  private(set) var history = [UUID]()

  /// The clip that "next" loads.
  func skipTarget(in clips: [Clip]) -> UUID? {
    switch ending {
    case .shuffle: upcoming.first
    case .playNext,
         .repeatOne: neighbor(in: clips, step: 1)
    }
  }

  /// The clip that follows without anyone doing anything.
  func automaticNext(in clips: [Clip]) -> UUID? {
    ending == .repeatOne ? currentID : skipTarget(in: clips)
  }

  /// The clip that "previous" loads. `nil` means there is nothing to go back to.
  func previousTarget(in clips: [Clip]) -> UUID? {
    switch ending {
    case .shuffle: history.last
    case .playNext,
         .repeatOne: neighbor(in: clips, step: -1)
    }
  }

  /// Starts at the clip, or keeps it if it is already current, and plays on in the given view.
  mutating func start(
    _ id: UUID,
    scope: ClipScope,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    self.scope = scope
    currentID = id
    history = []
    drawFirstRound(in: clips, using: &generator)
  }

  /// Moves on to a clip, normally the one from ``skipTarget(in:)`` or ``automaticNext(in:)``.
  mutating func advance(
    to id: UUID,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    let previousID = currentID
    currentID = id
    guard ending == .shuffle else { return }

    if let previousID, previousID != id {
      history = Array((history + [previousID]).suffix(Self.historyLimit))
    }

    upcoming.removeAll { $0 == id }
    refillIfNeeded(in: clips, using: &generator)
  }

  /// Moves to ``previousTarget(in:)``.
  mutating func goBack(in clips: [Clip], using generator: inout some RandomNumberGenerator) {
    guard let target = previousTarget(in: clips) else { return }
    let previousID = currentID
    currentID = target
    guard ending == .shuffle else { return }
    history.removeLast()
    upcoming.removeAll { $0 == target || $0 == previousID }

    if let previousID, clips.contains(where: { $0.id == previousID && scope.contains($0) }) {
      upcoming.insert(previousID, at: 0)
    }

    refillIfNeeded(in: clips, using: &generator)
  }

  mutating func setEnding(
    _ ending: EndingMode,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    guard ending != self.ending else { return }
    self.ending = ending
    history = []
    drawFirstRound(in: clips, using: &generator)
  }

  /// Applies imports, deletions and favorite changes to what comes next. The current clip stays,
  /// unless it was deleted.
  mutating func reconcile(
    from old: [Clip],
    to new: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    if let id = currentID, !new.contains(where: { $0.id == id }) {
      currentID = nil
    }

    guard ending == .shuffle else { return }
    let oldMembers = Set(members(of: old))
    let newMembers = members(of: new)
    let remaining = Set(newMembers)
    upcoming.removeAll { !remaining.contains($0) }
    history.removeAll { !remaining.contains($0) }

    for id in newMembers where !oldMembers.contains(id) && id != currentID && !upcoming.contains(id) {
      // Never at the front, so the clip announced as "Up next" stays.
      let index = upcoming.isEmpty ? 0 : Int.random(in: 1...upcoming.count, using: &generator)
      upcoming.insert(id, at: index)
    }

    refillIfNeeded(in: new, using: &generator)
  }

  /// Forgets the current clip but keeps the settings.
  mutating func clear() {
    currentID = nil
    upcoming = []
    history = []
  }

  // MARK: Private

  private static let historyLimit = 100

  private func members(of clips: [Clip]) -> [UUID] {
    clips.filter(scope.contains).map(\.id)
  }

  /// Searches the shared order from the current clip, which may have left the view by now.
  private func neighbor(in clips: [Clip], step: Int) -> UUID? {
    guard let currentID, let start = clips.firstIndex(where: { $0.id == currentID }) else {
      return nil
    }

    for distance in 1...clips.count {
      let index = (start + step * distance + clips.count) % clips.count
      if scope.contains(clips[index]) {
        return clips[index].id
      }
    }

    return nil
  }

  private mutating func drawFirstRound(
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    upcoming = []
    guard ending == .shuffle, let currentID else { return }
    upcoming = members(of: clips).filter { $0 != currentID }.shuffled(using: &generator)
    refillIfNeeded(in: clips, using: &generator)
  }

  /// Draws the next round as soon as the current one is used up, so there is always an "Up next".
  private mutating func refillIfNeeded(
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    guard ending == .shuffle, currentID != nil else { return }

    if upcoming.isEmpty {
      upcoming = members(of: clips).shuffled(using: &generator)
    }

    if upcoming.count > 1, upcoming.first == currentID {
      upcoming.swapAt(0, Int.random(in: 1..<upcoming.count, using: &generator))
    }
  }

}
