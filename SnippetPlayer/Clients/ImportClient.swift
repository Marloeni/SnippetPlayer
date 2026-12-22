import ComposableArchitecture
import Foundation

// MARK: - ImportClient

@DependencyClient
struct ImportClient: Sendable {
  /// Copies and analyzes one clip under the given ID. The stream ends after `finished`, or throws an
  /// ``ImportFailure``. A failed or cancelled import leaves no files behind.
  var run: @Sendable (_ source: ImportSource, _ id: UUID) -> AsyncThrowingStream<ImportUpdate, any Error> = { _, _ in
    .finished()
  }
}

// MARK: TestDependencyKey

extension ImportClient: TestDependencyKey {
  static let testValue = ImportClient()
  static let previewValue = ImportClient(run: { _, _ in .never })
}

extension DependencyValues {
  var importer: ImportClient {
    get { self[ImportClient.self] }
    set { self[ImportClient.self] = newValue }
  }
}
