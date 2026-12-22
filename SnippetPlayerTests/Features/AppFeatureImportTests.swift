import ComposableArchitecture
import Foundation
import Testing

@testable import SnippetPlayer

@MainActor
struct AppFeatureImportTests {

  // MARK: Internal

  @Test
  func `imports go to the top in picked order without touching playback`() async {
    let calls = ClientCalls()
    let imports = Imports()
    let state = AppFeature.State.loaded("Ab", current: "A", isPlaying: true, filter: .favorites)
    let store = makeStore(state, calls: calls) { $0.importer = imports.client }

    await store.send(.imports(.picked([source, source]))) {
      $0.library.insertPlaceholders([UUID(0), UUID(1)])
      $0.filter = .all
      $0.runningImports.total = 2
    }

    #expect(store.state.visibleItems.map(\.id) == [UUID(0), UUID(1), .letter("A"), .letter("b")])
    #expect(store.state.nextLetter == "b")

    imports.yield(.progress(0.5), for: UUID(1))
    await store.receive(\.imports.updated) { $0.library.setProgress(0.5, for: UUID(1)) }

    // The second one is ready first and still comes second.
    imports.yield(.finished(.fixture(id: UUID(1))), for: UUID(1))
    await store.receive(\.imports.updated) { $0.library.finishImport(.fixture(id: UUID(1))) }
    imports.yield(.finished(.fixture(id: UUID(0))), for: UUID(0))

    await store.receive(\.imports.updated) {
      $0.library.finishImport(.fixture(id: UUID(0)))
      $0.runningImports = ImportSummary(total: 0, failures: [])
    }

    await store.finish()

    #expect(store.state.currentRef == PlayRef(0, "A"))
    #expect(calls.intents.value.isEmpty)
    #expect(calls.saved?.clips.map(\.id) == [UUID(0), UUID(1), .letter("A"), .letter("b")])
  }

  @Test
  func `importing the same clip again adds it again`() async {
    let store = makeStore(.loaded("")) {
      $0.importer.run = { _, id in
        AsyncThrowingStream {
          $0.yield(.finished(.fixture(id: id)))
          $0.finish()
        }
      }
    }

    for index in 0..<2 {
      await store.send(.imports(.picked([source]))) {
        $0.library.insertPlaceholders([UUID(index)])
        $0.runningImports.total = 1
      }

      await store.receive(\.imports.updated) {
        $0.library.finishImport(.fixture(id: UUID(index)))
        $0.runningImports.total = 0
      }
    }

    await store.finish()
    #expect(store.state.library.clips.map(\.id) == [UUID(1), UUID(0)])
    #expect(store.state.currentClip == nil)
    #expect(!store.state.isPlaying)
  }

  @Test
  func `some can fail, and one message says so at the end`() async {
    let imports = Imports()
    let store = makeStore(.loaded("a")) { $0.importer = imports.client }

    await store.send(.imports(.picked([source, source, source]))) {
      $0.library.insertPlaceholders([UUID(0), UUID(1), UUID(2)])
      $0.runningImports.total = 3
    }

    imports.fail(ImportFailure.noSound, for: UUID(1))

    await store.receive(\.imports.failed) {
      $0.library.remove(UUID(1))
      $0.runningImports.failures = [.noSound]
    }

    // More can be picked in the meantime. There is still only one message.
    await store.send(.imports(.picked([source]))) {
      $0.library.insertPlaceholders([UUID(3)])
      $0.runningImports.total = 4
    }

    imports.yield(.finished(.fixture(id: UUID(0))), for: UUID(0))
    await store.receive(\.imports.updated) { $0.library.finishImport(.fixture(id: UUID(0))) }
    imports.yield(.finished(.fixture(id: UUID(3))), for: UUID(3))
    await store.receive(\.imports.updated) { $0.library.finishImport(.fixture(id: UUID(3))) }

    imports.fail(CocoaError(.fileReadUnknown), for: UUID(2))

    await store.receive(\.imports.failed) {
      $0.library.remove(UUID(2))
      $0.runningImports = ImportSummary(total: 0, failures: [])
      $0.importSummary = ImportSummary(total: 4, failures: [.noSound, .unknown])
    }

    #expect(store.state.library.clips.map(\.id) == [UUID(3), UUID(0), .letter("a")])

    await store.send(.imports(.summaryDismissed)) { $0.importSummary = nil }
    await store.finish()
  }

