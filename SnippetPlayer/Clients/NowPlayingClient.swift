import ComposableArchitecture

// MARK: - NowPlayingClient

/// The Lock Screen, Control Center and headphone buttons.
@DependencyClient
struct NowPlayingClient: Sendable {
  /// `nil` removes the controls. Calls with an outdated sequence number are ignored.
  var update: @Sendable (_ info: NowPlaying?, _ sequence: Int) async -> Void
  var commands: @Sendable () -> AsyncStream<RemoteCommand> = { .finished }
}

// MARK: TestDependencyKey

extension NowPlayingClient: TestDependencyKey {
  static let testValue = NowPlayingClient()
  static let previewValue = NowPlayingClient(update: { _, _ in }, commands: { .never })
}

extension DependencyValues {
  var nowPlaying: NowPlayingClient {
    get { self[NowPlayingClient.self] }
    set { self[NowPlayingClient.self] = newValue }
  }
}
