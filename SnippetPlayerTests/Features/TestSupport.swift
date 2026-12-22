import ComposableArchitecture
import Foundation

@testable import SnippetPlayer

typealias AppTestStore = TestStore<AppFeature.State, AppFeature.Action>

// MARK: - ClientCalls

/// What the reducer asked its clients to do.
struct ClientCalls: Sendable {

  // MARK: Internal

  struct Seek: Equatable {
    var ref: PlayRef
    var position: TimeInterval
  }

  let intents = LockIsolated([(value: PlaybackIntent, number: Int)]())
  let nowPlaying = LockIsolated([(value: NowPlaying?, number: Int)]())
  let saves = LockIsolated([(value: StoredLibrary, number: Int)]())
  let seeks = LockIsolated([Seek]())

  /// The one the engine would follow, because outdated numbers are ignored.
  var intent: PlaybackIntent? {
    latest(intents.value)
  }

  var lockScreen: NowPlaying? {
    latest(nowPlaying.value).flatMap(\.self)
  }

  var saved: StoredLibrary? {
    latest(saves.value)
  }

  // MARK: Private

  private func latest<Value>(_ calls: [(value: Value, number: Int)]) -> Value? {
    calls.max { $0.number < $1.number }?.value
  }

}

// MARK: - Test store

let testDate = Date(timeIntervalSince1970: 1_000_000)

@MainActor
func makeStore(
  _ state: AppFeature.State = AppFeature.State(),
  calls: ClientCalls = ClientCalls(),
  dependencies: (inout DependencyValues) -> Void = { _ in },
) -> AppTestStore {
  TestStore(initialState: state) {
    AppFeature()
  } withDependencies: {
    $0.playback.apply = { intent, number in
      calls.intents.withValue { $0.append((intent, number)) }
    }

    $0.playback.seek = { ref, position, _ in
      calls.seeks.withValue { $0.append(ClientCalls.Seek(ref: ref, position: position)) }
    }

    $0.nowPlaying.update = { info, number in
      calls.nowPlaying.withValue { $0.append((info, number)) }
    }

    $0.library.save = { library, number in
      calls.saves.withValue { $0.append((library, number)) }
    }

    $0.date = .constant(testDate)
    $0.uuid = .incrementing
    $0.withRandomNumberGenerator = WithRandomNumberGenerator(SeededGenerator(seed: 1))
    dependencies(&$0)
  }
}

extension AppFeature.State {
  var currentLetter: Character? {
    currentClip?.id.letter
  }

  var nextLetter: Character? {
    intent.next?.clip.id.letter
  }

  /// A loaded library with one clip per letter. Uppercase letters are favorites.
  static func loaded(
    _ letters: String,
    current: Character? = nil,
    isPlaying: Bool = false,
    scope: ClipScope = .all,
    ending: EndingMode = .playNext,
    filter: ClipScope = .all,
  ) -> Self {
    var state = Self()
    state.isLoaded = true
    state.library = Library(clips: .letters(letters))
    state.isPlaying = isPlaying
    state.filter = filter

    var generator = SeededGenerator(seed: 7)
    state.queue.setEnding(ending, in: state.library.clips, using: &generator)

    if let current {
      state.queue.start(.letter(current), scope: scope, in: state.library.clips, using: &generator)
    }

    return state
  }

  /// Expects a newly loaded clip, outside of shuffle.
  mutating func expectLoaded(_ letter: Character, number: Int, scope: ClipScope? = nil) {
    var generator = SeededGenerator(seed: 0)
    queue.start(.letter(letter), scope: scope ?? queue.scope, in: [], using: &generator)
    playNumber = number
    clock = .zero
  }

  /// Expects another choice, outside of shuffle.
  mutating func expectEnding(_ ending: EndingMode) {
    var generator = SeededGenerator(seed: 0)
    queue.setEnding(ending, in: [], using: &generator)
  }
}

extension PlayRef {
  init(_ number: Int, _ letter: Character) {
    self.init(number: number, clipID: .letter(letter))
  }
}

extension PlaybackClock {
  static func playing(at position: TimeInterval) -> Self {
    PlaybackClock(position: position, date: testDate, isAdvancing: true)
  }

  static func paused(at position: TimeInterval) -> Self {
    PlaybackClock(position: position, date: testDate, isAdvancing: false)
  }
}
