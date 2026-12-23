import Foundation
import Testing

@testable import SnippetPlayer

struct LibraryStoreTests {

  // MARK: Lifecycle

  init() throws {
    temporary = try TemporaryFolder()
    folders = temporary.folders
    store = LibraryStore(folders: folders)
  }

  // MARK: Internal

  @Test
  func `the first launch has no library`() async throws {
    #expect(try await store.load() == nil)
  }

  @Test
  func `everything survives a restart`() async throws {
    var clips = try [makeClip(), makeClip(), makeClip()]
    clips[1].name = "Forest one"
    clips[1].isFavorite = true

    let library = StoredLibrary(
      clips: clips,
      isShuffled: true,
      repeatsOne: true,
      scope: .favorites,
      currentID: clips[1].id,
    )

    _ = try await store.load()
    try await store.save(library, sequence: 1)
    #expect(try await LibraryStore(folders: folders).load() == library)
  }

  /// Written by an early version, which had one setting with three choices.
  @Test(arguments: [("playNext", false, false), ("repeatOne", false, true), ("shuffle", true, false)])
  func `a library of an early version keeps everything`(
    ending: String,
    isShuffled: Bool,
    repeatsOne: Bool,
  ) async throws {
    let video = try #require(UUID(uuidString: "C8D6DDD6-4A12-45BD-AE25-45D8F5C46260"))
    let audio = try #require(UUID(uuidString: "55E885F5-ECBF-40E5-B2A6-2BD6AF7FD64F"))

    let json = """
      {"scope":"favorites","currentID":"55E885F5-ECBF-40E5-B2A6-2BD6AF7FD64F","clips":[\
      {"mediaFilename":"media.mov","id":"C8D6DDD6-4A12-45BD-AE25-45D8F5C46260","duration":12.5,\
      "kind":"video","loudness":-14.25,"isFavorite":false},\
      {"mediaFilename":"media.m4a","loudness":-9.5,"id":"55E885F5-ECBF-40E5-B2A6-2BD6AF7FD64F",\
      "duration":20,"soundFilename":"sound.m4a","name":"Forest one","isFavorite":true,"kind":"audio"}\
      ],"ending":"\(ending)"}
      """

    for (id, names) in [(video, ["media.mov"]), (audio, ["media.m4a", "sound.m4a"])] {
      let folder = folders.folder(for: id)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

      for name in names {
        try Data("media".utf8).write(to: folder.appending(path: name))
      }
    }

    try Data(json.utf8).write(to: folders.library)

    let expected = StoredLibrary(
      clips: [
        Clip(id: video, kind: .video, mediaFilename: "media.mov", duration: 12.5, loudness: -14.25),
        Clip(
          id: audio,
          kind: .audio,
          mediaFilename: "media.m4a",
          soundFilename: "sound.m4a",
          duration: 20,
          loudness: -9.5,
          name: "Forest one",
          isFavorite: true,
        ),
      ],
      isShuffled: isShuffled,
      repeatsOne: repeatsOne,
      scope: .favorites,
      currentID: audio,
    )

    let loaded = try #require(try await store.load())
    #expect(loaded == expected)
    #expect(Set(temporary.names(in: folders.clips)) == [video.uuidString, audio.uuidString])
    #expect(!temporary.names(in: folders.root).contains { $0.hasPrefix("library-unreadable-") })

    // The next save writes the new settings.
    try await store.save(loaded, sequence: 1)
    #expect(try await LibraryStore(folders: folders).load() == expected)
    #expect(Set(temporary.names(in: folders.clips)) == [video.uuidString, audio.uuidString])
  }

  @Test
  func `deleting a clip removes its files after saving`() async throws {
    let kept = try makeClip()
    let deleted = try makeClip()
    _ = try await store.load()
    try await store.save(StoredLibrary(clips: [kept, deleted]), sequence: 1)
    try await store.save(StoredLibrary(clips: [kept]), sequence: 2)
    #expect(temporary.names(in: folders.clips) == [kept.id.uuidString])
  }

  @Test
  func `files stay if saving fails, and go with the next successful save`() async throws {
    let clip = try makeClip()
    _ = try await store.load()
    try await store.save(StoredLibrary(clips: [clip]), sequence: 1)

    // A folder in place of the file makes writing fail.
    try FileManager.default.removeItem(at: folders.library)
    let blocker = folders.library.appending(path: "blocker", directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: blocker, withIntermediateDirectories: true)

    await #expect(throws: (any Error).self) {
      try await store.save(StoredLibrary(), sequence: 2)
    }

    #expect(hasFiles(clip))