  @Test
  func `a message that is still waiting includes later failures`() async {
    let imports = Imports()
    var state = AppFeature.State.loaded("a")
    state.importSummary = ImportSummary(total: 3, failures: [.noSound])
    let store = makeStore(state) { $0.importer = imports.client }
    await store.send(.imports(.picked([source]))) {
      $0.library.insertPlaceholders([UUID(0)])
      $0.runningImports.total = 1
    }

    imports.fail(ImportFailure.unsupportedFormat, for: UUID(0))

    await store.receive(\.imports.failed) {
      $0.library.remove(UUID(0))
      $0.runningImports.total = 0
      $0.importSummary = ImportSummary(total: 4, failures: [.noSound, .unsupportedFormat])
    }

    await store.finish()
  }

  @Test(arguments: [true, false])
  func `an import that ends without a result counts as failed`(isCancelled: Bool) async {
    let imports = Imports()
    let store = makeStore(.loaded("")) { $0.importer = imports.client }
    await store.send(.imports(.picked([source]))) {
      $0.library.insertPlaceholders([UUID(0)])
      $0.runningImports.total = 1
    }

    // It is possible to look at the empty favorites meanwhile.
    await store.send(.grid(.filterButtonTapped)) { $0.filter = .favorites }

    imports.fail(isCancelled ? CancellationError() : nil, for: UUID(0))

    await store.receive(\.imports.failed) {
      $0.library.remove(UUID(0))
      $0.filter = .all
      $0.runningImports.total = 0
      $0.importSummary = ImportSummary(total: 1, failures: [.unknown])
    }

    await store.finish()
  }

  @Test
  func `imports become up next where the order puts them`() async {
    let imports = Imports()
    let store = makeStore(.loaded("ab", current: "b", isPlaying: true)) { $0.importer = imports.client }
    #expect(store.state.nextLetter == "a")
    store.exhaustivity = .off
    await store.send(.imports(.picked([source])))
    #expect(store.state.nextLetter == "a")
    imports.yield(.finished(.fixture(id: UUID(0))), for: UUID(0))
    await store.receive(\.imports.updated)
    #expect(store.state.intent.next?.ref == PlayRef(number: 1, clipID: UUID(0)))
    #expect(store.state.currentRef == PlayRef(0, "b"))
    await store.finish()
  }

  @Test
  func `nothing is imported before the library is read or without a selection`() async {
    await makeStore().send(.imports(.picked([source])))
    await makeStore(.loaded("a")).send(.imports(.picked([])))
  }

  // MARK: Private

  /// Imports that the test advances by hand.
  private struct Imports: Sendable {

    // MARK: Internal

    var client: ImportClient {
      ImportClient(run: { [streams] _, id in
        streams.withValue { $0.stream(for: id).stream }
      })
    }

    func yield(_ update: ImportUpdate, for id: UUID) {
      streams.withValue { _ = $0.stream(for: id).continuation.yield(update) }
    }

    func fail(_ error: any Error?, for id: UUID) {
      streams.withValue { $0.stream(for: id).continuation.finish(throwing: error) }
    }

    // MARK: Private

    private struct Streams: Sendable {
      typealias Pair = (
        stream: AsyncThrowingStream<ImportUpdate, any Error>,
        continuation: AsyncThrowingStream<ImportUpdate, any Error>.Continuation,
      )

      var pairs = [UUID: Pair]()

      mutating func stream(for id: UUID) -> Pair {
        if let pair = pairs[id] {
          return pair
        }

        let pair = AsyncThrowingStream<ImportUpdate, any Error>.makeStream()
        pairs[id] = pair
        return pair
      }
    }

    private let streams = LockIsolated(Streams())

  }

  private let source = ImportSource.file(URL(filePath: "/clip.mov"))

}
