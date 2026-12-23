import ComposableArchitecture
import Foundation
import OSLog

// MARK: - AppFeature

/// The whole app shares one library, so one feature owns it. Its parts are split into extensions.
@Reducer
struct AppFeature {

  // MARK: Internal

  @ObservableState
  struct State: Equatable {
    /// Stays `false` until the library is read, so the empty state doesn't flash at launch.
    var isLoaded = false
    var library = Library()
    var queue = PlaybackQueue()

    /// Counts play-throughs. See ``PlayRef``.
    var playNumber = 0

    /// What the user wants, not what the engine is doing at this moment.
    var isPlaying = false
    var clock = PlaybackClock.zero
    var resumesAfterInterruption = false

    /// The view the grid shows. Playback has its own in ``PlaybackQueue/scope``.
    var filter = ClipScope.all
    var isPlayerPresented = false
    var dialog: Dialog?

    /// Counts and failures of the imports running now.
    var runningImports = ImportSummary(total: 0, failures: [])
    var importSummary: ImportSummary?

    /// "Moved here and in all snippets"
    var isMoveMessageVisible = false
  }

  enum Dialog: Equatable, Sendable {
    case rename(UUID, draft: String)
    case delete(UUID)
  }

  @CasePathable
  enum Action {
    case task
    case loaded(StoredLibrary?)
    case grid(Grid)
    case player(Player)
    case imports(Imports)
    case dialog(DialogAction)
    case playback(PlaybackEvent)
    case remote(RemoteCommand)
    case moveMessageExpired
  }

  @CasePathable
  enum Grid: Equatable, Sendable {
    case clipTapped(UUID)
    case moved([UUID], MoveTarget)
    case moveEarlierTapped(UUID)
    case moveLaterTapped(UUID)
    case filterButtonTapped
    case showAllButtonTapped
  }

  /// Sent by the player bar, the full player, and controls that appear in several places.
  @CasePathable
  enum Player: Equatable, Sendable {
    case barTapped
    case dismissed
    case playPauseButtonTapped
    case nextButtonTapped
    case previousButtonTapped
    case seeked(TimeInterval)
    case shuffleButtonTapped
    case repeatButtonTapped
    case favoriteButtonTapped(UUID)
    case renameButtonTapped(UUID)
    case deleteButtonTapped(UUID)
  }

  @CasePathable
  enum Imports: Equatable, Sendable {
    case picked([ImportSource])
    case updated(UUID, ImportUpdate)
    case failed(UUID, ImportFailure)
    case summaryDismissed
  }

  @CasePathable
  enum DialogAction: Equatable, Sendable {
    case draftChanged(String)
    case renameConfirmed
    case deleteConfirmed
    case dismissed
  }

  enum CancelID: Hashable {
    case loading
    case playbackEvents
    case remoteCommands
    case moveMessage
  }

  static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "SnippetPlayer", category: "AppFeature")

  @Dependency(\.continuousClock) var continuousClock
  @Dependency(\.date.now) var now
  @Dependency(\.importer) var importer
  @Dependency(\.library) var library
  @Dependency(\.nowPlaying) var nowPlaying
  @Dependency(\.playback) var playback
  @Dependency(\.sequence) var sequence
  @Dependency(\.uuid) var uuid
  @Dependency(\.withRandomNumberGenerator) var withRandomNumberGenerator

  /// The engine, the Lock Screen and the stored library follow the state, so no action can forget
  /// to update them.
  var body: some ReducerOf<Self> {
    Reduce { state, action in
      handle(action, &state)
    }
    .onChange(of: \.intent) { _, state in
      .run { [intent = state.intent, number = sequence.next()] _ in
        await playback.apply(intent, number)
      }
    }
    .onChange(of: \.nowPlaying) { _, state in
      .run { [info = state.nowPlaying, number = sequence.next()] _ in
        await nowPlaying.update(info, number)
      }
    }
    .onChange(of: \.stored) { old, state in
      // The first value is what was just read.
      guard old != nil, let stored = state.stored else { return .none }

      return .run { [number = sequence.next()] _ in
        try await library.save(stored, number)
      } catch: { error, _ in
        Self.logger.error("Saving the library failed: \(error)")
      }
    }
  }

  // MARK: Private

  private func handle(_ action: Action, _ state: inout State) -> Effect<Action> {
    switch action {
    case .task:
      return start(state)

    case .loaded(let stored):
      restore(stored, into: &state)
      return .none

    case .grid(let action):
      return handleGrid(action, &state)

    case .player(let action):
      return handlePlayer(action, &state)

    case .imports(let action):
      return handleImports(action, &state)

    case .dialog(let action):
      handleDialog(action, &state)
      return .none

    case .playback(let event):
      handlePlayback(event, &state)
      return .none

    case .remote(let command):
      return handleRemote(command, &state)

    case .moveMessageExpired:
      state.isMoveMessageVisible = false
      return .none
    }
  }

}

extension AppFeature.State {

  // MARK: Internal

  var currentClip: Clip? {
    queue.currentID.flatMap { library[$0] }
  }

  var currentRef: PlayRef? {
    queue.currentID.map { PlayRef(number: playNumber, clipID: $0) }
  }

  /// The clip that follows if nobody does anything.
  var upNext: Clip? {
    queue.automaticNext(in: library.clips).flatMap { library[$0] }
  }

  /// What the engine should be doing.
  var intent: PlaybackIntent {
    PlaybackIntent(
      current: playItem(currentClip, number: playNumber),
      next: playItem(upNext, number: playNumber + 1),
      isPlaying: isPlaying,
      showsVideo: isPlayerPresented,
    )
  }

  /// What the Lock Screen shows.
  var nowPlaying: NowPlaying? {
    currentClip.map { clip in
      NowPlaying(
        title: clip.name ?? "Snippet",
        subtitle: "Snippet Player",
        clipID: clip.id,
        duration: clip.duration,
        clock: clock,
        isPlaying: isPlaying,
      )
    }
  }

  /// `nil` until the library is read, so an unread library is never overwritten.
  var stored: StoredLibrary? {
    guard isLoaded else { return nil }

    return StoredLibrary(
      clips: library.clips,
      isShuffled: queue.isShuffled,
      repeatsOne: queue.repeatsOne,
      scope: queue.scope,
      currentID: queue.currentID,
    )
  }

  var visibleItems: [LibraryItem] {
    library.visibleItems(in: filter)
  }

  // MARK: Private

  private func playItem(_ clip: Clip?, number: Int) -> PlayItem? {
    clip.map { PlayItem(ref: PlayRef(number: number, clipID: $0.id), clip: $0) }
  }

}
