import Accelerate
import AVFoundation

/// Finds out how much later the sound is in `AVAudioFile` than on the movie's own timeline.
///
/// `AVAudioFile` ignores the edit list of some movies. Whether it does can't be told from the track's
/// segments, which also describe an offset for files that are read correctly. So this compares the
/// two sounds themselves.
enum SoundOffset {

  // MARK: Internal

  @concurrent
  static func measure(_ clip: Clip) async -> TimeInterval {
    await measure(sound: ClipFiles.sound(for: clip), movie: ClipFiles.media(for: clip))
  }

  @concurrent
  static func measure(sound: URL, movie: URL) async -> TimeInterval {
    guard
      let reader = try? ClipReader(url: sound, loudness: GainEnvelope.targetLoudness),
      let start = firstLoudFrame(of: reader)
    else { return 0 }

    reader.seek(to: start)

    guard
      let pattern = try? reader.read(window).flatMap(firstChannel),
      pattern.count == window,
      let timeline = try? await timeline(of: movie, frames: start + window + limit),
      timeline.count == start + window + limit
    else { return 0 }

    // The start is before the window if the sound begins right away.
    let padded = [Float](repeating: 0, count: max(0, limit - start)) + timeline[max(0, start - limit)...]
    var products = [Float](repeating: 0, count: 2 * limit + 1)
    vDSP_conv(padded, 1, pattern, 1, &products, 1, vDSP_Length(products.count), vDSP_Length(window))

    var best = (lag: 0, similarity: Float(0))
    var energy = padded[..<window].reduce(Float(0)) { $0 + $1 * $1 }
    for index in products.indices {
      let similarity = products[index] / max(energy, .leastNormalMagnitude).squareRoot()
      if similarity > best.similarity {
        best = (index - limit, similarity)
      }

      if index + window < padded.count {
        energy = max(0, energy + padded[index + window] * padded[index + window] - padded[index] * padded[index])
      }
    }

    let patternEnergy = pattern.reduce(Float(0)) { $0 + $1 * $1 }
    guard best.similarity > 0.9 * patternEnergy.squareRoot() else { return 0 }
    return -Double(best.lag) / PlaybackGraph.sampleRate
  }

  // MARK: Private

  /// A quarter of a second is compared, moved by up to a tenth of a second.
  private static let window = 12000
  private static let limit = 4800

  /// After the fade-in, unless the clip begins with silence.
  private static func firstLoudFrame(of reader: ClipReader) -> Int? {
    reader.seek(to: min(reader.envelope.fadeInFrames, reader.totalFrames / 4))

    while reader.frame + window + limit < reader.totalFrames {
      let start = reader.frame
      guard let samples = try? reader.read(window).flatMap(firstChannel) else { return nil }

      if vDSP.rootMeanSquare(samples) > 0.003 {
        return start
      }
    }

    return nil
  }

  private static func firstChannel(_ buffer: AVAudioPCMBuffer) -> [Float]? {
    buffer.floatChannelData.map {
      Array(UnsafeBufferPointer(start: $0[0], count: Int(buffer.frameLength)))
    }
  }

  /// The beginning of the sound as a video player plays it.
  private static func timeline(of url: URL, frames: Int) async throws -> [Float] {
    let asset = AVURLAsset(url: url)
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return [] }

    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: PlaybackGraph.sampleRate,
      AVNumberOfChannelsKey: 2,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsNonInterleaved: true,
    ])

    let reader = try AVAssetReader(asset: asset)
    guard reader.canAdd(output) else { return [] }
    let provider = reader.outputProvider(for: output)
    try reader.start()
    defer { reader.cancelReading() }

    var samples = [Float]()
    while samples.count < frames, let sample = try await provider.next() {
      guard
        let data = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(sample),
        data.sampleCount > 0,
        let format = PlaybackGraph.format,
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.sampleCount))
      else { continue }

      buffer.frameLength = buffer.frameCapacity
      try data.copyPCMData(fromRange: 0..<data.sampleCount, into: buffer.mutableAudioBufferList)
      let start = Int((data.presentationTimeStamp.seconds * PlaybackGraph.sampleRate).rounded())
      samples += [Float](repeating: 0, count: max(0, start - samples.count))
      samples += firstChannel(buffer) ?? []
    }

    return Array(samples.prefix(frames))
  }

}
