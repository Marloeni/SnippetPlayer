import AVFoundation

/// Writes the sound of a media file into a separate file, for media the audio engine can't read
/// directly or whose sound doesn't start together with the picture. The reader follows the movie's
/// timeline and fills gaps with silence, so the new file is in sync.
enum SoundExtractor {

  // MARK: Internal

  @concurrent
  static func extract(_ trackID: CMPersistentTrackID, of asset: AVURLAsset, to url: URL) async throws {
    guard let track = try await asset.loadTrack(withTrackID: trackID) else { throw ImportFailure.noSound }
    let reader = try AVAssetReader(asset: asset)

    let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
      AVFormatIDKey: kAudioFormatLinearPCM,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: 2,
      AVLinearPCMBitDepthKey: 32,
      AVLinearPCMIsFloatKey: true,
      AVLinearPCMIsNonInterleaved: true,
    ])

    guard reader.canAdd(output) else { throw ImportFailure.unsupportedFormat }
    let provider = reader.outputProvider(for: output)
    try reader.start()

    let file = try AVAudioFile(
      forWriting: url,
      settings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC,
        AVSampleRateKey: sampleRate,
        AVNumberOfChannelsKey: 2,
        AVEncoderBitRateKey: 256_000,
      ],
      commonFormat: .pcmFormatFloat32,
      interleaved: false,
    )

    defer { file.close() }

    while let sample = try await provider.next() {
      try Task.checkCancellation()
      guard let data = CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>(sample) else { continue }
      try write(data, to: file)
    }
  }

  // MARK: Private

  private static let sampleRate = 48000.0

  private static func write(
    _ data: CMReadySampleBuffer<CMReadOnlyDataBlockBuffer>,
    to file: AVAudioFile,
  ) throws {
    guard data.sampleCount > 0 else { return }
    let count = AVAudioFrameCount(data.sampleCount)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count) else {
      throw ImportFailure.unknown
    }

    buffer.frameLength = count
    try data.copyPCMData(fromRange: 0..<data.sampleCount, into: buffer.mutableAudioBufferList)
    try file.write(from: buffer)
  }

}
