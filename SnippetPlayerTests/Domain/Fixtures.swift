import ComposableArchitecture
import Foundation

@testable import SnippetPlayer

// MARK: - SeededGenerator

/// SplitMix64, so random tests always run the same way.
struct SeededGenerator: RandomNumberGenerator, Sendable {
  init(seed: UInt64) {
    state = seed
  }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  private var state: UInt64
}

extension UUID {
  /// The letter given to ``letter(_:)``.
  var letter: Character {
    Character(UnicodeScalar(uuid.15))
  }

  /// Clips in tests are named by one letter.
  static func letter(_ letter: Character) -> UUID {
    UUID(Int(letter.asciiValue ?? 0))
  }
}

extension Clip {
  static func fixture(_ letter: Character, isFavorite: Bool = false, name: String? = nil) -> Clip {
    fixture(id: .letter(letter), isFavorite: isFavorite, name: name)
  }

  static func fixture(id: UUID, isFavorite: Bool = false, name: String? = nil) -> Clip {
    Clip(
      id: id,
      kind: .video,
      mediaFilename: "media.mov",
      duration: 20,
      loudness: -14,
      name: name,
      isFavorite: isFavorite,
    )
  }
}

extension [Clip] {
  var letters: String {
    map(\.id).letters
  }

  /// One clip per letter. As in the spec, uppercase letters are favorites.
  static func letters(_ letters: String) -> [Clip] {
    letters.map { .fixture($0, isFavorite: $0.isUppercase) }
  }
}

extension [UUID] {
  var letters: String {
    String(map(\.letter))
  }
}

extension [LibraryItem] {
  var letters: String {
    map(\.id).letters
  }
}
