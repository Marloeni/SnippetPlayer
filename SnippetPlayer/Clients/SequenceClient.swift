import ComposableArchitecture

// MARK: - SequenceClient

/// Numbers the calls to other clients. Effects can overtake each other, so the receiver uses the
/// number to ignore outdated calls. Reducers take the number synchronously, not inside the effect.
struct SequenceClient: Sendable {
  var next: @Sendable () -> Int
}

// MARK: DependencyKey

extension SequenceClient: DependencyKey {
  static var liveValue: SequenceClient {
    .counting
  }

  static var testValue: SequenceClient {
    .counting
  }

  static var counting: SequenceClient {
    let counter = LockIsolated(0)
    return SequenceClient {
      counter.withValue { value in
        value += 1
        return value
      }
    }
  }
}

extension DependencyValues {
  var sequence: SequenceClient {
    get { self[SequenceClient.self] }
    set { self[SequenceClient.self] = newValue }
  }
}
