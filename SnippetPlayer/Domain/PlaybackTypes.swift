import Foundation

// MARK: - PlayRef

/// Identifies one play-through. A repeated clip gets a new number each time, which makes events
/// about an earlier play-through recognizable.
struct PlayRef: Hashable, Sendable {
  let number: Int
  let clipID: UUID
}

// MARK: - PlayItem

struct PlayItem: Equatable, Sendable {
  let ref: PlayRef
  let clip: Clip
}

// MARK: - PlaybackIntent

/// Everything the audio engine should be doing right now.
struct PlaybackIntent: Equatable, Sendable {
  var current: PlayItem?

  /// Follows on its own when the current one ends.
  var next: PlayItem?
  var isPlaying = false

  /// Whether the full player is open. The moving picture is only needed then.
  var showsVideo = false
}

// MARK: - PlaybackClock

/// A known position at a known time. The position in between is calculated, so nothing has to tick.
struct PlaybackClock: Equatable, Sendable {
  static let zero = PlaybackClock(position: 0, date: .distantPast, isAdvancing: false)

  var position: TimeInterval
  var date: Date
  var isAdvancing: Bool

  func position(at now: Date, duration: TimeInterval) -> TimeInterval {
    let elapsed = isAdvancing ? max(0, now.timeIntervalSince(date)) : 0
    return min(max(0, position + elapsed), max(0, duration))
  }
}

// MARK: - PlaybackEvent

enum PlaybackEvent: Equatable, Sendable {
  /// The preloaded clip started on its own.
  case advanced(PlayRef)

  /// The clip ended and nothing was preloaded.
  case finished(PlayRef)

  /// Sent whenever playback starts, stops, stalls or jumps, not regularly.
  case clock(PlayRef, PlaybackClock)
  case failed(PlayRef)
  case interruptionBegan
  case interruptionEnded(shouldResume: Bool)
  case outputDisconnected
}

// MARK: - NowPlaying

/// What the Lock Screen and Control Center show.
struct NowPlaying: Equatable, Sendable {
  var title: String
  var subtitle: String
  var clipID: UUID
  var duration: TimeInterval
  var clock: PlaybackClock
  var isPlaying: Bool
}

// MARK: - RemoteCommand

enum RemoteCommand: Equatable, Sendable {
  case play
  case pause
  case toggle
  case next
  case previous
  case seek(TimeInterval)
}
