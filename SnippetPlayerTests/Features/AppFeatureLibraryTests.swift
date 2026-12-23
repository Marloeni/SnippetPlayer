import ComposableArchitecture
import Foundation
import Testing

@testable import SnippetPlayer

// MARK: - AppFeatureLibraryTests

@MainActor
struct AppFeatureLibraryTests {

  @Test(arguments: [false, true])
  func `restores the last clip paused, with its view and repeat`(repeatsOne: Bool) async {
    let calls = ClientCalls()

    let stored = StoredLibrary(
      clips: .letters("AbCdE"),
      repeatsOne: repeatsOne,
      scope: .favorites,
      currentID: .letter("C"),
    )

    let store = makeStore(calls: calls) { $0.launch(stored) }

    await store.send(.task)

    await store.receive(\.loaded) {
      $0.isLoaded = true
      $0.library = Library(clips: .letters("AbCdE"))
      $0.queue.setRepeatsOne(repeatsOne)
      $0.expectLoaded("C", number: 0, scope: .favorites)
    }

    await store.finish()

    #expect(calls.intent?.current?.ref == PlayRef(0, "C"))
    #expect(calls.intent?.next?.ref == PlayRef(1, repeatsOne ? "C" : "E"))
    #expect(calls.intent?.isPlaying == false)
    #expect(calls.lockScreen?.clock == .zero)
    #expect(calls.saves.value.isEmpty)
  }

  @Test(arguments: [false, true])
  func `restores shuffle, with or without repeat`(repeatsOne: Bool) async {
    let stored = StoredLibrary(
      clips: .letters("abcd"),
      isShuffled: true,
      repeatsOne: repeatsOne,
      currentID: .letter("c"),
    )

    let store = makeStore { $0.launch(stored) }
    store.exhaustivity = .off
    await store.send(.task)
    await store.receive(\.loaded)
    #expect(store.state.currentLetter == "c")
    #expect(Set(store.state.queue.upcoming.letters) == ["a", "b", "d"])
    #expect(store.state.queue.repeatsOne == repeatsOne)
    #expect(store.state.stored == stored)
    await store.finish()
  }

  @Test(arguments: [
    // (clips, stored view, loaded clip, view afterwards)
    ("bAc", ClipScope.all, "b", ClipScope.all),
    ("bAc", .favorites, "A", .favorites),
    ("bc", .favorites, "b", .all),
  ] as [(String, ClipScope, Character, ClipScope)])
  func `loads the first clip if the last one is gone`(
    letters: String,
    scope: ClipScope,
    current: Character,
    expectedScope: ClipScope,
  ) async {
    let stored = StoredLibrary(clips: .letters(letters), scope: scope, currentID: .letter("x"))
    let store = makeStore { $0.launch(stored) }
    await store.send(.task)

    await store.receive(\.loaded) {
      $0.isLoaded = true
      $0.library = Library(clips: .letters(letters))
      $0.expectLoaded(current, number: 0, scope: expectedScope)
    }

    await store.finish()
  }

  @Test
  func `loads no clip if none was ever played`() async {
    let store = makeStore { $0.launch(StoredLibrary(clips: .letters("abc"), repeatsOne: true)) }
    await store.send(.task)

    await store.receive(\.loaded) {
      $0.isLoaded = true
      $0.library = Library(clips: .letters("abc"))
      $0.queue.setRepeatsOne(true)
    }

    await store.finish()
  }

  @Test(arguments: [nil, StoredLibrary()])
  func `starts empty without a library or without clips`(stored: StoredLibrary?) async {
    let calls = ClientCalls()
    let store = makeStore(calls: calls) { $0.launch(stored) }
    await store.send(.task)
    await store.receive(\.loaded) { $0.isLoaded = true }
    await store.finish()
    #expect(store.state.currentClip == nil)
    #expect(calls.intents.value.isEmpty)
    #expect(calls.nowPlaying.value.isEmpty)
    #expect(calls.saves.value.isEmpty)
  }

