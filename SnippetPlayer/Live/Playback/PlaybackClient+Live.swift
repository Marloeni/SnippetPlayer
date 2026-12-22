import AVFoundation
import ComposableArchitecture

// MARK: - PlaybackClient + DependencyKey

extension PlaybackClient: DependencyKey {
  static let liveValue: PlaybackClient = {
    let engine = AudioEngine()
    let targets = engine.video.stream()
    Task { @MainActor in
      await VideoFollower.shared.follow(targets)
    }

    return PlaybackClient(
      apply: { await engine.apply($0, sequence: $1) },
      seek: { await engine.seek($0, to: $1, sequence: $2) },
      events: { engine.events.stream() },
      videoPlayer: { VideoFollower.shared.player },
    )
  }()
}

extension VideoFollower {
  fileprivate static let shared = VideoFollower()
}
