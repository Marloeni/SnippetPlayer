import ComposableArchitecture
import Foundation

/// What the engine reports. Its events can cross with what the user just did, so those about
/// another play-through are ignored.
extension AppFeature {

  // MARK: Internal

  func handlePlayback(_ event: PlaybackEvent, _ state: inout State) {
    switch event {
    case .advanced(let ref):
      guard state.queue.currentID != nil, ref.number == state.playNumber + 1 else { return }

      if state.library[ref.clipID] != nil {
        // Follows the engine even if "Up next" just changed, because this is what can be heard.
        jump(to: ref.clipID, &state)
      } else {
        // The clip was deleted just as it started, and its number is used up.
        state.playNumber += 1
        playOn(&state)
      }

    case .finished(let ref):
      guard ref == state.currentRef else { return }
      playOn(&state)

    case .clock(let ref, let clock):
      guard ref == state.currentRef else { return }
      state.clock = clock

    case .failed(let ref):
      // Stops instead of skipping, which could go on forever.
      guard ref == state.currentRef, let clip = state.currentClip else { return }
      let position = state.clock.position(at: now, duration: clip.duration)
      state.clock = PlaybackClock(position: position, date: now, isAdvancing: false)
      pause(&state)

    case .interruptionBegan:
      guard state.isPlaying else { return }
      state.isPlaying = false
      state.resumesAfterInterruption = true

    case .interruptionEnded(let shouldResume):
      if shouldResume, state.resumesAfterInterruption, state.queue.currentID != nil {
        state.isPlaying = true
      }

      state.resumesAfterInterruption = false

    case .outputDisconnected:
      pause(&state)
    }
  }

  // MARK: Private

  private func pause(_ state: inout State) {
    state.isPlaying = false
    state.resumesAfterInterruption = false
  }

  /// For when the engine had nothing to go on with, or something that is gone.
  private func playOn(_ state: inout State) {
    guard let next = state.upNext else { return }
    jump(to: next.id, &state)
  }

}
