import Foundation

/// Decides which clip follows which. Every function takes all clips in the shared order.
///
/// In shuffle, the coming clips are drawn in advance, so "Up next" always names the clip that
/// really follows. Each drawn round holds every clip once. Going back and forth only moves along
/// what was drawn, so it never changes a round.
struct PlaybackQueue: Equatable, Sendable {

  // MARK: Internal

  private(set) var currentID: UUID?

  /// The view playback was started from.
  private(set) var scope = ClipScope.all
  private(set) var ending = EndingMode.playNext

  /// Clips already drawn in shuffle. Empty in the other modes.
  var upcoming: [UUID] {
    drawn.map(\.id)
  }

  /// The clip that "next" loads.
  func skipTarget(in clips: [Clip]) -> UUID? {
    switch ending {
    case .shuffle: drawn.first?.id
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
    case .shuffle: previousIndex(in: clips).map { heard[$0].id }
    case .playNext,
         .repeatOne: neighbor(in: clips, step: -1)
    }
  }

  /// Starts at the clip, or keeps it if it is already current, and plays on in the given view.
  /// In shuffle, "previous" still leads back to what was heard before.
  mutating func start(
    _ id: UUID,
    scope: ClipScope,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    guard id != currentID || scope != self.scope else { return }

    if id != currentID {
      rememberCurrent()
    }

    self.scope = scope
    currentID = id
    startRound(in: clips, using: &generator)
  }

  /// Moves on to a clip, normally the one from ``skipTarget(in:)`` or ``automaticNext(in:)``.
  mutating func advance(
    to id: UUID,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    rememberCurrent()
    currentID = id
    guard ending == .shuffle else { return }

    if let next = drawn.first {
      round = next.round
    }

    if let index = drawn.firstIndex(where: { $0.id == id }) {
      drawn.remove(at: index)
    }

    tidy(in: clips, using: &generator)
  }

  /// Moves to ``previousTarget(in:)``.
  mutating func goBack(in clips: [Clip], using generator: inout some RandomNumberGenerator) {
    guard ending == .shuffle else {
      currentID = previousTarget(in: clips) ?? currentID
      return
    }

    guard let index = previousIndex(in: clips), let currentID else { return }
    drawn.insert(Play(id: currentID, round: round), at: 0)
    self.currentID = heard[index].id
    round = heard[index].round
    heard.removeSubrange(index...)
    tidy(in: clips, using: &generator)
  }

  mutating func setEnding(
    _ ending: EndingMode,
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    guard ending != self.ending else { return }
    self.ending = ending
    heard = []
    startRound(in: clips, using: &generator)
  }

  /// Applies imports, deletions and favorite changes to what comes next. The current clip stays,
  /// unless it was deleted. Then the next one takes its place. Without any favorites left, playback
  /// goes on with all clips.
  mutating func reconcile(
    from old: [Clip],
    to new: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    let oldMembers = Set(members(of: old))

    if scope == .favorites, !new.isEmpty, members(of: new).isEmpty {
      scope = .all
      startRound(in: new, using: &generator)
    } else if ending == .shuffle {
      join(members(of: new).filter { !oldMembers.contains($0) }, using: &generator)
      tidy(in: new, using: &generator)
    }

    guard let currentID, !new.contains(where: { $0.id == currentID }) else { return }

    // The old order still knows where the deleted clip was.
    if let target = skipTarget(in: old), new.contains(where: { $0.id == target }) {
      advance(to: target, in: new, using: &generator)
    } else {
      clear()
    }
  }

  /// Forgets the current clip but keeps the settings.
  mutating func clear() {
    currentID = nil
    round = 0
    drawn = []
    heard = []
  }

  // MARK: Private

  /// A clip's turn in one round of shuffle.
  private struct Play: Equatable {
    let id: UUID
    let round: Int
  }

  private static let heardLimit = 100

  /// The round the current clip belongs to in shuffle. 0 in the other modes.
  private var round = 0

  /// What follows in shuffle: the rest of this round, or the next round once this one is used up.
  /// After going back, it can be both.
  private var drawn = [Play]()

  /// What was heard in shuffle. Clips that left the view stay, because they had their turn.
  private var heard = [Play]()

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

  /// Skips clips that left the view, and the current one, which could otherwise follow itself.
  private func previousIndex(in clips: [Clip]) -> Int? {
    let members = Set(members(of: clips))
    return heard.lastIndex { $0.id != currentID && members.contains($0.id) }
  }

  private mutating func rememberCurrent() {
    guard ending == .shuffle, let currentID else { return }
    heard.append(Play(id: currentID, round: round))
  }

  /// Starts a new round with the current clip.
  private mutating func startRound(
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    let latest = drawn.last?.round ?? round
    drawn = []
    round = 0
    guard ending == .shuffle, let currentID else { return }
    round = latest + 1

    drawn = members(of: clips)
      .filter { $0 != currentID }
      .shuffled(using: &generator)
      .map { Play(id: $0, round: round) }

    tidy(in: clips, using: &generator)
  }

  /// Adds clips to every round that still has clips to come, unless they had their turn in it.
  private mutating func join(_ ids: [UUID], using generator: inout some RandomNumberGenerator) {
    for round in Set(drawn.map(\.round)).sorted() {
      for id in ids {
        let play = Play(id: id, round: round)
        guard
          !heard.contains(play),
          !drawn.contains(play),
          play != currentID.map({ Play(id: $0, round: self.round) }),
          let first = drawn.firstIndex(where: { $0.round == round }),
          let last = drawn.lastIndex(where: { $0.round == round })
        else { continue }

        // Never at the front, so the clip announced as "Up next" stays.
        drawn.insert(play, at: Int.random(in: max(1, first)...last + 1, using: &generator))
      }
    }
  }

  /// Drops clips that are gone, keeps two plays of the same clip apart, and draws the next round as
  /// soon as the current one is used up, so there is always an "Up next".
  private mutating func tidy(
    in clips: [Clip],
    using generator: inout some RandomNumberGenerator,
  ) {
    guard ending == .shuffle, let currentID else { return }
    let existing = Set(clips.map(\.id))
    heard = heard.filter { existing.contains($0.id) }.suffix(max(Self.heardLimit, clips.count))

    let members = members(of: clips)
    let remaining = Set(members)
    drawn.removeAll { !remaining.contains($0.id) }

    var previousID = currentID
    var index = 0
    while index < drawn.count {
      if drawn[index].id == previousID {
        // A round holds each clip once, so any later one of the same round fits.
        let round = drawn[index].round
        let others = drawn.indices.filter { $0 > index && drawn[$0].round == round }

        guard let other = others.randomElement(using: &generator) else {
          drawn.remove(at: index)
          continue
        }

        drawn.swapAt(index, other)
      }

      previousID = drawn[index].id
      index += 1
    }

    if drawn.isEmpty {
      var next = members.shuffled(using: &generator)
      if next.count > 1, next.first == currentID {
        next.swapAt(0, Int.random(in: 1..<next.count, using: &generator))
      }

      drawn = next.map { Play(id: $0, round: round + 1) }
    }
  }

}
