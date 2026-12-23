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
      // The keyboard only belongs to the rename alert, so the picture keeps its size.
      .ignoresSafeArea(.keyboard)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Close", systemImage: "chevron.down", action: close)
        }

        if let clip = store.currentClip {
          ToolbarItem(placement: .topBarTrailing) {
            Menu("More", systemImage: "ellipsis") {
              ClipMenu(clip: clip, includesFavorite: false) { store.send(.player($0)) }
            }
            // An open menu must not switch to the next clip, or a tap could delete the wrong one.
            .id(clip.id)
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

      PlayerTransport(
        isPlaying: store.isPlaying,
        isShuffled: store.queue.isShuffled,
        repeatsOne: store.queue.repeatsOne,
      ) { store.send(.player($0)) }
    }
    .padding(.horizontal, 24)
    .padding(.top, 4)
    .padding(.bottom, 8)
  }

}

// MARK: - PlayerBackground

/// The clip's own colors, softened so that text stays readable.
private struct PlayerBackground: View {

  // MARK: Internal

  let clipID: UUID

  var body: some View {
    // The color takes the size of the screen, so the enlarged picture can't widen the layout.
    Color(.systemBackground)
      .overlay {
        ZStack {
          // Stays solid below the new picture. Fading both would let the bright background through.
          BlurredPicture(clipID: previousID ?? clipID)

          BlurredPicture(clipID: clipID)
            .id(clipID)
            .transition(.asymmetric(insertion: .opacity, removal: .identity))
        }
        .animation(.smooth(duration: 0.8), value: clipID)
      }
      .overlay(.regularMaterial)
      .clipped()
      .ignoresSafeArea()
      .accessibilityHidden(true)
      .onChange(of: clipID) { oldID, _ in
        previousID = oldID
      }
  }

  // MARK: Private

  @State private var previousID: UUID?

}

// MARK: - BlurredPicture

private struct BlurredPicture: View {
  let clipID: UUID

  var body: some View {
    ClipPicture(id: clipID)
      .blur(radius: 60, opaque: true)
  }
}
