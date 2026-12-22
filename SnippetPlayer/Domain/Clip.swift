import Foundation

// MARK: - Clip

/// One imported snippet. Its position is its index in the ``Library``, so it isn't stored here.
struct Clip: Equatable, Identifiable, Codable, Sendable {
  enum Kind: String, Codable, Sendable {
    case video
    case audio
  }

  let id: UUID
  let kind: Kind

  /// The file name inside the clip's own folder, such as `media.mov`. See ``ClipFiles``.
  let mediaFilename: String

  /// A separate sound file, only for media whose sound can't be read directly.
  var soundFilename: String?

  /// The length of the sound, which defines the clip even if the picture is longer.
  let duration: TimeInterval

  /// Integrated loudness in LUFS, measured once at import.
  let loudness: Double

  /// Trimmed, and `nil` instead of empty.
  var name: String?
  var isFavorite = false
}

// MARK: - ClipScope

/// The view a list of clips comes from.
enum ClipScope: String, Codable, Sendable {
  case all
  case favorites

  func contains(_ clip: Clip) -> Bool {
    self == .all || clip.isFavorite
  }
}

// MARK: - EndingMode

/// What happens when a snippet ends. Exactly one is active.
enum EndingMode: String, Codable, CaseIterable, Sendable {
  case playNext
  case repeatOne
  case shuffle
}
