import ComposableArchitecture
import Foundation
import Testing

@testable import SnippetPlayer

@MainActor
struct AppFeaturePlayerTests {

  // MARK: Internal

  @Test
  func `next goes through the list and starts over`() async {
    let store = makeStore(.loaded("abc", current: "b", isPlaying: true))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("c", number: 1) }
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("a", number: 2) }
    await store.finish()
  }

  @Test
  func `skipping while paused stays paused`() async {
    let store = makeStore(.loaded("abc", current: "a"))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("b", number: 1) }
    await store.send(.player(.previousButtonTapped)) { $0.expectLoaded("a", number: 2) }
    #expect(!store.state.isPlaying)
    await store.finish()
  }

  @Test(arguments: [0, 3.0])
  func `previous goes back within the first 3 seconds`(position: TimeInterval) async {
    var state = AppFeature.State.loaded("abc", current: "b", isPlaying: true)
    state.clock = .playing(at: position)
    let store = makeStore(state)
    await store.send(.player(.previousButtonTapped)) { $0.expectLoaded("a", number: 1) }
    await store.finish()
  }

  @Test(arguments: [
    ("abc", "a", ClipScope.all),
    ("a", "a", .all),
    ("aBcD", "B", .favorites),
  ] as [(String, Character, ClipScope)])
  func `previous restarts the first clip of the view`(
    letters: String,
    current: Character,
    scope: ClipScope,
  ) async {
    var state = AppFeature.State.loaded(letters, current: current, isPlaying: true, scope: scope)
    state.clock = .playing(at: 1)
    let calls = ClientCalls()
    let store = makeStore(state, calls: calls)
    await store.send(.player(.previousButtonTapped)) { $0.clock = .playing(at: 0) }
    await store.finish()
    #expect(calls.seeks.value == [ClientCalls.Seek(ref: PlayRef(0, current), position: 0)])
    #expect(calls.intents.value.isEmpty)
  }

  @Test
  func `previous restarts the clip later on`() async {
    var state = AppFeature.State.loaded("abc", current: "b", isPlaying: true)

    // Reported 2 seconds ago, so it is at 3.5 now.
    state.clock = PlaybackClock(position: 1.5, date: testDate - 2, isAdvancing: true)
    let calls = ClientCalls()
    let store = makeStore(state, calls: calls)

    await store.send(.player(.previousButtonTapped)) { $0.clock = .playing(at: 0) }
    await store.finish()
    #expect(calls.seeks.value == [ClientCalls.Seek(ref: PlayRef(0, "b"), position: 0)])
    #expect(calls.intents.value.isEmpty)
  }

  @Test
  func `previous restarts the clip when shuffle has nothing to go back to`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "b", isShuffled: true), calls: calls)
    await store.send(.player(.previousButtonTapped)) { $0.clock = .paused(at: 0) }
    await store.finish()
    #expect(calls.seeks.value.map(\.position) == [0])
  }

  @Test
  func `next and previous stay in favorites`() async {
    let store = makeStore(.loaded("AbCdE", current: "C", isPlaying: true, scope: .favorites))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("E", number: 1) }
    await store.send(.player(.previousButtonTapped)) { $0.expectLoaded("C", number: 2) }
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("E", number: 3) }
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("A", number: 4) }
    await store.finish()
  }

  @Test
  func `skipping the only clip restarts it`() async {
    let store = makeStore(.loaded("a", current: "a", isPlaying: true))
    await store.send(.player(.nextButtonTapped)) { $0.playNumber = 1 }
    await store.finish()
  }

  @Test
  func `controls do nothing without a clip`() async {
    let store = makeStore(.loaded(""))
    await store.send(.player(.barTapped))
    await store.send(.player(.playPauseButtonTapped))
    await store.send(.player(.nextButtonTapped))
    await store.send(.player(.previousButtonTapped))
    await store.send(.player(.seeked(3)))
    await store.send(.remote(.play))
    await store.send(.remote(.toggle))
  }

  @Test
  func `repeat changes only what follows on its own`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true), calls: calls)
    let current = store.state.intent.current

    await store.send(.player(.repeatButtonTapped)) { $0.queue.setRepeatsOne(true) }
    #expect(store.state.intent.next?.ref == PlayRef(1, "a"))
    await store.finish()
    #expect(calls.saved?.repeatsOne == true)

    await store.send(.player(.repeatButtonTapped)) { $0.queue.setRepeatsOne(false) }
    #expect(store.state.intent.next?.ref == PlayRef(1, "b"))
    await store.finish()
    #expect(calls.saved?.repeatsOne == false)
    #expect(calls.intents.value.allSatisfy { $0.value.current == current && $0.value.isPlaying })
  }

  @Test
  func `shuffle changes only what follows`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true), calls: calls)
    let current = store.state.intent.current
    let inOrder = store.state.queue

    // The order is random, so it can't be expected exactly.
    store.exhaustivity = .off
    await store.send(.player(.shuffleButtonTapped))
    store.exhaustivity = .on
    #expect(store.state.queue.isShuffled)
    #expect(Set(store.state.queue.upcoming.letters) == ["b", "c"])
    #expect(store.state.upNext?.id == store.state.queue.upcoming.first)
    await store.finish()
    #expect(calls.saved?.isShuffled == true)

    await store.send(.player(.shuffleButtonTapped)) { $0.queue = inOrder }
    await store.finish()
    #expect(calls.saved?.isShuffled == false)
    #expect(calls.intents.value.allSatisfy { $0.value.current == current && $0.value.isPlaying })
  }

  @Test
  func `shuffle and repeat are independent`() async {
    let store = makeStore(.loaded("abcde", current: "a", isShuffled: true))
    let upcoming = store.state.queue.upcoming

    await store.send(.player(.repeatButtonTapped)) { $0.queue.setRepeatsOne(true) }
    #expect(store.state.queue.isShuffled)
    #expect(store.state.queue.upcoming == upcoming)

    store.exhaustivity = .off
    await store.send(.player(.shuffleButtonTapped))
    #expect(!store.state.queue.isShuffled)
    #expect(store.state.queue.repeatsOne)
    #expect(store.state.nextLetter == "a")
    await store.finish()
  }

  @Test(arguments: [AppFeature.Player.shuffleButtonTapped, .repeatButtonTapped])
  func `shuffle and repeat never start playback`(button: AppFeature.Player) async {
    let store = makeStore(.loaded("abc", current: "a"))
    store.exhaustivity = .off

    for _ in 0..<2 {
      await store.send(.player(button))
      #expect(!store.state.isPlaying)
      #expect(store.state.currentRef == PlayRef(0, "a"))
    }

    await store.finish()
  }

  @Test
  func `skipping while repeating changes the clip, which then repeats`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true, repeatsOne: true))
    await store.send(.player(.nextButtonTapped)) { $0.expectLoaded("b", number: 1) }
    #expect(store.state.intent.next?.ref == PlayRef(2, "b"))
    await store.send(.player(.previousButtonTapped)) { $0.expectLoaded("a", number: 2) }
    #expect(store.state.intent.next?.ref == PlayRef(3, "a"))
    await store.finish()
  }

  @Test
  func `skipping in shuffle plays what is up next, and previous returns`() async {
    let store = makeStore(.loaded("abcde", current: "a", isPlaying: true, isShuffled: true))
    store.exhaustivity = .off
    var heard: [Character?] = ["a"]

    for _ in 0..<4 {
      let next = store.state.nextLetter
      await store.send(.player(.nextButtonTapped))
      #expect(store.state.currentLetter == next)
      heard.append(next)
    }

    #expect(Set(heard) == Set("abcde"))
    #expect(store.state.nextLetter != heard.last ?? nil)
    await store.send(.player(.previousButtonTapped))
    #expect(store.state.currentLetter == heard[3])
    #expect(store.state.nextLetter == heard[4])
    await store.finish()
  }

  @Test
  func `opens, closes and pauses`() async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.player(.barTapped)) { $0.isPlayerPresented = true }
    await store.send(.player(.playPauseButtonTapped)) { $0.isPlaying = false }
    await store.send(.player(.playPauseButtonTapped)) { $0.isPlaying = true }
    await store.send(.player(.dismissed)) { $0.isPlayerPresented = false }
    #expect(store.state.isPlaying)
    await store.finish()
  }

  @Test(arguments: [(-5.0, 0.0), (7, 7), (99, 20)])
  func `seeks within the clip`(position: TimeInterval, expected: TimeInterval) async {
    var state = AppFeature.State.loaded("ab", current: "a", isPlaying: true)
    state.clock = .playing(at: 1)
    let calls = ClientCalls()
    let store = makeStore(state, calls: calls)
    await store.send(.player(.seeked(position))) { $0.clock = .playing(at: expected) }
    await store.finish()
    #expect(calls.seeks.value == [ClientCalls.Seek(ref: PlayRef(0, "a"), position: expected)])
  }

  @Test
  func `favorite changes what plays next but not the current clip`() async {
    let store = makeStore(.loaded("AbC", current: "A", isPlaying: true, scope: .favorites))
    await store.send(.player(.favoriteButtonTapped(.letter("b")))) {
      $0.library.toggleFavorite(.letter("b"))
    }

    #expect(store.state.nextLetter == "b")

    await store.send(.player(.favoriteButtonTapped(.letter("A")))) {
      $0.library.toggleFavorite(.letter("A"))
    }

    #expect(store.state.currentRef == PlayRef(0, "A"))
    #expect(store.state.nextLetter == "b")
    #expect(store.state.isPlaying)
    await store.finish()
  }

  @Test
  func `renames with the current name as draft`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("ab", current: "a"), calls: calls)
    await store.send(.player(.renameButtonTapped(.letter("a")))) {
      $0.dialog = .rename(.letter("a"), draft: "")
    }

    await store.send(.dialog(.draftChanged(" Forest one "))) {
      $0.dialog = .rename(.letter("a"), draft: " Forest one ")
    }

    await store.send(.dialog(.renameConfirmed)) {
      $0.dialog = nil
      $0.library.rename(.letter("a"), to: "Forest one")
    }

    // SwiftUI also reports the dismissal of a confirmed dialog.
    await store.send(.dialog(.dismissed))
    await store.finish()
    #expect(calls.saved?.clips.first?.name == "Forest one")
    #expect(calls.lockScreen?.title == "Forest one")

    await store.send(.player(.renameButtonTapped(.letter("a")))) {
      $0.dialog = .rename(.letter("a"), draft: "Forest one")
    }

    await store.send(.dialog(.dismissed)) { $0.dialog = nil }
    await store.finish()
  }

  @Test
  func `deleting asks first`() async {
    let store = makeStore(.loaded("ab", current: "a", isPlaying: true))
    await store.send(.player(.deleteButtonTapped(.letter("a")))) {
      $0.dialog = .delete(.letter("a"))
    }

    await store.send(.dialog(.dismissed)) { $0.dialog = nil }
    await store.send(.dialog(.deleteConfirmed))
    await store.send(.player(.deleteButtonTapped(.letter("x"))))
  }

  @Test(arguments: [true, false])
  func `deleting the current clip loads the next one, playing only if it was`(isPlaying: Bool) async {
    let calls = ClientCalls()
    var state = AppFeature.State.loaded("abc", current: "b", isPlaying: isPlaying)
    state.isPlayerPresented = true
    let store = makeStore(state, calls: calls)

    await delete("b", in: store) {
      $0.expectLoaded("c", number: 1)
      $0.library.remove(.letter("b"))
    }

    #expect(calls.intent?.current?.ref == PlayRef(1, "c"))
    #expect(calls.intent?.next?.ref == PlayRef(2, "a"))
    #expect(calls.intent?.isPlaying == isPlaying)
    #expect(calls.saved?.clips.letters == "ac")
  }

  @Test
  func `deleting the current clip at the end of the list starts over`() async {
    let store = makeStore(.loaded("abc", current: "c", isPlaying: true))
    await delete("c", in: store) {
      $0.expectLoaded("a", number: 1)
      $0.library.remove(.letter("c"))
    }
  }

  @Test
  func `deleting the repeating clip moves on`() async {
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true, repeatsOne: true))
    await delete("a", in: store) {
      $0.expectLoaded("b", number: 1)
      $0.library.remove(.letter("a"))
    }
  }

  @Test
  func `deleting the clip that is up next changes only what follows`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a", isPlaying: true), calls: calls)
    await delete("b", in: store) { $0.library.remove(.letter("b")) }
    #expect(calls.intent?.current?.ref == PlayRef(0, "a"))
    #expect(calls.intent?.next?.ref == PlayRef(1, "c"))
  }

  @Test
  func `deleting in shuffle plays what was announced`() async {
    let store = makeStore(.loaded("abcd", current: "a", isPlaying: true, isShuffled: true))
    store.exhaustivity = .off
    let announced = store.state.nextLetter
    await store.send(.player(.deleteButtonTapped(.letter("a"))))
    await store.send(.dialog(.deleteConfirmed))
    #expect(store.state.currentLetter == announced)
    #expect(store.state.queue.previousTarget(in: store.state.library.clips) == nil)

    let upNext = store.state.queue.upcoming[0]
    await store.send(.player(.deleteButtonTapped(upNext)))
    await store.send(.dialog(.deleteConfirmed))
    #expect(store.state.currentLetter == announced)
    #expect(store.state.upNext != nil)
    #expect(store.state.upNext?.id != upNext)
    await store.finish()
  }

  @Test
  func `deleting the last clip leaves the empty screen`() async {
    let calls = ClientCalls()
    var state = AppFeature.State.loaded("A", current: "A", isPlaying: true, scope: .favorites, filter: .favorites)
    state.isPlayerPresented = true
    state.clock = .playing(at: 4)
    let store = makeStore(state, calls: calls)

    await delete("A", in: store) {
      $0.library = Library()
      $0.queue.clear()
      $0.isPlaying = false
      $0.isPlayerPresented = false
      $0.clock = .zero
      $0.filter = .all
    }

    #expect(calls.intent == PlaybackIntent())
    #expect(calls.nowPlaying.value.count == 1)
    #expect(calls.lockScreen == nil)
    #expect(calls.saved?.clips.isEmpty == true)
    #expect(calls.saved?.currentID == nil)
  }

  @Test(arguments: [false, true], [true, false])
  func `deleting the only favorite goes on with all clips`(repeatsOne: Bool, isPlaying: Bool) async {
    let calls = ClientCalls()

    let state = AppFeature.State.loaded(
      "aBc",
      current: "B",
      isPlaying: isPlaying,
      scope: .favorites,
      repeatsOne: repeatsOne,
      filter: .favorites,
    )

    let store = makeStore(state, calls: calls)
    await delete("B", in: store) {
      $0.expectLoaded("c", number: 1, scope: .all)
      $0.library.remove(.letter("B"))
    }

    #expect(calls.intent?.isPlaying == isPlaying)
    #expect(calls.intent?.next?.ref == PlayRef(2, repeatsOne ? "c" : "a"))
    #expect(store.state.filter == .favorites)
  }

  @Test
  func `deleting the only favorite in shuffle goes on with all clips`() async {
    let store = makeStore(.loaded("aBc", current: "B", isPlaying: true, scope: .favorites, isShuffled: true))
    store.exhaustivity = .off
    await store.send(.player(.deleteButtonTapped(.letter("B"))))
    await store.send(.dialog(.deleteConfirmed))
    #expect(store.state.currentLetter == "a" || store.state.currentLetter == "c")
    #expect(store.state.playNumber == 1)
    #expect(store.state.isPlaying)
    await store.finish()
  }

  @Test
  func `remote commands do the same as the buttons`() async {
    let calls = ClientCalls()
    let store = makeStore(.loaded("abc", current: "a"), calls: calls)
    await store.send(.remote(.play)) { $0.isPlaying = true }
    await store.send(.remote(.play))
    await store.send(.remote(.pause)) { $0.isPlaying = false }
    await store.send(.remote(.toggle)) { $0.isPlaying = true }
    await store.send(.remote(.next)) { $0.expectLoaded("b", number: 1) }
    await store.send(.remote(.previous)) { $0.expectLoaded("a", number: 2) }
    await store.send(.remote(.seek(5))) { $0.clock = .paused(at: 5) }
    await store.send(.remote(.previous)) { $0.clock = .paused(at: 0) }
    await store.finish()

    #expect(calls.lockScreen == NowPlaying(
      title: "Snippet",
      subtitle: "Snippet Player",
      clipID: .letter("a"),
      duration: 20,
      clock: .paused(at: 0),
      isPlaying: true,
    ))
  }

  // MARK: Private

  private func delete(
    _ letter: Character,
    in store: AppTestStore,
    assert: @escaping (inout AppFeature.State) -> Void,
  ) async {
    await store.send(.player(.deleteButtonTapped(.letter(letter)))) {
      $0.dialog = .delete(.letter(letter))
    }

    await store.send(.dialog(.deleteConfirmed)) {
      $0.dialog = nil
      assert(&$0)
    }

    await store.finish()
  }

}
