import Foundation
import Synchronization

/// Passes values to everyone who is listening at the moment.
final class Broadcast<Element: Sendable>: Sendable {

  // MARK: Internal

  func stream() -> AsyncStream<Element> {
    let (stream, continuation) = AsyncStream.makeStream(of: Element.self)
    let id = UUID()
    continuations.withLock { $0[id] = continuation }

    continuation.onTermination = { [weak self] _ in
      self?.continuations.withLock { $0[id] = nil }
    }

    return stream
  }

  func send(_ element: Element) {
    for continuation in continuations.withLock({ Array($0.values) }) {
      continuation.yield(element)
    }
  }

  // MARK: Private

  private let continuations = Mutex<[UUID: AsyncStream<Element>.Continuation]>([:])

}