  @Test
  func `an unreadable library is read again and never overwritten`() async {
    let calls = ClientCalls()
    let clock = TestClock()
    let attempts = LockIsolated(0)
    let store = makeStore(calls: calls) {
      $0.launch(nil)
      $0.continuousClock = clock

      $0.library.load = {
        attempts.withValue { $0 += 1 }

        if attempts.value < 3 {
          throw CocoaError(.fileReadNoPermission)
        }

        return StoredLibrary(clips: .letters("a"), currentID: .letter("a"))
      }
    }

    await store.send(.task)
    await store.send(.player(.repeatButtonTapped)) { $0.queue.setRepeatsOne(true) }
    await clock.advance(by: .seconds(1))
    #expect(!store.state.isLoaded)
    #expect(calls.saves.value.isEmpty)

    await clock.advance(by: .seconds(2))

    await store.receive(\.loaded) {
      $0.isLoaded = true
      $0.library = Library(clips: .letters("a"))
      $0.queue.setRepeatsOne(false)
      $0.expectLoaded("a", number: 0)
    }

    await store.finish()
    #expect(attempts.value == 3)
  }

  @Test
  func `a failed save is tried again with the next change`() async {
    let saved = LockIsolated([StoredLibrary]())
    let store = makeStore(.loaded("ab")) {
      $0.library.save = { library, _ in
        saved.withValue { $0.append(library) }
        throw CocoaError(.fileWriteOutOfSpace)
      }
    }

    await store.send(.player(.favoriteButtonTapped(.letter("a")))) { $0.library.toggleFavorite(.letter("a")) }
    await store.finish()
    await store.send(.player(.favoriteButtonTapped(.letter("b")))) { $0.library.toggleFavorite(.letter("b")) }
    await store.finish()
    #expect(saved.value.last?.clips.map(\.isFavorite) == [true, true])
  }

  @Test
  func `saves nothing while clips play on in the same state`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("ab", current: "a"), calls: calls)
    await store.send(.player(.playPauseButtonTapped)) { $0.isPlaying = true }
    await store.send(.playback(.clock(PlayRef(0, "a"), .playing(at: 1)))) { $0.clock = .playing(at: 1) }
    await store.finish()
    #expect(calls.saves.value.isEmpty)
  }

  @Test
  func `listens to the engine and the Lock Screen, also after appearing again`() async {
    let (events, eventContinuation) = AsyncStream<PlaybackEvent>.makeStream()
    let (commands, commandContinuation) = AsyncStream<RemoteCommand>.makeStream()
    let store = makeStore(.loaded("ab", current: "a")) {
      $0.playback.events = { events }
      $0.nowPlaying.commands = { commands }
    }

    // A loaded library isn't read again.
    await store.send(.task)
    commandContinuation.yield(.play)
    await store.receive(\.remote, .play) { $0.isPlaying = true }
    eventContinuation.yield(.advanced(PlayRef(1, "b")))
    await store.receive(\.playback, .advanced(PlayRef(1, "b"))) { $0.expectLoaded("b", number: 1) }

    eventContinuation.finish()
    commandContinuation.finish()
    await store.finish()
  }

  @Test
  func `numbers every call to the clients in order`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true), calls: calls)
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("b", number: 1) }
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("c", number: 2) }
    await store.finish()

    let numbers = calls.intents.value.map(\.number) + calls.nowPlaying.value.map(\.number) + calls.saves.value.map(\.number)
    #expect(Set(numbers).count == 6)
    #expect(calls.intent?.current?.ref == PlayRef(2, "c"))
  }

}

extension DependencyValues {
  /// Clients that have nothing to report after reading the library.
  fileprivate mutating func launch(_ stored: StoredLibrary?) {
    library.load = { stored }
    playback.events = { .finished }
    nowPlaying.commands = { .finished }
  }
}
