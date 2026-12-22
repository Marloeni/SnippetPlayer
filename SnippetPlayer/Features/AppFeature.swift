import ComposableArchitecture
import Foundation

// MARK: - AppFeature

/// The whole app shares one library, so one feature owns it. Its parts are split into extensions.
@Reducer
struct AppFeature {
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
    case endingSelected(EndingMode)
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

  var body: some ReducerOf<Self> {
    EmptyReducer()
  }
}

extension AppFeature.State {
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

  var visibleItems: [LibraryItem] {
    library.visibleItems(in: filter)
  }
}
