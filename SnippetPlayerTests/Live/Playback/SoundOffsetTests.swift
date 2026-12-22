import Foundation
import Testing

@testable import SnippetPlayer

struct SoundOffsetTests {

  // MARK: Internal

  @Test(arguments: [0, 1100, 3000, -900])
  func `finds how much later the sound is than in the movie`(frames: Int) async throws {
    // The first is what the engine plays, the second stands in for the movie.
    let sound = try SoundClip(duration: 2) { noise[$0 + 5000] }
    let movie = try SoundClip(duration: 2) { noise[$0 + 5000 + frames] }
    defer {
      sound.remove()
      movie.remove()
    }

    let offset = await SoundOffset.measure(
      sound: ClipFiles.sound(for: sound.clip),
      movie: ClipFiles.sound(for: movie.clip),
    )

    #expect(abs(offset - Double(frames) / 48000) < 0.0001)
  }

  @Test
  func `assumes no offset when the sounds can't be compared`() async throws {
    let silence = try SoundClip.constant(0, duration: 2)
    let sound = try SoundClip(duration: 2) { noise[$0] }
    defer {
      silence.remove()
      sound.remove()
    }

    #expect(await SoundOffset.measure(silence.clip) == 0)

    #expect(
      await SoundOffset.measure(
        sound: ClipFiles.sound(for: sound.clip),
        movie: ClipFiles.sound(for: silence.clip),
      ) == 0
    )
  }

  // MARK: Private

  private let noise: [Float] = {
    var state = UInt64(42)
    return (0..<110_000).map { _ in
      state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
      return Float(state >> 40) / Float(1 << 24) - 0.5
    }
  }()

}
