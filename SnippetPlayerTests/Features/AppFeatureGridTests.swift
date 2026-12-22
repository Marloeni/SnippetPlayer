import ComposableArchitecture
import Foundation
import Testing

@testable import SnippetPlayer

// MARK: - AppFeatureGridTests

@MainActor
struct AppFeatureGridTests {
  @Test
  func `tapping a clip plays it and keeps the grid open`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc"), calls: calls)

    await store.send(.grid(.clipTapped(.letter("b")))) {
      $0.expectLoaded("b", number: 1)
      $0.isPlaying = true
    }

    await store.finish()

    #expect(calls.intent == PlaybackIntent(
      current: PlayItem(ref: PlayRef(1, "b"), clip: .fixture("b")),
      next: PlayItem(ref: PlayRef(2, "c"), clip: .fixture("c")),
      isPlaying: true,
      showsVideo: false,
    ))

    #expect(calls.saved?.currentID == .letter("b"))
  }

  @Test
  func `tapping the playing clip opens the player`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true), calls: calls)
    await store.send(.grid(.clipTapped(.letter("a")))) {
      $0.isPlayerPresented = true
    }

    await store.finish()
    #expect(calls.intent?.showsVideo == true)
  }

  @Test
  func `tapping the paused clip resumes it in the grid`() async {
    let store = makeStore(.loaded("abc", current: "a"))
    await store.send(.grid(.clipTapped(.letter("a")))) {
      $0.isPlaying = true
    }

    await store.finish()
  }

  @Test
  func `tapping another clip while paused plays it`() async {
    let store = makeStore(.loaded("abc", current: "a"))
    await store.send(.grid(.clipTapped(.letter("c")))) {
      $0.expectLoaded("c", number: 1)
      $0.isPlaying = true
    }

    await store.finish()
  }

  @Test
  func `tapping an unknown clip or a running import does nothing`() async {
    var state = AppFeature.State.loaded("ab")
    state.library.insertPlaceholders([.letter("x")])
    let store = makeStore(state)
    await store.send(.grid(.clipTapped(.letter("x"))))
    await store.send(.grid(.clipTapped(.letter("y"))))
  }

  @Test
  func `playback covers the view it was started from`() async {
    let store = makeStore(.loaded("AbCdE", current: "A", isPlaying: true))

    await store.send(.grid(.filterButtonTapped)) {
      $0.filter = .favorites
    }

    #expect(store.state.nextLetter == "b")

    // Tapping the playing clip here takes over the view without starting again.
    await store.send(.grid(.clipTapped(.letter("A")))) {
      $0.queue.expectScope(.favorites)
      $0.isPlayerPresented = true
    }

    #expect(store.state.nextLetter == "C")
    #expect(store.state.playNumber == 0)

    await store.send(.grid(.showAllButtonTapped)) {
      $0.filter = .all
    }

    #expect(store.state.nextLetter == "C")

    await store.send(.grid(.clipTapped(.letter("C")))) {
      $0.expectLoaded("C", number: 1, scope: .all)
    }

    #expect(store.state.nextLetter == "d")
    await store.finish()
  }

  @Test
  func `the filter is not available without clips`() async {
    let store = makeStore(.loaded(""))
    await store.send(.grid(.filterButtonTapped))
  }

  @Test(arguments: [
    ("a", MoveTarget.end, "bcda"),
    ("d", .before(.letter("a")), "dabc"),
    ("c", .before(.letter("b")), "acbd"),
  ])
  func `reorders all clips`(moved: Character, target: MoveTarget, expected: String) async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abcd", current: "b", isPlaying: true), calls: calls)
    await store.send(.grid(.moved([.letter(moved)], target))) {
      $0.library = Library(clips: .letters(expected))
    }

    await store.finish()

    // Never interrupts, but what comes next follows the new order.
    #expect(store.state.currentRef == PlayRef(0, "b"))
    let position = expected.firstIndex(of: "b") ?? expected.startIndex
    let next = expected[position...].dropFirst().first ?? expected.first
    #expect(calls.intent.map { $0.next?.clip.id.letter == next } ?? true)
    #expect(calls.saved?.clips.letters == expected)
  }

  @Test(arguments: [
    // The example in the spec, then the start and the end.
    ("E", MoveTarget.before(.letter("C")), "AbECd"),
    ("E", .before(.letter("A")), "EAbCd"),
    ("A", .end, "bCdEA"),
  ])
  func `reordering favorites changes the full order and says so`(
    moved: Character,
    target: MoveTarget,
    expected: String,
  ) async {
    let clock = TestClock()
    let store = makeStore(.loaded("AbCdE", filter: .favorites)) {
      $0.continuousClock = clock
    }

    await store.send(.grid(.moved([.letter(moved)], target))) {
      $0.library = Library(clips: .letters(expected))
      $0.isMoveMessageVisible = true
    }

    await clock.advance(by: .seconds(2.5))

    await store.receive(\.moveMessageExpired) {
      $0.isMoveMessageVisible = false
    }

    await store.finish()
  }

  @Test
  func `another move keeps the message for its full time`() async {
    let clock = TestClock()
    let store = makeStore(.loaded("ABC", filter: .favorites)) {
      $0.continuousClock = clock
    }

    await store.send(.grid(.moveLaterTapped(.letter("A")))) {
      $0.library = Library(clips: .letters("BAC"))
      $0.isMoveMessageVisible = true
    }

    await clock.advance(by: .seconds(2))

    await store.send(.grid(.moveLaterTapped(.letter("A")))) {
      $0.library = Library(clips: .letters("BCA"))
    }

    await clock.advance(by: .seconds(2))
    #expect(store.state.isMoveMessageVisible)
    await clock.advance(by: .seconds(0.5))

    await store.receive(\.moveMessageExpired) {
      $0.isMoveMessageVisible = false
    }

    await store.finish()
  }

  @Test
  func `a move without effect shows no message`() async {
    let store = makeStore(.loaded("AbC", filter: .favorites))
    await store.send(.grid(.moved([.letter("C")], .end)))
    await store.send(.grid(.moveEarlierTapped(.letter("A"))))
    await store.send(.grid(.moveLaterTapped(.letter("C"))))
    await store.send(.grid(.moveLaterTapped(.letter("b"))))
  }

  @Test
  func `moves step by step without dragging`() async {
    let store = makeStore(.loaded("abc"))
    await store.send(.grid(.moveLaterTapped(.letter("a")))) {
      $0.library = Library(clips: .letters("bac"))
    }

    await store.send(.grid(.moveLaterTapped(.letter("a")))) {
      $0.library = Library(clips: .letters("bca"))
    }

    await store.send(.grid(.moveEarlierTapped(.letter("a")))) {
      $0.library = Library(clips: .letters("bac"))
    }

    await store.finish()
  }
}

extension PlaybackQueue {
  fileprivate mutating func expectScope(_ scope: ClipScope) {
    guard let currentID else { return }
    var generator = SeededGenerator(seed: 0)
    start(currentID, scope: scope, in: [], using: &generator)
  }
}
