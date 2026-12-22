import Foundation

// MARK: - EngineState

/// What the engine is doing, reduced to what decides its next steps.
struct EngineState: Equatable, Sendable {
  var current: PlayRef?
  var next: PlayRef?
  var isPlaying = false
}

// MARK: - EngineStep

enum EngineStep: Equatable, Sendable {
  case unload
  case load(PlayItem, next: PlayItem?, isPlaying: Bool)
  case setNext(PlayItem?)
  case setPlaying(Bool)
}

// MARK: - EnginePlan

/// Compares what the engine does with what it should do.
enum EnginePlan {
  static func steps(from state: EngineState, to intent: PlaybackIntent) -> [EngineStep] {
    guard let item = intent.current else {
      return state.current == nil ? [] : [.unload]
    }

    guard let current = state.current else {
      return [.load(item, next: intent.next, isPlaying: intent.isPlaying)]
    }

    var steps = [EngineStep]()

    if item.ref == current {
      if state.isPlaying != intent.isPlaying {
        steps.append(.setPlaying(intent.isPlaying))
      }

      if state.next != intent.next?.ref {
        // Before resuming, but after pausing, so that nothing is prepared in vain.
        steps.insert(.setNext(intent.next), at: intent.isPlaying ? 0 : steps.count)
      }
    } else if item.ref.number < current.number {
      // The engine moved on by itself and the reducer doesn't know yet.
      if state.isPlaying != intent.isPlaying {
        steps.append(.setPlaying(intent.isPlaying))
      }
    } else {
      steps.append(.load(item, next: intent.next, isPlaying: intent.isPlaying))
    }

    return steps
  }
}
