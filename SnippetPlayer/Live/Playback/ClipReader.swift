import Accelerate
import AVFoundation

/// Reads the sound of one clip in pieces, converted to the engine's format, with its volume and
/// fades already applied.
final class ClipReader {

  // MARK: Lifecycle

  init(url: URL, loudness: Double) throws {
    file = try AVAudioFile(forReading: url)
    let source = file.processingFormat
    guard file.length > 0, source.sampleRate > 0, let format = PlaybackGraph.format else {
      throw CocoaError(.fileReadCorruptFile)
    }

    self.format = format
    ratio = source.sampleRate / format.sampleRate
    totalFrames = max(1, Int((Double(file.length) / ratio).rounded(.down)))
    envelope = GainEnvelope(totalFrames: totalFrames, loudness: loudness)

    if source != format {
      guard let converter = AVAudioConverter(from: source, to: format) else {
        throw CocoaError(.fileReadCorruptFile)
      }

      converter.downmix = source.channelCount > 2

      if source.channelCount == 1 {
        converter.channelMap = [0, 0]
      }

      self.converter = converter
    } else {
      converter = nil
    }
  }

  // MARK: Internal

  let totalFrames: Int
  let envelope: GainEnvelope

  /// The next frame that ``read(_:)`` returns.
  private(set) var frame = 0

  func seek(to newFrame: Int) {
    frame = min(max(0, newFrame), totalFrames - 1)
    startFrame = frame
    file.framePosition = min(AVAudioFramePosition(Double(frame) * ratio), file.length)
    converter?.reset()
  }

  /// Returns `nil` at the end. All pieces together have exactly ``totalFrames`` frames, which keeps
  /// the seam to the following clip exact.
  func read(_ count: Int) throws -> AVAudioPCMBuffer? {
    let count = min(count, totalFrames - frame)
    guard count > 0 else { return nil }

    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)) else {
      throw CocoaError(.fileReadUnknown)
    }

    try fill(buffer)
    let filled = Int(buffer.frameLength)
    buffer.frameLength = AVAudioFrameCount(count)
    applyGain(to: buffer, filled: filled)
    frame += count
    return buffer
  }

  // MARK: Private

  /// A start in the middle of a clip gets a tiny ramp, so it doesn't click.
  private static let startRamp = 480

  private let file: AVAudioFile
  private let format: AVAudioFormat
  private let ratio: Double
  private let converter: AVAudioConverter?
  private var startFrame = 0

  private func fill(_ buffer: AVAudioPCMBuffer) throws {
    guard let converter else {
      if file.framePosition < file.length {
        try file.read(into: buffer, frameCount: buffer.frameCapacity)
      }

      return
    }

    var readError: any Error?
    var conversionError: NSError?
    let file = file
    converter.convert(to: buffer, error: &conversionError) { packets, status in
      guard
        file.framePosition < file.length,
        let input = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: packets)
      else {
        status.pointee = .endOfStream
        return nil
      }

      do {
        try file.read(into: input, frameCount: packets)
      } catch {
        readError = error
      }

      guard readError == nil, input.frameLength > 0 else {
        status.pointee = .endOfStream
        return nil
      }

      status.pointee = .haveData
      return input
    }

    if let error = readError ?? conversionError {
      throw error
    }
  }

  private func applyGain(to buffer: AVAudioPCMBuffer, filled: Int) {
    guard let channels = buffer.floatChannelData else { return }
    let count = Int(buffer.frameLength)
    let range = frame..<(frame + count)
    let isRamping = startFrame > 0 && frame < startFrame + Self.startRamp

    var gains = [Float]()
    if isRamping || envelope.fades(in: range) {
      gains = range.map { position in
        let ramp = startFrame > 0 ? min(1, Float(position - startFrame) / Float(Self.startRamp)) : 1
        return envelope.gain(at: position) * ramp
      }
    }

    for index in 0..<Int(format.channelCount) {
      let samples = channels[index]
      if filled < count {
        (samples + filled).update(repeating: 0, count: count - filled)
      }

      if gains.isEmpty {
        var level = envelope.level
        vDSP_vsmul(samples, 1, &level, samples, 1, vDSP_Length(count))
      } else {
        vDSP_vmul(samples, 1, gains, 1, samples, 1, vDSP_Length(count))
      }
    }
  }

}
