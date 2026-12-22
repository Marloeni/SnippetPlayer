import Foundation

/// The same layout as ``ClipFiles``, but under any root, so tests never touch the real files.
struct ClipFolders: Sendable {
  static let live = ClipFolders(root: ClipFiles.root)

  let root: URL

  var library: URL {
    root.appending(path: ClipFiles.library.lastPathComponent)
  }

  var clips: URL {
    root.appending(path: ClipFiles.clips.lastPathComponent, directoryHint: .isDirectory)
  }

  var staging: URL {
    root.appending(path: ClipFiles.staging.lastPathComponent, directoryHint: .isDirectory)
  }

  func folder(for id: UUID) -> URL {
    clips.appending(path: id.uuidString, directoryHint: .isDirectory)
  }

  func stagingFolder(for id: UUID) -> URL {
    staging.appending(path: id.uuidString, directoryHint: .isDirectory)
  }
}
