#if DEBUG
import ComposableArchitecture
import SwiftUI

// MARK: - LibraryPreview

/// The main screen with made-up clips, whose pictures are drawn into the preview's own container.
private struct LibraryPreview: View {

  // MARK: Lifecycle

  init(
    count: Int,
    current: Int? = nil,
    isPlaying: Bool = false,
    change: (inout AppFeature.State) -> Void = { _ in },
  ) {
    let clips = (0..<count).map(Self.clip)
    var generator = SystemRandomNumberGenerator()
    var state = AppFeature.State()
    state.isLoaded = true
    state.library = Library(clips: clips)
    state.isPlaying = isPlaying

    if let current {
      state.queue.start(clips[current].id, scope: .all, in: clips, using: &generator)
    }

    change(&state)
    store = Store(initialState: state) { AppFeature() }

    for (index, clip) in clips.enumerated() {
      Self.drawPicture(for: clip.id, hue: Double(index) * 0.13)
    }
  }

  // MARK: Internal

  let store: StoreOf<AppFeature>

  var body: some View {
    LibraryView(store: store, playerNamespace: namespace, picker: .constant(nil))
  }

  // MARK: Private

  @Namespace private var namespace

  private static func clip(_ index: Int) -> Clip {
    Clip(
      id: UUID(uuid: (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, UInt8(index))),
      kind: index % 4 == 3 ? .audio : .video,
      mediaFilename: "media.mov",
      duration: 20,
      loudness: -14,
      name: index == 1 ? "Forest one" : nil,
      isFavorite: index % 3 == 0,
    )
  }

  private static func drawPicture(for id: UUID, hue: Double) {
    let size = CGSize(width: 450, height: 800)
    let picture = UIGraphicsImageRenderer(size: size).jpegData(withCompressionQuality: 0.8) { context in
      UIColor(hue: hue.truncatingRemainder(dividingBy: 1), saturation: 0.6, brightness: 0.7, alpha: 1).setFill()
      context.fill(CGRect(origin: .zero, size: size))
    }

    try? FileManager.default.createDirectory(at: ClipFiles.folder(for: id), withIntermediateDirectories: true)
    try? picture.write(to: ClipFiles.picture(for: id))
  }

}

#Preview("Nothing playing") {
  LibraryPreview(count: 8)
}

#Preview("Playing") {
  LibraryPreview(count: 8, current: 1, isPlaying: true)
}

#Preview("Paused, dark") {
  LibraryPreview(count: 8, current: 1)
    .preferredColorScheme(.dark)
}

#Preview("Importing") {
  LibraryPreview(count: 3) { state in
    let ids = [UUID(), UUID()]
    state.library.insertPlaceholders(ids)
    state.library.setProgress(0.4, for: ids[0])
  }
}

#Preview("Favorites after a move") {
  LibraryPreview(count: 8, current: 0, isPlaying: true) { state in
    state.filter = .favorites
    state.isMoveMessageVisible = true
  }
}

#Preview("No clips") {
  LibraryPreview(count: 0)
}
#endif
