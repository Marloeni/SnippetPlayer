import ComposableArchitecture

// MARK: - ImportClient + DependencyKey

extension ImportClient: DependencyKey {
  static let liveValue = live(folders: .live)

  static func live(folders: ClipFolders) -> ImportClient {
    let importer = ClipImporter(folders: folders)
    return ImportClient(run: { importer.run($0, id: $1) })
  }
}
