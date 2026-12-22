import ComposableArchitecture
import Foundation

extension AppFeature {

  // MARK: Internal

  func handleGrid(_ action: Grid, _ state: inout State) -> Effect<Action> {
    switch action {
    case .clipTapped(let id):
      tapClip(id, &state)
      return .none

    case .moved(let ids, let target):
      return move(ids, to: target, &state)

    case .moveEarlierTapped(let id):
      let visible = state.visibleItems.map(\.id)
      guard let index = visible.firstIndex(of: id), index > 0 else { return .none }
      return move([id], to: .before(visible[index - 1]), &state)

    case .moveLaterTapped(let id):
      let visible = state.visibleItems.map(\.id)
      guard let index = visible.firstIndex(of: id), index < visible.count - 1 else { return .none }
      let following = visible.dropFirst(index + 2).first
      return move([id], to: following.map(MoveTarget.before) ?? .end, &state)

    case .filterButtonTapped:
      guard !state.library.items.isEmpty else { return .none }
      state.filter = state.filter == .all ? .favorites : .all
      return .none

    case .showAllButtonTapped:
      state.filter = .all
      return .none
    }
  }

  // MARK: Private

  private func tapClip(_ id: UUID, _ state: inout State) {
    guard state.library[id] != nil else { return }

    let isCurrent = id == state.queue.currentID

    changeQueue(&state) { [filter = state.filter] queue, clips, generator in
      queue.start(id, scope: filter, in: clips, using: &generator)
    }

    if isCurrent, state.isPlaying {
      state.isPlayerPresented = true
      return
    }

    if !isCurrent {
      state.playNumber += 1
      state.clock = .zero
    }

    setPlaying(true, &state)
  }

  private func move(_ ids: [UUID], to target: MoveTarget, _ state: inout State) -> Effect<Action> {
    let filter = state.filter
    let hasMoved = changeLibrary(&state) { $0.move(ids, to: target, in: filter) }
    guard hasMoved, filter == .favorites else { return .none }

    state.isMoveMessageVisible = true

    return .run { send in
      try await continuousClock.sleep(for: .seconds(2.5))
      await send(.moveMessageExpired)
    }
    .cancellable(id: CancelID.moveMessage, cancelInFlight: true)
  }

}
