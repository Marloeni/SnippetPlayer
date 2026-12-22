import Accelerate
import AVFAudio

// MARK: - SoundMeasurement

/// What one pass over a sound file finds out.
struct SoundMeasurement: Sendable {

  // MARK: Lifecycle

  init(reading url: URL) throws {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let channelCount = Int(format.channelCount)
    let length = Int(file.length)
    guard length > 0 else { throw ImportFailure.noSound }

    guard
      var meter = LoudnessMeter(sampleRate: format.sampleRate, channelCount: channelCount),
      let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 65536)
    else { throw ImportFailure.unsupportedFormat }

    var energies = [Double](repeating: 0, count: Self.levelCount)
    var position = 0

    while position < length {
      try Task.checkCancellation()
      try file.read(into: buffer)
      guard buffer.frameLength > 0, let data = buffer.floatChannelData else { break }

      let channels = (0..<channelCount).map { channel in
        vDSP.floatToDouble(
          UnsafeBufferPointer(start: data[channel], count: Int(buffer.frameLength))
        )
      }

      meter.add(channels)
      Self.add(channels, at: position, of: length, to: &energies)
      position += Int(buffer.frameLength)
    }

    duration = Double(length) / format.sampleRate
    loudness = meter.integrated()
    let framesPerLevel = max(1, Double(length * channelCount) / Double(Self.levelCount))
    levels = energies.map { ($0 / framesPerLevel).squareRoot() }

    // Damaged files can contain values that aren't numbers.
    guard levels.allSatisfy(\.isFinite), loudness?.isFinite != false else {
      throw ImportFailure.unsupportedFormat
    }
  }

  // MARK: Internal

  let duration: TimeInterval

  /// In LUFS. `nil` for silence.
  let loudness: Double?

  /// The waveform from start to end, as evenly spaced averages.
  let levels: [Double]

  // MARK: Private

  private static let levelCount = 384

  private static func add(
    _ channels: [[Double]],
    at start: Int,
    of length: Int,
    to energies: inout [Double],
  ) {
    let count = channels.first?.count ?? 0
    var position = 0

    while position < count, start + position < length {
      let index = (start + position) * levelCount / length
      let boundary = ((index + 1) * length + levelCount - 1) / levelCount
      let end = min(count, boundary - start)
      for channel in channels {
        energies[index] += vDSP.sumOfSquares(channel[position..<end])
      }

      position = end
    }
  }

}
