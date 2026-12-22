import AVFoundation
import Testing

@testable import SnippetPlayer

struct ClipReaderTests {

  // MARK: Internal

  @Test(arguments: [(44100.0, AVAudioChannelCount(1)), (44100, 2), (48000, 1), (48000, 2), (22050, 1)])
  func `reads any format in full length, aligned and in both channels`(
    sampleRate: Double,
    channels: AVAudioChannelCount,
  ) throws {
    // Silent until exactly one second, then loud.
    let sound = try SoundClip(duration: 2, sampleRate: sampleRate, channels: channels) { frame in
      frame < Int(sampleRate) ? 0 : 0.5
    }

    defer { sound.remove() }
    let reader = try ClipReader(url: ClipFiles.sound(for: sound.clip), loudness: -16)
    let samples = try readAll(reader)

    #expect(reader.totalFrames == 96000)

    for channel in samples {
      #expect(channel.count == 96000)
      let start = channel.firstIndex { $0 > 0.25 } ?? 0
      #expect(abs(start - 48000) < 5)
      #expect(abs(channel[60000] - 0.5) < 0.01)
    }
  }

  @Test
  func `starts in the middle at the right position without a click`() throws {
    let sound = try SoundClip(duration: 4, sampleRate: 44100) { Float($0) / 176_400 }
    defer { sound.remove() }
    let reader = try ClipReader(url: ClipFiles.sound(for: sound.clip), loudness: -16)
    reader.seek(to: 96000)
    let samples = try readAll(reader)[0]

    #expect(samples.count == 96000)
    #expect(samples[0] == 0)
    #expect(abs(samples[1000] - 97000 / 192_000) < 0.001)
  }

  @Test
  func `always has something left to read after seeking past the end`() throws {
    let sound = try SoundClip.constant(0.5, duration: 1)
    defer { sound.remove() }
    let reader = try ClipReader(url: ClipFiles.sound(for: sound.clip), loudness: -16)
    reader.seek(to: 1_000_000)

    #expect(try reader.read(4800)?.frameLength == 1)
    #expect(try reader.read(4800) == nil)
  }

  @Test
  func `rejects a file without sound`() throws {
    let url = URL.temporaryDirectory.appending(path: "\(UUID()).mp4")
    try Data("not a movie".utf8).write(to: url)
    defer { try? FileManager.default.removeItem(at: url) }

    #expect(throws: (any Error).self) { try ClipReader(url: url, loudness: -16) }
  }

  // MARK: Private

  private func readAll(_ reader: ClipReader) throws -> [[Float]] {
    var samples: [[Float]] = [[], []]
    while let buffer = try reader.read(24000) {
      let channels = try #require(buffer.floatChannelData)
      for index in samples.indices {
        samples[index] += UnsafeBufferPointer(start: channels[index], count: Int(buffer.frameLength))
      }
    }

    return samples
  }

}
