import AVFoundation
import Testing

@testable import SnippetPlayer

// MARK: - AudioEngineTests

/// Renders the real engine without audio hardware and looks at the samples.
@Suite(.serialized)
struct AudioEngineTests {

  // MARK: Lifecycle

  init() {
    engine = AudioEngine(isOffline: true)
    events = engine.events.stream()
  }

  // MARK: Internal

  @Test
  func `clips follow each other on the exact frame with fades and no gap`() async throws {
    let first = try SoundClip.constant(0.5, duration: 2)
    let second = try SoundClip.constant(0.25, duration: 2)
    defer {
      first.remove()
      second.remove()
    }

    await engine.apply(PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true), sequence: 1)
    let output = try await render(seconds: 4.2)
    let seam = try expectClip(output, from: start(of: output), level: 0.5)
    let end = try expectClip(output, from: seam, level: 0.25)

    #expect(output.dropFirst(end + 10).allSatisfy { abs($0) < 0.001 })

    #expect(await received(4).map(\.kind) == [
      "clock 1",
      "advanced 2",
      "clock 2",
      "finished 2",
    ])
  }

  @Test
  func `a repeated clip fades at both ends too`() async throws {
    let sound = try SoundClip.constant(0.5, duration: 1.5)
    defer { sound.remove() }
    await engine.apply(PlaybackIntent(current: sound.item(1), next: sound.item(2), isPlaying: true), sequence: 1)
    let output = try await render(seconds: 3.1)
    let seam = try expectClip(output, from: start(of: output), level: 0.5)
    _ = try expectClip(output, from: seam, level: 0.5)
  }

  @Test
  func `exchanging the next clip doesn't touch the current one`() async throws {
    let first = try SoundClip.constant(0.5, duration: 2)
    let second = try SoundClip.constant(0.25, duration: 2)
    let third = try SoundClip.constant(0.125, duration: 2)
    defer {
      first.remove()
      second.remove()
      third.remove()
    }

    await engine.apply(PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true), sequence: 1)
    var output = try await render(seconds: 1)
    await engine.apply(PlaybackIntent(current: first.item(1), next: third.item(2), isPlaying: true), sequence: 2)
    output += try await render(seconds: 3.1)
    let seam = try expectClip(output, from: start(of: output), level: 0.5)
    _ = try expectClip(output, from: seam, level: 0.125)
  }

  @Test
  func `a next clip exchanged too late follows after starting again`() async throws {
    let first = try SoundClip.constant(0.5, duration: 2)
    let second = try SoundClip.constant(0.25, duration: 2)
    defer {
      first.remove()
      second.remove()
    }

    await engine.apply(PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true), sequence: 1)
    _ = try await render(seconds: 1.9)
    await engine.apply(PlaybackIntent(current: first.item(1), next: first.item(2), isPlaying: true), sequence: 2)
    await engine.seek(first.item(1).ref, to: 0, sequence: 3)
    let output = try await render(seconds: 3)

    #expect(abs(output[Int(2.8 * 48000)] - 0.5 * outputLevel) < 0.01)
  }

  @Test
  func `a next clip exchanged too late leaves the prepared one, which is reported`() async throws {
    let first = try SoundClip.constant(0.5, duration: 2)
    let second = try SoundClip.constant(0.25, duration: 2)
    let third = try SoundClip.constant(0.125, duration: 2)
    defer {
      first.remove()
      second.remove()
      third.remove()
    }

    await engine.apply(PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true), sequence: 1)
    var output = try await render(seconds: 1.9)
    await engine.apply(PlaybackIntent(current: first.item(1), next: third.item(2), isPlaying: true), sequence: 2)
    output += try await render(seconds: 1)
    let seam = try expectClip(output, from: start(of: output), level: 0.5)

    #expect(abs(output[seam + 24000] - 0.25 * outputLevel) < 0.01)
    #expect(await received(2).last == .advanced(second.item(2).ref))
  }

  @Test(arguments: [AudioSessionEvent.outputDisconnected, .interruptionBegan])
  func `after stopping by itself, only a new wish to play makes sound`(event: AudioSessionEvent) async throws {
    let first = try SoundClip.constant(0.5, duration: 3)
    let second = try SoundClip.constant(0.25, duration: 3)
    defer {
      first.remove()
      second.remove()
    }

    let playing = PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true)
    let paused = PlaybackIntent(current: first.item(1), next: second.item(2))
    await engine.apply(playing, sequence: 1)
    _ = try await render(seconds: 0.5)
    await engine.handle(event)

    // Sent before the reducer heard about it.
    var stale = playing
    stale.next = first.item(2)
    await engine.apply(stale, sequence: 2)
    #expect(try await render(seconds: 0.1).isEmpty)
    await engine.apply(PlaybackIntent(current: second.item(2), isPlaying: true), sequence: 3)
    #expect(try await render(seconds: 0.1).isEmpty)

    var current = paused
    current.current = second.item(2)
    current.next = nil
    await engine.apply(current, sequence: 4)
    current.isPlaying = true
    await engine.apply(current, sequence: 5)
    #expect(try await render(seconds: 0.1).count == 4800)
  }

  @Test
  func `playing again works even if it overtakes the pause`() async throws {
    let sound = try SoundClip.constant(0.5, duration: 3)
    defer { sound.remove() }
    let playing = PlaybackIntent(current: sound.item(1), isPlaying: true)
    await engine.apply(playing, sequence: 1)
    _ = try await render(seconds: 0.5)
    await engine.handle(.interruptionBegan)
    await engine.apply(playing, sequence: 3)
    await engine.apply(PlaybackIntent(current: sound.item(1)), sequence: 2)
    #expect(try await render(seconds: 0.1).count == 4800)
  }

  @Test
  func `playing works after losing headphones while paused`() async throws {
    let sound = try SoundClip.constant(0.5, duration: 3)
    defer { sound.remove() }
    await engine.apply(PlaybackIntent(current: sound.item(1)), sequence: 1)
    await engine.handle(.outputDisconnected)
    await engine.apply(PlaybackIntent(current: sound.item(1), isPlaying: true), sequence: 2)
    #expect(try await render(seconds: 0.1).count == 4800)
  }

  @Test
  func `an outdated intent is ignored`() async throws {
    let first = try SoundClip.constant(0.5, duration: 2)
    let second = try SoundClip.constant(0.25, duration: 2)
    defer {
      first.remove()
      second.remove()
    }

    await engine.apply(PlaybackIntent(current: second.item(2), isPlaying: true), sequence: 5)
    await engine.apply(PlaybackIntent(current: first.item(1), isPlaying: true), sequence: 4)
    let output = try await render(seconds: 1)

    #expect(abs(output[40000] - 0.25 * outputLevel) < 0.01)
  }

  @Test
  func `a seek that overtakes the intent loading its clip still counts`() async throws {
    let sound = try SoundClip(duration: 4) { Float($0) / 192_000 }
    defer { sound.remove() }
    await engine.seek(sound.item(1).ref, to: 2, sequence: 2)
    await engine.apply(PlaybackIntent(current: sound.item(1), isPlaying: true), sequence: 1)
    let output = try await render(seconds: 0.5)

    #expect(abs(output[4800] - 0.525 * outputLevel) < 0.01)
  }

  @Test
  func `a seek counts even if a later intent overtook it`() async throws {
    let sound = try SoundClip(duration: 4) { Float($0) / 192_000 }
    defer { sound.remove() }
    let item = sound.item(1)
    await engine.apply(PlaybackIntent(current: item, isPlaying: true), sequence: 1)
    await engine.apply(PlaybackIntent(current: item, isPlaying: true, showsVideo: true), sequence: 3)
    await engine.seek(item.ref, to: 2, sequence: 2)
    let output = try await render(seconds: 0.5)

    #expect(abs(output[4800] - 0.525 * outputLevel) < 0.01)
  }

  @Test
  func `a finished clip waits at its beginning and can be played again`() async throws {
    let sound = try SoundClip.constant(0.5, duration: 1)
    defer { sound.remove() }
    await engine.apply(PlaybackIntent(current: sound.item(1), isPlaying: true), sequence: 1)
    _ = try await render(seconds: 1.2)
    await engine.apply(PlaybackIntent(current: sound.item(2)), sequence: 2)
    await engine.apply(PlaybackIntent(current: sound.item(2), isPlaying: true), sequence: 3)
    let output = try await render(seconds: 1.1)
    _ = try expectClip(output, from: start(of: output), level: 0.5)

    #expect(await received(5).map(\.kind) == ["clock 1", "finished 1", "clock 1", "clock 2", "clock 2"])
  }

  @Test
  func `seeking while paused and resuming continues there`() async throws {
    let sound = try SoundClip(duration: 4) { Float($0) / 192_000 }
    defer { sound.remove() }
    let item = sound.item(1)
    await engine.apply(PlaybackIntent(current: item), sequence: 1)
    await engine.seek(item.ref, to: 2, sequence: 2)
    await engine.apply(PlaybackIntent(current: item, isPlaying: true), sequence: 3)
    let output = try await render(seconds: 0.5)

    #expect(abs(output[4800] - 0.525 * outputLevel) < 0.01)
    let clocks = await received(3).compactMap(\.clock)
    #expect(clocks.map(\.position) == [0, 2, 2])
    #expect(clocks.map(\.isAdvancing) == [false, false, true])
  }

  @Test
  func `a missing file fails and playing can be tried again`() async throws {
    let sound = try SoundClip.constant(0.5, duration: 2)
    let item = sound.item(1)
    let folder = ClipFiles.folder(for: item.clip.id)
    let away = folder.appendingPathExtension("away")
    defer { sound.remove() }
    try FileManager.default.moveItem(at: folder, to: away)
    await engine.apply(PlaybackIntent(current: item, isPlaying: true), sequence: 1)

    #expect(await received(2).map(\.kind) == ["clock 1", "failed 1"])

    try FileManager.default.moveItem(at: away, to: folder)
    await engine.apply(PlaybackIntent(current: item, isPlaying: true), sequence: 2)
    let output = try await render(seconds: 1)
    #expect(abs(output[40000] - 0.5 * outputLevel) < 0.01)
  }

  @Test
  func `a missing next file is reported when it is its turn`() async throws {
    let first = try SoundClip.constant(0.5, duration: 1)
    let second = try SoundClip.constant(0.5, duration: 1)
    defer { first.remove() }
    second.remove()
    await engine.apply(PlaybackIntent(current: first.item(1), next: second.item(2), isPlaying: true), sequence: 1)
    _ = try await render(seconds: 1.2)

    #expect(await received(4).map(\.kind) == ["clock 1", "advanced 2", "clock 2", "failed 2"])
  }

  @Test
  func `a boosted quiet clip with peaks never clips`() async throws {
    let sound = try SoundClip.sine(0.05, duration: 3, loudness: -45, peaks: 0.95)
    defer { sound.remove() }
    await engine.apply(PlaybackIntent(current: sound.item(1), isPlaying: true), sequence: 1)
    let output = try await render(seconds: 3)

    let highest = output.map(abs).max() ?? 0
    #expect(highest <= 1)
    #expect(highest > 0.5)
  }

  @Test
  func `a quiet and a loud clip sound similar`() async throws {
    // A sine's loudness is about 3 dB below its peak, in both channels together at its peak.
    let quiet = try SoundClip.sine(0.05, duration: 3, loudness: -26)
    let loud = try SoundClip.sine(0.8, duration: 3, loudness: -1.9)
    defer {
      quiet.remove()
      loud.remove()
    }

    await engine.apply(PlaybackIntent(current: quiet.item(1), next: loud.item(2), isPlaying: true), sequence: 1)
    let output = try await render(seconds: 6)
    let difference = 20 * log10(level(output[48000..<96000]) / level(output[192_000..<240_000]))

    #expect(abs(difference) < 0.5)
  }

  // MARK: Private

  private let engine: AudioEngine
  private let events: AsyncStream<PlaybackEvent>

  /// The output is a little lower to leave room for peaks between samples.
  private let outputLevel: Float = 0.89

  private func render(seconds: Double) async throws -> [Float] {
    try await engine.render(Int(seconds * 48000))[0]
  }

  private func received(_ count: Int) async -> [PlaybackEvent] {
    var received = [PlaybackEvent]()
    for await event in events {
      received.append(event)

      if received.count == count {
        break
      }
    }

    return received
  }

  private func level(_ samples: ArraySlice<Float>) -> Float {
    sqrt(samples.lazy.map { $0 * $0 }.reduce(0, +) / Float(samples.count))
  }

  /// The delay of the limiter.
  private func start(of output: [Float]) throws -> Int {
    try #require(output.firstIndex { $0 > 0 }) - 1
  }

  /// Compares every sample with the expected curve and returns where the clip ends.
  private func expectClip(_ output: [Float], from start: Int, level: Float) throws -> Int {
    let end = try #require(
      output[(start + 24000)...].indices.first { output[$0] < 0.0001 }
    )

    let length = Int((Double(end - start) / 24000).rounded()) * 24000
    let envelope = GainEnvelope(totalFrames: length, loudness: -16)
    let largest = (0..<length).lazy.map { frame -> Float in
      // The last few frames may still be inside the limiter when playback stops.
      let sample = start + frame < output.count ? output[start + frame] : 0
      return abs(sample - level * outputLevel * envelope.gain(at: frame))
    }.max() ?? 1

    #expect(largest < 0.005)
    return start + length
  }

}

extension PlaybackEvent {
  fileprivate var kind: String {
    switch self {
    case .advanced(let ref): "advanced \(ref.number)"
    case .finished(let ref): "finished \(ref.number)"
    case .clock(let ref, _): "clock \(ref.number)"
    case .failed(let ref): "failed \(ref.number)"
    case .interruptionBegan: "interruptionBegan"
    case .interruptionEnded: "interruptionEnded"
    case .outputDisconnected: "outputDisconnected"
    }
  }

  fileprivate var clock: PlaybackClock? {
    switch self {
    case .clock(_, let clock):
      clock
    default:
      nil
    }
  }
}
