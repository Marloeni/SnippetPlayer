import ComposableArchitecture

// MARK: - LibraryClient + DependencyKey

extension LibraryClient: DependencyKey {
  static let liveValue = live(folders: .live)

  static func live(folders: ClipFolders) -> LibraryClient {
    let store = LibraryStore(folders: folders)
    return LibraryClient(
      load: { try await store.load() },
      save: { try await store.save($0, sequence: $1) },
    )
  }
}
