import ComposableArchitecture
import Foundation

/// The player's controls, wherever they are shown, and the dialogs they open.
extension AppFeature {

  // MARK: Internal

  func handlePlayer(_ action: Player, _ state: inout State) -> Effect<Action> {
    switch action {
    case .barTapped:
      state.isPlayerPresented = state.currentClip != nil

    case .dismissed:
      state.isPlayerPresented = false

    case .playPauseButtonTapped:
      setPlaying(!state.isPlaying, &state)

    case .nextButtonTapped:
      skip(&state)

    case .previousButtonTapped:
      return goBack(&state)

    case .seeked(let position):
      return seek(to: position, &state)

    case .shuffleButtonTapped:
      changeQueue(&state) { queue, clips, generator in
        queue.setShuffled(!queue.isShuffled, in: clips, using: &generator)
      }

    case .repeatButtonTapped:
      state.queue.setRepeatsOne(!state.queue.repeatsOne)

    case .favoriteButtonTapped(let id):
      changeLibrary(&state) { $0.toggleFavorite(id) }

    case .renameButtonTapped(let id):
      guard let clip = state.library[id] else { return .none }
      state.dialog = .rename(id, draft: clip.name ?? "")

    case .deleteButtonTapped(let id):
      guard state.library[id] != nil else { return .none }
      state.dialog = .delete(id)
    }

    return .none
  }

  func handleRemote(_ command: RemoteCommand, _ state: inout State) -> Effect<Action> {
    switch command {
    case .play:
      setPlaying(true, &state)
    case .pause:
      setPlaying(false, &state)
    case .toggle:
      setPlaying(!state.isPlaying, &state)
    case .next:
      skip(&state)
    case .previous:
      return goBack(&state)
    case .seek(let position):
      return seek(to: position, &state)
    }

    return .none
  }

  func handleDialog(_ action: DialogAction, _ state: inout State) {
    switch action {
    case .draftChanged(let draft):
      guard case .rename(let id, _) = state.dialog else { return }
      state.dialog = .rename(id, draft: draft)

    case .renameConfirmed:
      guard case .rename(let id, let draft) = state.dialog else { return }
      state.dialog = nil
      changeLibrary(&state) { $0.rename(id, to: draft) }

    case .deleteConfirmed:
      guard case .delete(let id) = state.dialog else { return }
      state.dialog = nil
      delete(id, &state)

    case .dismissed:
      state.dialog = nil
    }
  }

  /// Only for what the user asked for. It overrules resuming after an interruption.
  func setPlaying(_ isPlaying: Bool, _ state: inout State) {
    state.resumesAfterInterruption = false
    state.isPlaying = isPlaying && state.queue.currentID != nil
  }

  /// Loads another clip, or the same one from its beginning. Whether it plays stays the same.
  func jump(to id: UUID, _ state: inout State) {
    state.playNumber += 1
    state.clock = .zero

    changeQueue(&state) { queue, clips, generator in
      queue.advance(to: id, in: clips, using: &generator)
    }
  }

  // MARK: Private

  private func skip(_ state: inout State) {
    state.resumesAfterInterruption = false
    guard let id = state.queue.skipTarget(in: state.library.clips) else { return }
    jump(to: id, &state)
  }

  private func goBack(_ state: inout State) -> Effect<Action> {
    state.resumesAfterInterruption = false
    guard let clip = state.currentClip else { return .none }

    guard
      state.clock.position(at: now, duration: clip.duration) <= 3,
      state.queue.previousTarget(in: state.library.clips) != nil
    else {
      return seek(to: 0, &state)
    }

    state.playNumber += 1
    state.clock = .zero

    changeQueue(&state) { queue, clips, generator in
      queue.goBack(in: clips, using: &generator)
    }

    return .none
  }

  private func seek(to position: TimeInterval, _ state: inout State) -> Effect<Action> {
    guard let clip = state.currentClip, let ref = state.currentRef, position.isFinite else { return .none }
    let target = min(max(0, position), clip.duration)

    // Shown right away, so the slider doesn't jump back until the engine answers.
    state.clock = PlaybackClock(position: target, date: now, isAdvancing: state.clock.isAdvancing)

    return .run { [number = sequence.next()] _ in
      await playback.seek(ref, target, number)
    }
  }

  private func delete(_ id: UUID, _ state: inout State) {
    let wasCurrent = id == state.queue.currentID
    changeLibrary(&state) { $0.remove(id) }
    guard wasCurrent else { return }
    state.clock = .zero

    if state.queue.currentID != nil {
      state.playNumber += 1
    } else {
      state.isPlaying = false
      state.isPlayerPresented = false
      state.resumesAfterInterruption = false
    }
  }

}
