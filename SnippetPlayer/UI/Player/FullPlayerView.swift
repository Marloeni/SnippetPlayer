import AVFoundation
import ComposableArchitecture
import SwiftUI

// MARK: - FullPlayerView

struct FullPlayerView: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>

  var body: some View {
    NavigationStack {
      ZStack {
        if let clip = store.currentClip ?? lastClip {
          PlayerBackground(clipID: clip.id)
          PlayerContent(store: store, clip: clip)
        }
      }
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Close", systemImage: "chevron.down", action: close)
        }

        if let clip = store.currentClip {
          ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
              ClipMenu(clip: clip) { store.send(.player($0)) }
            }
          }
        }
      }
      .toolbarTitleDisplayMode(.inline)
      .toolbarBackgroundVisibility(.hidden, for: .navigationBar)
    }
    .accessibilityAction(.escape, close)
    .accessibilityAction(.magicTap) { store.send(.player(.playPauseButtonTapped)) }
    .onChange(of: store.currentClip, initial: true) { _, clip in
      lastClip = clip ?? lastClip
    }
  }

  // MARK: Private

  /// Stays visible while the player closes because the last clip was deleted.
  @State private var lastClip: Clip?

  private func close() {
    store.send(.player(.dismissed))
  }

}

// MARK: - PlayerContent

/// Fills the screen with the picture as large as possible, or scrolls if the text needs more space.
private struct PlayerContent: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>
  let clip: Clip

  var body: some View {
    ViewThatFits(in: .vertical) {
      sections

      ScrollView {
        sections
      }
      .scrollBounceBehavior(.basedOnSize)
    }
  }

  // MARK: Private

  private var sections: some View {
    VStack(spacing: 16) {
      PlayerStage(
        clipID: clip.id,
        isVideo: clip.kind == .video,
        hasStarted: store.isPlaying || store.clock.position > 0,
      )
      .frame(minHeight: 260, idealHeight: 260, maxHeight: .infinity)

      PlayerNameRow(
        name: clip.name,
        isFavorite: clip.isFavorite,
        rename: { store.send(.player(.renameButtonTapped(clip.id))) },
        toggleFavorite: { store.send(.player(.favoriteButtonTapped(clip.id))) },
      )

      PlayerScrubber(clipID: clip.id, duration: clip.duration, clock: store.clock) { position in
        store.send(.player(.seeked(position)))
      }

      PlayerTransport(isPlaying: store.isPlaying) { store.send(.player($0)) }

      EndingControl(selection: store.queue.ending) { store.send(.player(.endingSelected($0))) }
    }
    .padding(.horizontal, 24)
    .padding(.top, 4)
    .padding(.bottom, 8)
  }

}

// MARK: - PlayerBackground

/// The clip's own colors, softened so that text stays readable.
private struct PlayerBackground: View {
  let clipID: UUID

  var body: some View {
    // The color takes the size of the screen, so the enlarged picture can't widen the layout.
    Color(.systemBackground)
      .overlay {
        ClipPicture(id: clipID)
          .blur(radius: 60, opaque: true)
          .id(clipID)
          .transition(.opacity)
      }
      .overlay(.regularMaterial)
      .clipped()
      .ignoresSafeArea()
      .animation(.smooth(duration: 0.8), value: clipID)
      .accessibilityHidden(true)
  }
}
