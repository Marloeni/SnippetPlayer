import ComposableArchitecture

// MARK: - LibraryClient

@DependencyClient
struct LibraryClient: Sendable {
  /// Reads the library and clears away files of unfinished imports. `nil` on the first launch.
  var load: @Sendable () async throws -> StoredLibrary?

  /// Writes the library, then removes the files of clips that are no longer in it. Calls with an
  /// outdated sequence number are ignored.
  var save: @Sendable (_ library: StoredLibrary, _ sequence: Int) async throws -> Void
}

// MARK: TestDependencyKey

extension LibraryClient: TestDependencyKey {
  static let testValue = LibraryClient()
  static let previewValue = LibraryClient(load: { nil }, save: { _, _ in })
}

extension DependencyValues {
  var library: LibraryClient {
    get { self[LibraryClient.self] }
    set { self[LibraryClient.self] = newValue }
  }
}
