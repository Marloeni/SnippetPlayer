import AVFoundation

// MARK: - PlaybackGraph

/// Two players take turns, so that the next clip can be prepared, and still exchanged, while the
/// current one plays: players -> mixer -> peak limiter -> output.
final class PlaybackGraph {

  // MARK: Lifecycle

  init(isOffline: Bool = false) throws {
    guard let format = Self.format else { throw CocoaError(.featureUnsupported) }
    self.isOffline = isOffline

    let limiter = AVAudioUnitEffect(
      audioComponentDescription: AudioComponentDescription(
        componentType: kAudioUnitType_Effect,
        componentSubType: kAudioUnitSubType_PeakLimiter,
        componentManufacturer: kAudioUnitManufacturer_Apple,
        componentFlags: 0,
        componentFlagsMask: 0,
      )
    )

    if isOffline {
      try engine.enableManualRenderingMode(.offline, format: format, maximumFrameCount: 4096)
    }

    for node in [players.0, players.1, mixer, limiter] {
      engine.attach(node)
    }

    try engine.connectNode(players.0, to: mixer, fromBus: 0, toBus: 0, format: format)
    try engine.connectNode(players.1, to: mixer, fromBus: 0, toBus: 1, format: format)
    try engine.connectNode(mixer, to: limiter, format: format)
    try engine.connectNode(limiter, to: engine.mainMixerNode, format: format)

    // About -1 dB, because the peaks between samples can be higher than the samples.
    engine.mainMixerNode.outputVolume = 0.89
  }

  // MARK: Internal

  static let sampleRate = 48000.0
  static let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 2)

  let engine = AVAudioEngine()
  let players = (AVAudioPlayerNode(), AVAudioPlayerNode())
  let isOffline: Bool

  func start() throws {
    mixer.outputVolume = 1

    if !engine.isRunning {
      try engine.start()
    }
  }

  /// Lets the sound die away quickly instead of cutting it off, which would click, then stops both
  /// players.
  func silence() {
    if engine.isRunning, let player = [players.0, players.1].first(where: \.isPlaying) {
      mixer.outputVolume = 0
      waitForSilence(player)
    }

    players.0.stop()
    players.1.stop()
  }

  // MARK: Private

  private let mixer = AVAudioMixerNode()

  /// The mixer changes its volume over about 1000 frames, starting with one of the next buffers, and
  /// the limiter delays the sound a little. On an iPhone this takes about 60 ms.
  private func waitForSilence(_ player: AVAudioPlayerNode) {
    guard !isOffline, let start = player.lastRenderTime?.sampleTime else { return }
    let quantum = Int64(AVAudioSession.sharedInstance().ioBufferDuration * Self.sampleRate)
    let end = start + 1200 + 2 * quantum
    let deadline = Date(timeIntervalSinceNow: 0.25)
    while engine.isRunning, let now = player.lastRenderTime?.sampleTime, now < end, .now < deadline {
      Thread.sleep(forTimeInterval: 0.003)
    }
  }

}
