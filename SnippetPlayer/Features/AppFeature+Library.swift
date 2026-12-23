import ComposableArchitecture
import Foundation

/// Reading the library, and the one way to change it.
extension AppFeature {

  // MARK: Internal

  func start(_ state: State) -> Effect<Action> {
    .merge(
      .run { send in
        for await event in playback.events() {
          await send(.playback(event))
        }
      }
      .cancellable(id: CancelID.playbackEvents, cancelInFlight: true),
      .run { send in
        for await command in nowPlaying.commands() {
          await send(.remote(command))
        }
      }
      .cancellable(id: CancelID.remoteCommands, cancelInFlight: true),
      state.isLoaded ? .none : load(),
    )
  }

  func restore(_ stored: StoredLibrary?, into state: inout State) {
    guard !state.isLoaded else { return }
    state.isLoaded = true

    guard let stored else { return }
    state.library = Library(clips: stored.clips)
    let clips = state.library.clips

    // The stored clip can be gone, and so can the last favorite.
    let scope = clips.contains(where: stored.scope.contains) ? stored.scope : .all
    let currentID = stored.currentID.flatMap { id in
      state.library[id]?.id ?? clips.first(where: scope.contains)?.id
    }

    changeQueue(&state) { queue, clips, generator in
      queue.setRepeatsOne(stored.repeatsOne)
      queue.setShuffled(stored.isShuffled, in: clips, using: &generator)

      if let currentID {
        queue.start(currentID, scope: scope, in: clips, using: &generator)
      }
    }
  }

  /// Every change goes through here, so what plays next always matches the library.
  @discardableResult
  func changeLibrary<Result>(_ state: inout State, _ change: (inout Library) -> Result) -> Result {
    let old = state.library.clips
    let result = change(&state.library)

    if state.library.clips != old {
      changeQueue(&state) { queue, clips, generator in
        queue.reconcile(from: old, to: clips, using: &generator)
      }
    }

    // The empty screen has no button to turn the filter off.
    if state.library.items.isEmpty {
      state.filter = .all
    }

    return result
  }

  func changeQueue(
    _ state: inout State,
    _ change: @Sendable (inout PlaybackQueue, [Clip], inout any RandomNumberGenerator & Sendable) -> Void,
  ) {
    state.queue = withRandomNumberGenerator { [queue = state.queue, clips = state.library.clips] generator in
      var queue = queue
      change(&queue, clips, &generator)
      return queue
    }
  }

  // MARK: Private

  /// Keeps trying, because the file can be unreadable for a while, for example before the first
  /// unlock. Starting empty instead would overwrite it.
  private func load() -> Effect<Action> {
    .run { send in
      var delay = 1

      while true {
        do {
          let stored = try await library.load()
          await send(.loaded(stored))
          return
        } catch {
          try Task.checkCancellation()
          Self.logger.error("Reading the library failed: \(error)")
        }

        try await continuousClock.sleep(for: .seconds(delay))
        delay = min(delay * 2, 8)
      }
    }
    .cancellable(id: CancelID.loading, cancelInFlight: true)
  }

}
