import ComposableArchitecture
import Foundation

extension AppFeature {

  // MARK: Internal

  func handleImports(_ action: Imports, _ state: inout State) -> Effect<Action> {
    switch action {
    case .picked(let sources):
      // Clips added to an unread library would be lost when it is read.
      guard state.isLoaded, !sources.isEmpty else { return .none }
      let imports = sources.map { (id: uuid(), source: $0) }
      changeLibrary(&state) { $0.insertPlaceholders(imports.map(\.id)) }
      state.filter = .all
      state.runningImports.total += imports.count
      return .merge(imports.map { run($0.source, id: $0.id) })

    case .updated(let id, .progress(let progress)):
      changeLibrary(&state) { $0.setProgress(progress, for: id) }

    case .updated(let id, .finished(let clip)):
      guard state.isImporting(id), clip.id == id else { return .none }
      changeLibrary(&state) { $0.finishImport(clip) }
      summarizeIfDone(&state)

    case .failed(let id, let failure):
      guard state.isImporting(id) else { return .none }
      changeLibrary(&state) { $0.remove(id) }
      state.runningImports.failures.append(failure)
      summarizeIfDone(&state)

    case .summaryDismissed:
      state.importSummary = nil
    }

    return .none
  }

  // MARK: Private

  private func run(_ source: ImportSource, id: UUID) -> Effect<Action> {
    .run { send in
      do {
        for try await update in importer.run(source, id) {
          await send(.imports(.updated(id, update)))

          if case .finished = update {
            return
          }
        }

        // Without this, the place in the grid would show progress forever.
        await send(.imports(.failed(id, .unknown)))
      } catch {
        Self.logger.error("An import failed: \(error)")
        await send(.imports(.failed(id, error as? ImportFailure ?? .unknown)))
      }
    }
  }

  private func summarizeIfDone(_ state: inout State) {
    guard !state.library.isImporting else { return }

    if !state.runningImports.failures.isEmpty {
      // An earlier message may still be waiting, for example behind an open picker.
      let waiting = state.importSummary
      state.importSummary = ImportSummary(
        total: (waiting?.total ?? 0) + state.runningImports.total,
        failures: (waiting?.failures ?? []) + state.runningImports.failures,
      )
    }

    state.runningImports = ImportSummary(total: 0, failures: [])
  }

}

extension AppFeature.State {
  fileprivate func isImporting(_ id: UUID) -> Bool {
    guard case .importing = library.items[id: id] else { return false }
    return true
  }
}
