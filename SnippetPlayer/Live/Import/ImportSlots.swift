import Foundation

/// Limits how many imports work at the same time. The others wait in the order they arrived.
actor ImportSlots {

  // MARK: Lifecycle

  init(count: Int) {
    free = count
  }

  // MARK: Internal

  func take() async throws {
    try Task.checkCancellation()

    if free > 0 {
      free -= 1
      return
    }

    let id = UUID()
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
        if Task.isCancelled {
          continuation.resume(throwing: CancellationError())
        } else {
          waiting.append(Waiter(id: id, continuation: continuation))
        }
      }
    } onCancel: {
      Task { await cancel(id) }
    }
  }

  func release() {
    if waiting.isEmpty {
      free += 1
    } else {
      waiting.removeFirst().continuation.resume()
    }
  }

  // MARK: Private

  private struct Waiter {
    let id: UUID
    let continuation: CheckedContinuation<Void, any Error>
  }

  private var free: Int
  private var waiting = [Waiter]()

  private func cancel(_ id: UUID) {
    guard let index = waiting.firstIndex(where: { $0.id == id }) else { return }
    waiting.remove(at: index).continuation.resume(throwing: CancellationError())
  }

}
