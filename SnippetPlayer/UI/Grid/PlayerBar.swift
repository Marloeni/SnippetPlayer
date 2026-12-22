import ComposableArchitecture
import SwiftUI

// MARK: - BottomBar

/// The player bar, with the message about a move floating above it.
struct BottomBar: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>
  let playerNamespace: Namespace.ID

  var body: some View {
    VStack(spacing: 0) {
      if let clip = store.currentClip {
        PlayerBar(store: store, clip: clip, playerNamespace: playerNamespace)
          .padding(.horizontal, 12)
          .padding(.bottom, 4)
          .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
      }
    }
    .frame(maxWidth: .infinity)
    .overlay(alignment: .top) {
      ZStack {
        if store.isMoveMessageVisible {
          MoveMessage()
            .allowsHitTesting(false)
            .transition(.opacity)
        }
      }
      .alignmentGuide(.top) { $0[.bottom] + 12 }
    }
    .animation(.default, value: store.isMoveMessageVisible)
    .animation(.default, value: store.currentClip == nil)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - PlayerBar

/// Opens the full player, except for its two buttons.
private struct PlayerBar: View {

  // MARK: Internal

  let store: StoreOf<AppFeature>
  let clip: Clip
  let playerNamespace: Namespace.ID

  var body: some View {
    HStack(spacing: 0) {
      Button {
        store.send(.player(.barTapped))
      } label: {
        HStack(spacing: 12) {
          ClipPicture(id: clip.id)
            .frame(width: 48, height: 48)
            .clipShape(.rect(cornerRadius: 12))

          VStack(alignment: .leading, spacing: 4) {
            if let name = clip.name {
              Text(name)
                .font(.subheadline)
                .fontWeight(.semibold)
                .lineLimit(1)
            }

            WhatFollows(ending: store.queue.ending, scope: store.queue.scope, clipID: store.upNext?.id)
          }
          .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 10)
        .padding(.vertical, 10)
        .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(clip.name ?? "Snippet")
      .accessibilityValue(accessibilityValue)
      .accessibilityAddTraits(.isButton)
      .accessibilityAction { store.send(.player(.barTapped)) }
      .accessibilityHint("Opens the player")

      BarButton(
        title: store.isPlaying ? "Pause" : "Play",
        symbol: store.isPlaying ? "pause.fill" : "play.fill",
      ) {
        store.send(.player(.playPauseButtonTapped))
      }

      BarButton(title: "Next", symbol: "forward.end.fill") {
        store.send(.player(.nextButtonTapped))
      }
      .padding(.trailing, 6)
    }
    // Larger text would leave no room for the name between the picture and the buttons.
    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    .floating(.readable.interactive(), cornerRadius: Self.cornerRadius)
    .matchedTransitionSource(id: PlayerTransition.id, in: playerNamespace) { source in
      source.clipShape(.rect(cornerRadius: Self.cornerRadius))
    }
  }

  // MARK: Private

  private static let cornerRadius = 22.0

  private var accessibilityValue: String {
    guard store.queue.ending != .repeatOne else { return "Repeats" }
    guard let next = store.upNext else { return "" }
    let start = store.queue.scope == .favorites ? "Only favorites, next" : "Up next"
    return "\(start): \(next.name ?? "Snippet")"
  }

}

// MARK: - WhatFollows

/// Names the clip that will really follow. A label, not a button.
private struct WhatFollows: View {

  // MARK: Internal

  let ending: EndingMode
  let scope: ClipScope
  let clipID: UUID?

  var body: some View {
    HStack(spacing: 6) {
      if ending == .repeatOne {
        Image(systemName: "repeat")
      } else if let clipID {
        label
          .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1)
          .minimumScaleFactor(0.8)

        ClipPicture(id: clipID)
          .frame(width: pictureSize, height: pictureSize)
          .clipShape(.rect(cornerRadius: 5))
      }
    }
    .font(.footnote)
  }

  // MARK: Private

  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  @ScaledMetric(relativeTo: .footnote)
  private var pictureSize = 20.0

  private var label: Text {
    switch scope {
    case .all: Text("Up next")
    case .favorites: Text("\(Image(systemName: "heart.fill")) Only favorites · Next")
    }
  }

}

// MARK: - BarButton

private struct BarButton: View {
  let title: String
  let symbol: String
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 20, weight: .semibold))
        .contentTransition(.symbolEffect(.replace))
        .frame(width: 44, height: 48)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .accessibilityLabel(title)
  }
}

// MARK: - MoveMessage

private struct MoveMessage: View {

  // MARK: Internal

  var body: some View {
    Text(Self.text)
      .font(.subheadline)
      .fontWeight(.medium)
      .multilineTextAlignment(.center)
      .padding(.horizontal, 18)
      .padding(.vertical, 12)
      .floating(.readable, cornerRadius: 24)
      .padding(.horizontal, 16)
      .fixedSize(horizontal: false, vertical: true)
      .onAppear {
        AccessibilityNotification.Announcement(Self.text).post()
      }
  }

  // MARK: Private

  private static let text = "Moved here and in all snippets"

}

extension Glass {
  /// Tinted, so text stays readable in front of any picture.
  fileprivate static var readable: Glass {
    .regular.tint(Color(uiColor: .systemBackground).opacity(0.6))
  }
}

extension View {
  /// Glass with a hairline and a shadow, because it has no visible edge on an empty background.
  fileprivate func floating(_ glass: Glass, cornerRadius: CGFloat) -> some View {
    glassEffect(glass, in: .rect(cornerRadius: cornerRadius))
      .overlay {
        RoundedRectangle(cornerRadius: cornerRadius)
          .strokeBorder(.primary.opacity(0.1), lineWidth: 0.5)
          .allowsHitTesting(false)
      }
      .shadow(color: .black.opacity(0.1), radius: 12, y: 4)
  }
}
