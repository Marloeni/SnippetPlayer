import ComposableArchitecture
import Foundation
import Testing

@testable import SnippetPlayer

// MARK: - AppFeaturePlaybackTests

@MainActor
struct AppFeaturePlaybackTests {

  // MARK: Internal

  @Test
  func `clips follow each other and the list starts over`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "b", isPlaying: true), calls: calls)
    await store.send(.playback(.clock(PlayRef(0, "b"), .playing(at: 19)))) { $0.clock = .playing(at: 19) }
    await store.send(.playback(.advanced(PlayRef(1, "c")))) { $0.expectLoaded("c", number: 1) }
    await store.send(.playback(.advanced(PlayRef(2, "a")))) { $0.expectLoaded("a", number: 2) }
    await store.finish()
    #expect(calls.intent?.next?.ref == PlayRef(3, "b"))
    #expect(calls.saved?.currentID == .letter("a"))
    #expect(calls.lockScreen?.clipID == .letter("a"))
  }

  @Test
  func `repeats as a new play-through`() async {
    let store = makeStore(.loaded("abc", current: "b", isPlaying: true, repeatsOne: true))
    await store.send(.playback(.advanced(PlayRef(1, "b")))) { $0.expectLoaded("b", number: 1) }
    #expect(store.state.intent.next?.ref == PlayRef(2, "b"))
    await store.finish()
  }

  @Test
  func `repeating in shuffle keeps what next leads to`() async {
    let store = makeStore(.loaded("abcde", current: "b", isPlaying: true, isShuffled: true, repeatsOne: true))
    let upcoming = store.state.queue.upcoming

    await store.send(.playback(.advanced(PlayRef(1, "b")))) { $0.expectLoaded("b", number: 1) }
    await store.send(.playback(.finished(PlayRef(1, "b")))) { $0.expectLoaded("b", number: 2) }
    #expect(store.state.queue.upcoming == upcoming)

    store.exhaustivity = .off
    await store.send(.player(.nextButtonTapped))
    #expect(store.state.queue.currentID == upcoming.first)
    #expect(store.state.upNext == store.state.currentClip)
    await store.finish()
  }

  @Test(arguments: [false, true])
  func `favorites continue with favorites`(isShuffled: Bool) async {
    let store = makeStore(.loaded("AbCdE", current: "A", isPlaying: true, scope: .favorites, isShuffled: isShuffled))
    store.exhaustivity = .off
    var heard: Set<Character> = ["A"]

    for _ in 0..<2 {
      guard let next = store.state.intent.next else { break }
      await store.send(.playback(.advanced(next.ref)))
      #expect(store.state.currentLetter == next.clip.id.letter)
      heard.insert(next.clip.id.letter)
    }

    #expect(heard == ["A", "C", "E"])
    await store.finish()
  }

  @Test(arguments: 0..<10)
  func `shuffle always plays what up next showed`(seed: UInt64) async {
    let store = makeStore(.loaded("abcde", current: "a", isPlaying: true, isShuffled: true)) {
      $0.withRandomNumberGenerator = WithRandomNumberGenerator(SeededGenerator(seed: seed))
    }

    store.exhaustivity = .off
    var heard: [Character] = ["a"]

    for _ in 0..<14 {
      guard let shown = store.state.upNext, let next = store.state.intent.next else { break }
      #expect(shown == next.clip)
      await store.send(.playback(.advanced(next.ref)))
      #expect(store.state.currentClip == shown)
      heard.append(shown.id.letter)
    }

    for round in 0..<3 {
      #expect(Set(heard.dropFirst(round * 5).prefix(5)) == Set("abcde"))
    }

    await store.finish()
  }

  @Test
  func `follows the engine even if up next just changed`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true))
    await store.send(.grid(.moved([.letter("b")], .end))) {
      $0.library = Library(clips: .letters("acb"))
    }

    #expect(store.state.nextLetter == "c")
    await store.send(.playback(.advanced(PlayRef(1, "b")))) { $0.expectLoaded("b", number: 1) }
    #expect(store.state.nextLetter == "a")
    await store.finish()
  }

  @Test
  func `skips a clip that was deleted just as it started`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true))
    await delete("b", in: store)
    await store.send(.playback(.advanced(PlayRef(1, "b")))) { $0.expectLoaded("c", number: 2) }
    #expect(store.state.isPlaying)
    await store.finish()
  }

  @Test
  func `skipping just as the next clip starts plays it once`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("b", number: 1) }
    await store.send(.playback(.advanced(PlayRef(1, "b"))))
    await store.send(.playback(.clock(PlayRef(1, "b"), .playing(at: 0.1)))) { $0.clock = .playing(at: 0.1) }
    await store.finish()
  }

  @Test
  func `ignores events about other play-throughs`() async {
    var state = AppFeature.State.loaded("abc", current: "a", isPlaying: true)
    state.playNumber = 5
    let store = makeStore(state)

    for ref in [PlayRef(4, "a"), PlayRef(5, "b"), PlayRef(6, "b")] {
      await store.send(.playback(.clock(ref, .playing(at: 3))))
      await store.send(.playback(.finished(ref)))
      await store.send(.playback(.failed(ref)))
    }

    for ref in [PlayRef(4, "b"), PlayRef(5, "b"), PlayRef(7, "b")] {
      await store.send(.playback(.advanced(ref)))
    }
  }

  @Test
  func `ignores the engine after everything was deleted`() async {
    let store = makeStore(.loaded("a", current: "a", isPlaying: true))
    store.exhaustivity = .off
    await store.send(.player(.deleteButtonTapped(.letter("a"))))
    await store.send(.dialog(.deleteConfirmed))
    store.exhaustivity = .on
    await store.send(.playback(.advanced(PlayRef(1, "a"))))
    await store.send(.playback(.finished(PlayRef(0, "a"))))
    await store.send(.playback(.interruptionEnded(shouldResume: true)))
    await store.finish()
  }

  @Test
  func `stays paused when paused just as the next clip starts`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true))
    await store.send(.player(.playPauseButtonTapped)) { $0.isPlaying = false }
    await store.send(.playback(.advanced(PlayRef(1, "b")))) { $0.expectLoaded("b", number: 1) }
    #expect(!store.state.isPlaying)
    await store.finish()
  }

  @Test(arguments: [false, true])
  func `removing the last heart keeps the clip and goes on with all clips`(repeatsOne: Bool) async {
    let store = makeStore(.loaded("aBc", current: "B", isPlaying: true, scope: .favorites, repeatsOne: repeatsOne))
    await store.send(.player(.favoriteButtonTapped(.letter("B")))) {
      $0.library.toggleFavorite(.letter("B"))
      $0.queue.expectAllClips()
    }

    #expect(store.state.isPlaying)
    #expect(store.state.nextLetter == (repeatsOne ? "B" : "c"))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("c", number: 1) }

    // A new favorite doesn't bring the old view back.
    await store.send(.player(.favoriteButtonTapped(.letter("a")))) {
      $0.library.toggleFavorite(.letter("a"))
    }

    #expect(store.state.queue.scope == .all)
    await store.finish()
  }

  @Test
  func `continues when the engine ended before it knew what follows`() async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.playback(.finished(PlayRef(0, "a")))) { $0.expectLoaded("b", number: 1) }
    #expect(store.state.isPlaying)
    await store.finish()
  }

  @Test
  func `a clip that fails stops playback instead of skipping on`() async {
    var state = AppFeature.State.loaded("abc", current: "a", isPlaying: true)
    state.clock = PlaybackClock(position: 4, date: testDate - 1, isAdvancing: true)
    let store = makeStore(state)
    await store.send(.playback(.failed(PlayRef(0, "a")))) {
      $0.isPlaying = false
      $0.clock = .paused(at: 5)
    }

    await store.finish()
  }

  @Test(arguments: [true, false])
  func `resumes after a call only if iOS allows it`(shouldResume: Bool) async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.playback(.interruptionBegan)) {
      $0.isPlaying = false
      $0.resumesAfterInterruption = true
    }

    // Reported twice by some routes.
    await store.send(.playback(.interruptionBegan))

    await store.send(.playback(.interruptionEnded(shouldResume: shouldResume))) {
      $0.isPlaying = shouldResume
      $0.resumesAfterInterruption = false
    }

    await store.finish()
  }

  @Test
  func `a call while paused starts nothing`() async {
    let store = makeStore(.loaded("ab", current: "a"))
    await store.send(.playback(.interruptionBegan))
    await store.send(.playback(.interruptionEnded(shouldResume: true)))
  }

  @Test(arguments: [
    AppFeature.Action.remote(.pause),
    .remote(.next),
    .remote(.previous),
    .player(.nextButtonTapped),
    .player(.previousButtonTapped),
    .playback(.outputDisconnected),
  ])
  func `does not resume on its own after something else happened`(action: AppFeature.Action) async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    store.exhaustivity = .off
    await store.send(.playback(.interruptionBegan))
    await store.send(action)
    #expect(!store.state.resumesAfterInterruption)
    await store.send(.playback(.interruptionEnded(shouldResume: true)))
    #expect(!store.state.isPlaying)
    await store.finish()
  }

  @Test
  func `playing during an interruption is not paused by its end`() async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.playback(.interruptionBegan)) {
      $0.isPlaying = false
      $0.resumesAfterInterruption = true
    }

    await store.send(.player(.playPauseButtonTapped)) {
      $0.isPlaying = true
      $0.resumesAfterInterruption = false
    }

    await store.send(.playback(.interruptionEnded(shouldResume: false)))
    await store.finish()
  }

  @Test
  func `pauses when headphones are disconnected`() async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.playback(.outputDisconnected)) { $0.isPlaying = false }
    await store.finish()
  }

  /// Random actions against an engine that sometimes reports late.
  @Test(arguments: 0..<60)
  func `state stays consistent whatever happens`(seed: UInt64) async {
    var dice = SeededGenerator(seed: seed)

    let store = makeStore(.loaded("AbCdEf", current: "A", isPlaying: true)) {
      $0.continuousClock = ImmediateClock()
    }

    store.exhaustivity = .off

    for _ in 0..<80 {
      let before = store.state
      let clips = before.library.clips
      guard let id = clips.randomElement(using: &dice)?.id else { break }

      switch Int.random(in: 0..<13, using: &dice) {
      case 0...2:
        guard let next = before.intent.next else { break }
        await store.send(.playback(.advanced(next.ref)))
        #expect(store.state.currentRef == next.ref)

      case 3:
        await store.send(.player(.nextButtonTapped))
        #expect(store.state.isPlaying == before.isPlaying)

      case 4:
        await store.send(.player(.previousButtonTapped))

      case 5:
        await store.send(.grid(.clipTapped(id)))
        #expect(store.state.currentClip?.id == id)
        #expect(store.state.isPlaying)

      case 6:
        await store.send(.player(Bool.random(using: &dice) ? .shuffleButtonTapped : .repeatButtonTapped))
        #expect(store.state.currentRef == before.currentRef)
        #expect(store.state.isPlaying == before.isPlaying)

      case 7:
        await store.send(.player(.favoriteButtonTapped(id)))
        #expect(store.state.currentRef == before.currentRef)

      case 8:
        await store.send(.grid(.filterButtonTapped))

      case 9:
        await store.send(.grid(.moveLaterTapped(id)))
        #expect(store.state.currentRef == before.currentRef)

      case 10:
        guard clips.count > 2 else { break }
        await store.send(.player(.deleteButtonTapped(id)))
        await store.send(.dialog(.deleteConfirmed))

        if id != before.queue.currentID {
          #expect(store.state.currentRef == before.currentRef)
        }

        // The engine may already have started what was just deleted.
        if let next = before.intent.next, Bool.random(using: &dice) {
          await store.send(.playback(.advanced(next.ref)))
        }

      case 11:
        await store.send(.player(.playPauseButtonTapped))

      default:
        guard let ref = before.currentRef else { break }
        await store.send(.playback(.finished(ref)))
      }

      check(store.state)
    }

    await store.skipReceivedActions(strict: false)
    await store.finish()
  }

  // MARK: Private

  private func check(_ state: AppFeature.State) {
    let clips = state.library.clips
    let members = Set(clips.filter(state.queue.scope.contains).map(\.id))

    #expect((state.queue.currentID == nil) == (state.currentClip == nil))
    #expect(!state.isPlaying || state.currentClip != nil)
    #expect(!state.isPlayerPresented || state.currentClip != nil)
    #expect(state.intent.next?.clip == state.upNext)
    #expect(state.intent.next.map { $0.ref.number == state.playNumber + 1 } ?? true)
    #expect(Set(state.queue.upcoming).isSubset(of: members))

    if !state.queue.repeatsOne, let next = state.upNext {
      #expect(members.contains(next.id))
      #expect(next.id != state.currentClip?.id || members.count == 1)
    }
  }

  private func delete(_ letter: Character, in store: AppTestStore) async {
    await store.send(.player(.deleteButtonTapped(.letter(letter)))) {
      $0.dialog = .delete(.letter(letter))
    }

    await store.send(.dialog(.deleteConfirmed)) {
      $0.dialog = nil
      $0.library.remove(.letter(letter))
    }
  }

}

extension PlaybackQueue {
  fileprivate mutating func expectAllClips() {
    guard let currentID else { return }
    var generator = SeededGenerator(seed: 0)
    start(currentID, scope: .all, in: [], using: &generator)
  }
}
