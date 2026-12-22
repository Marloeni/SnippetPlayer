import Foundation

/// Where files live. Only names are stored, because the app's container moves with updates.
enum ClipFiles {
  static let pictureFilename = "picture.jpg"

  static var root: URL {
    .applicationSupportDirectory
  }

  static var library: URL {
    root.appending(path: "library.json")
  }

  static var clips: URL {
    root.appending(path: "Clips", directoryHint: .isDirectory)
  }

  /// Unfinished imports. Emptied at launch.
  static var staging: URL {
    root.appending(path: "Staging", directoryHint: .isDirectory)
  }

  static func folder(for id: UUID) -> URL {
    clips.appending(path: id.uuidString, directoryHint: .isDirectory)
  }

  static func media(for clip: Clip) -> URL {
    folder(for: clip.id).appending(path: clip.mediaFilename)
  }

  static func sound(for clip: Clip) -> URL {
    folder(for: clip.id).appending(path: clip.soundFilename ?? clip.mediaFilename)
  }

  static func picture(for id: UUID) -> URL {
    folder(for: id).appending(path: pictureFilename)
  }
}
