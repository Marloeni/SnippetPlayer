import Foundation

// MARK: - LibraryStore

/// Reads and writes `library.json`, and removes the files of clips that are no longer in it.
///
/// The app may hold the only copy of a clip, so files are only removed when a library that was read
/// or written successfully says that they aren't needed.
actor LibraryStore {

  // MARK: Lifecycle

  init(folders: ClipFolders) {
    self.folders = folders
  }

  // MARK: Internal

  func load() throws -> StoredLibrary? {
    let library = try read()

    // A later call must not remove the files of imports that are running by then.
    guard !isLoaded else { return library }
    try? FileManager.default.removeItem(at: folders.staging)

    if let library, !hasBackup {
      removeFolders(except: Set(library.clips.map(\.id)))
    }

    knownIDs.formUnion(library?.clips.map(\.id) ?? [])
    isLoaded = true
    return library
  }

  func save(_ library: StoredLibrary, sequence: Int) throws {
    // Saving before the existing library was read could replace it with an empty one.
    guard isLoaded else { throw LibraryStoreError.notLoaded }
    knownIDs.formUnion(library.clips.map(\.id))

    if sequence > latestSequence {
      latestSequence = sequence
      isLatestWritten = false
      latestIDs = Set(library.clips.map(\.id))
      try FileManager.default.createDirectory(at: folders.root, withIntermediateDirectories: true)
      try JSONEncoder().encode(library).write(to: folders.library, options: .atomic)
      isLatestWritten = true
    }

    guard isLatestWritten else { return }

    for id in knownIDs.subtracting(latestIDs) {
      try? FileManager.default.removeItem(at: folders.folder(for: id))
      knownIDs.remove(id)
    }
  }

  // MARK: Private

  private static let backupPrefix = "library-unreadable-"

  private let folders: ClipFolders
  private var isLoaded = false
  private var latestSequence = Int.min
  private var latestIDs = Set<UUID>()
  private var isLatestWritten = false

  /// Every clip that was in a library during this run and still has files.
  private var knownIDs = Set<UUID>()

  /// Clips from an unreadable library aren't in the new one, but could still be recovered.
  private var hasBackup: Bool {
    let names = try? FileManager.default.contentsOfDirectory(atPath: folders.root.path)
    return names?.contains { $0.hasPrefix(Self.backupPrefix) } ?? false
  }

  private func read() throws -> StoredLibrary? {
    let data: Data
    do {
      data = try Data(contentsOf: folders.library)
    } catch CocoaError.fileReadNoSuchFile {
      return nil
    }

    guard var library = try? JSONDecoder().decode(StoredLibrary.self, from: data) else {
      let backup = folders.root.appending(path: "\(Self.backupPrefix)\(UUID().uuidString).json")
      try FileManager.default.moveItem(at: folders.library, to: backup)
      return nil
    }

    library.clips.removeAll { !hasMedia($0) }
    return library
  }

  private func hasMedia(_ clip: Clip) -> Bool {
    let folder = folders.folder(for: clip.id)
    return [clip.mediaFilename, clip.soundFilename].compactMap(\.self).allSatisfy {
      FileManager.default.fileExists(atPath: folder.appending(path: $0).path)
    }
  }

  private func removeFolders(except ids: Set<UUID>) {
    let contents = try? FileManager.default.contentsOfDirectory(
      at: folders.clips,
      includingPropertiesForKeys: nil,
    )

    for folder in contents ?? [] {
      if let id = UUID(uuidString: folder.lastPathComponent), ids.contains(id) {
        continue
      }

      try? FileManager.default.removeItem(at: folder)
    }
  }

}

// MARK: - LibraryStoreError

enum LibraryStoreError: Error {
  case notLoaded
}
