import AVFoundation
import ComposableArchitecture

// MARK: - PlaybackClient

/// Plays clips. Sequence numbers come from ``SequenceClient``: a call with a lower number than one
/// already seen is outdated and must be ignored.
@DependencyClient
struct PlaybackClient: Sendable {
  var apply: @Sendable (_ intent: PlaybackIntent, _ sequence: Int) async -> Void
  var seek: @Sendable (_ ref: PlayRef, _ position: TimeInterval, _ sequence: Int) async -> Void
  var events: @Sendable () -> AsyncStream<PlaybackEvent> = { .finished }

  /// The muted player whose picture the full player shows. Sound comes from a separate engine.
  var videoPlayer: @MainActor @Sendable () -> AVPlayer? = { nil }
}

// MARK: TestDependencyKey

extension PlaybackClient: TestDependencyKey {
  static let testValue = PlaybackClient()

  static let previewValue = PlaybackClient(
    apply: { _, _ in },
    seek: { _, _, _ in },
    events: { .never },
    videoPlayer: { nil },
  )
}

extension DependencyValues {
  var playback: PlaybackClient {
    get { self[PlaybackClient.self] }
    set { self[PlaybackClient.self] = newValue }
  }
}
