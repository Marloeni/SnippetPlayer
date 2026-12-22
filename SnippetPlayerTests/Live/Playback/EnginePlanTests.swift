import Foundation
import Testing

@testable import SnippetPlayer

struct EnginePlanTests {

  // MARK: Lifecycle

  init() {
    func item(_ number: Int, _ clip: Clip) -> PlayItem {
      PlayItem(ref: PlayRef(number: number, clipID: clip.id), clip: clip)
    }

    let clips = (0..<3).map { _ in
      Clip(id: UUID(), kind: .audio, mediaFilename: "media.wav", duration: 10, loudness: -16)
    }

    a1 = item(1, clips[0])
    a3 = item(3, clips[0])
    b2 = item(2, clips[1])
    c2 = item(2, clips[2])
    playing = EngineState(current: a1.ref, next: b2.ref, isPlaying: true, remaining: 5)
  }

  // MARK: Internal

  @Test
  func `loads when nothing is loaded`() {
    #expect(steps(EngineState(), current: a1, next: b2, isPlaying: false) == [.load(a1, next: b2, isPlaying: false)])
    #expect(steps(EngineState(), current: nil, next: nil, isPlaying: false) == [])
  }

  @Test
  func `unloads when the clip is gone`() {
    #expect(steps(playing, current: nil, next: nil, isPlaying: false) == [.unload])
  }

  @Test
  func `does nothing when everything matches`() {
    #expect(steps(playing, current: a1, next: b2, isPlaying: true) == [])
  }

  @Test
  func `ignores changes to the clip's name`() {
    var clip = a1.clip
    clip.name = "Forest one"

    #expect(steps(playing, current: PlayItem(ref: a1.ref, clip: clip), next: b2, isPlaying: true) == [])
  }

  @Test
  func `pauses and resumes the same clip`() {
    var paused = playing
    paused.isPlaying = false

    #expect(steps(playing, current: a1, next: b2, isPlaying: false) == [.setPlaying(false)])
    #expect(steps(paused, current: a1, next: b2, isPlaying: true) == [.setPlaying(true)])
  }

  @Test
  func `exchanges the next clip without touching the current one`() {
    #expect(steps(playing, current: a1, next: c2, isPlaying: true) == [.setNext(c2)])
    #expect(steps(playing, current: a1, next: nil, isPlaying: true) == [.setNext(nil)])
  }

  @Test
  func `knows the next clip before resuming and after pausing`() {
    var paused = playing
    paused.isPlaying = false

    #expect(steps(paused, current: a1, next: c2, isPlaying: true) == [.setNext(c2), .setPlaying(true)])
    #expect(steps(playing, current: a1, next: c2, isPlaying: false) == [.setPlaying(false), .setNext(c2)])
  }

  @Test
  func `keeps the preloaded clip just before the end`() {
    var ending = playing
    ending.remaining = 0.1

    #expect(steps(ending, current: a1, next: c2, isPlaying: true) == [])
    #expect(steps(ending, current: a1, next: c2, isPlaying: false) == [.setPlaying(false), .setNext(c2)])

    ending.next = nil
    #expect(steps(ending, current: a1, next: c2, isPlaying: true) == [.setNext(c2)])
  }

  @Test
  func `loads a clip the user jumped to`() {
    #expect(steps(playing, current: c2, next: a3, isPlaying: true) == [.load(c2, next: a3, isPlaying: true)])
  }

  @Test
  func `loads another clip with the number the engine advanced to`() {
    let advanced = EngineState(current: b2.ref, next: nil, isPlaying: true)

    #expect(steps(advanced, current: c2, next: a3, isPlaying: true) == [.load(c2, next: a3, isPlaying: true)])
  }

  @Test
  func `stays ahead of a reducer that doesn't know about the advance yet`() {
    let advanced = EngineState(current: b2.ref, next: nil, isPlaying: true)

    #expect(steps(advanced, current: a1, next: c2, isPlaying: true) == [])
    #expect(steps(advanced, current: a1, next: b2, isPlaying: false) == [.setPlaying(false)])
  }

  @Test
  func `only sets the next clip after the reducer caught up`() {
    let advanced = EngineState(current: b2.ref, next: nil, isPlaying: true)

    #expect(steps(advanced, current: b2, next: a3, isPlaying: true) == [.setNext(a3)])
  }

  // MARK: Private

  private let a1: PlayItem
  private let a3: PlayItem
  private let b2: PlayItem
  private let c2: PlayItem
  private let playing: EngineState

  private func steps(_ state: EngineState, current: PlayItem?, next: PlayItem?, isPlaying: Bool) -> [EngineStep] {
    EnginePlan.steps(from: state, to: PlaybackIntent(current: current, next: next, isPlaying: isPlaying))
  }

}
