import AVFoundation

@testable import SnippetPlayer

/// A clip with a generated sound file, stored where the app keeps its clips.
struct SoundClip {

  // MARK: Lifecycle

  init(
    duration: TimeInterval,
    loudness: Double = GainEnvelope.targetLoudness,
    sampleRate: Double = 48000,
    channels: AVAudioChannelCount = 2,
    sample: (_ frame: Int) -> Float,
  ) throws {
    clip = Clip(id: UUID(), kind: .audio, mediaFilename: "media.wav", duration: duration, loudness: loudness)
    try FileManager.default.createDirectory(at: ClipFiles.folder(for: clip.id), withIntermediateDirectories: true)

    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: channels,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
    ]

    let file = try AVAudioFile(forWriting: ClipFiles.sound(for: clip), settings: settings)
    let count = Int(duration * sampleRate)
    guard
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count)),
      let data = buffer.floatChannelData
    else { throw CocoaError(.fileWriteUnknown) }

    buffer.frameLength = AVAudioFrameCount(count)

    for frame in 0..<count {
      for channel in 0..<Int(channels) {
        data[channel][frame] = sample(frame)
      }
    }

    try file.write(from: buffer)
    file.close()
  }

  // MARK: Internal

  let clip: Clip

  static func constant(_ value: Float, duration: TimeInterval) throws -> SoundClip {
    try SoundClip(duration: duration) { _ in value }
  }

  static func sine(
    _ amplitude: Float,
    duration: TimeInterval,
    loudness: Double,
    peaks: Float = 0,
  ) throws -> SoundClip {
    try SoundClip(duration: duration, loudness: loudness) { frame in
      let isPeak = peaks > 0 && frame % 12000 < 400
      return (isPeak ? peaks : amplitude) * sin(2 * .pi * 440 * Float(frame % 4800) / 48000)
    }
  }

  func item(_ number: Int) -> PlayItem {
    PlayItem(ref: PlayRef(number: number, clipID: clip.id), clip: clip)
  }

  func remove() {
    try? FileManager.default.removeItem(at: ClipFiles.folder(for: clip.id))
  }

}