    try FileManager.default.removeItem(at: folders.library)
    try await store.save(StoredLibrary(), sequence: 3)
    #expect(!hasFiles(clip))
  }

  @Test
  func `a finished import that isn't saved yet keeps its files`() async throws {
    _ = try await store.load()
    let clip = try makeClip()
    try await store.save(StoredLibrary(), sequence: 1)
    #expect(hasFiles(clip))
  }

  @Test
  func `outdated saves are ignored`() async throws {
    let clip = try makeClip()
    let deleted = try makeClip()
    _ = try await store.load()
    try await store.save(StoredLibrary(clips: [clip]), sequence: 2)
    try await store.save(StoredLibrary(clips: [deleted]), sequence: 1)
    #expect(hasFiles(clip))
    #expect(!hasFiles(deleted))
    #expect(try await LibraryStore(folders: folders).load()?.clips == [clip])
  }

  @Test
  func `launching removes unfinished imports and files without a clip`() async throws {
    let clip = try makeClip()
    let orphan = try makeClip()
    try write(StoredLibrary(clips: [clip]))

    try FileManager.default.createDirectory(
      at: folders.stagingFolder(for: UUID()),
      withIntermediateDirectories: true,
    )

    _ = try await store.load()
    #expect(hasFiles(clip))
    #expect(!hasFiles(orphan))
    #expect(temporary.names(in: folders.staging).isEmpty)
  }

  @Test
  func `loading again doesn't disturb running imports`() async throws {
    try write(StoredLibrary())
    _ = try await store.load()
    let imported = try makeClip()
    let staged = folders.stagingFolder(for: UUID())
    try FileManager.default.createDirectory(at: staged, withIntermediateDirectories: true)
    _ = try await store.load()
    #expect(hasFiles(imported))
    #expect(FileManager.default.fileExists(atPath: staged.path))
  }

  @Test
  func `an unreadable library is kept and no clip is deleted`() async throws {
    let clip = try makeClip()
    let damaged = Data("{ damaged".utf8)
    try damaged.write(to: folders.library)
    #expect(try await store.load() == nil)
    let name = try #require(temporary.names(in: folders.root).first { $0.hasPrefix("library-unreadable-") })
    #expect(try Data(contentsOf: folders.root.appending(path: name)) == damaged)
    #expect(hasFiles(clip))

    // The next launch reads a new library that doesn't know the old clips.
    try await store.save(StoredLibrary(), sequence: 1)
    _ = try await LibraryStore(folders: folders).load()
    #expect(hasFiles(clip))
  }

  @Test
  func `a library that can't be read right now is never replaced`() async throws {
    // A folder in place of the file makes reading fail without the file being missing.
    try FileManager.default.createDirectory(at: folders.library, withIntermediateDirectories: true)

    await #expect(throws: (any Error).self) {
      try await store.load()
    }

    await #expect(throws: LibraryStoreError.notLoaded) {
      try await store.save(StoredLibrary(), sequence: 1)
    }

    // Trying again works once the file can be read.
    try FileManager.default.removeItem(at: folders.library)
    let library = try StoredLibrary(clips: [makeClip()])
    try write(library)
    #expect(try await store.load() == library)
    try await store.save(library, sequence: 2)
  }

  @Test
  func `clips without their media are dropped`() async throws {
    let clip = try makeClip()
    let withoutMedia = try makeClip()
    let withoutSound = try makeClip(soundFilename: "sound.m4a")

    try FileManager.default.removeItem(
      at: folders.folder(for: withoutMedia.id).appending(path: withoutMedia.mediaFilename)
    )

    try write(StoredLibrary(clips: [withoutMedia, clip, withoutSound]))
    #expect(try await store.load()?.clips == [clip])
  }

  // MARK: Private

  private let temporary: TemporaryFolder
  private let folders: ClipFolders
  private let store: LibraryStore

  /// Creates the media file too, but not a separate sound file.
  private func makeClip(soundFilename: String? = nil) throws -> Clip {
    let clip = Clip(
      id: UUID(),
      kind: .video,
      mediaFilename: "media.mov",
      soundFilename: soundFilename,
      duration: 12.5,
      loudness: -14.2,
    )

    let folder = folders.folder(for: clip.id)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    try Data("media".utf8).write(to: folder.appending(path: clip.mediaFilename))
    return clip
  }

  private func write(_ library: StoredLibrary) throws {
    try FileManager.default.createDirectory(at: folders.root, withIntermediateDirectories: true)
    try JSONEncoder().encode(library).write(to: folders.library)
  }

  private func hasFiles(_ clip: Clip) -> Bool {
    FileManager.default.fileExists(atPath: folders.folder(for: clip.id).path)
  }

}
