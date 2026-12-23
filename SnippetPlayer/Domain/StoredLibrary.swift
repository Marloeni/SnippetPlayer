import Foundation

// MARK: - StoredLibrary

/// Everything that survives a restart. The order of `clips` is the shared order.
struct StoredLibrary: Equatable, Codable, Sendable {
  var clips = [Clip]()
  var isShuffled = false
  var repeatsOne = false
  var scope = ClipScope.all
  var currentID: UUID?
}

extension StoredLibrary {

  // MARK: Lifecycle

  /// Only unreadable clips make this fail. A missing or unknown setting falls back to its default,
  /// because it must never cost the user the clips.
  init(from decoder: any Decoder) throws {
    let values = try decoder.container(keyedBy: CodingKeys.self)
    clips = try values.decode([Clip].self, forKey: .clips)

    let legacy = try decoder.container(keyedBy: LegacyKeys.self)
    let ending = try? legacy.decode(String.self, forKey: .ending)
    isShuffled = (try? values.decode(Bool.self, forKey: .isShuffled)) ?? (ending == "shuffle")
    repeatsOne = (try? values.decode(Bool.self, forKey: .repeatsOne)) ?? (ending == "repeatOne")

    scope = (try? values.decode(ClipScope.self, forKey: .scope)) ?? .all
    currentID = try? values.decode(UUID.self, forKey: .currentID)
  }

  // MARK: Private

  /// Early versions stored one of "playNext", "repeatOne" and "shuffle" instead of two settings.
  private enum LegacyKeys: String, CodingKey {
    case ending
  }

}
