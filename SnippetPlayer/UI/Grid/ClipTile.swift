import ComposableArchitecture
import SwiftUI

// MARK: - ClipTile

/// A clip in the grid. The heart is a sibling of the tile's button, so it can't start playback.
struct ClipTile: View {

  // MARK: Internal

  enum Activity {
    case none
    case playing
    case paused
  }

  let store: StoreOf<AppFeature>
  let clip: Clip
  let activity: Activity
  let position: Int
  let count: Int

  var body: some View {
    Button {
      store.send(.grid(.clipTapped(clip.id)))
    } label: {
      VStack(alignment: .leading, spacing: 8) {
        TilePicture(id: clip.id, kind: clip.kind, activity: activity)

        if let name = clip.name {
          Text(name)
            .font(.subheadline)
            .fontWeight(.medium)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 4)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .contentShape(.rect)
    }
    .buttonStyle(.plain)
    .overlay(alignment: .topTrailing) {
      HeartButton(isFavorite: clip.isFavorite) {
        store.send(.player(.favoriteButtonTapped(clip.id)))
      }
    }
    .contentShape(.dragPreview, dragShape)
    .contextMenu {
      ClipMenu(clip: clip) { store.send(.player($0)) }
    } preview: {
      // With its own preview, the menu always opens below. It would open above the lower clips
      // otherwise, and dragging towards a menu picks an item instead of moving the clip.
      ClipPicture(id: clip.id)
        .frame(width: 180, height: 240)
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(clip.name ?? "Snippet")
    .accessibilityValue(accessibilityValue)
    .accessibilityAddTraits(.isButton)
    .accessibilityAction {
      store.send(.grid(.clipTapped(clip.id)))
    }
    .accessibilityActions {
      ClipMenu(clip: clip) { store.send(.player($0)) }

      if position > 1 {
        Button("Move Earlier") { store.send(.grid(.moveEarlierTapped(clip.id))) }
      }

      if position < count {
        Button("Move Later") { store.send(.grid(.moveLaterTapped(clip.id))) }
      }
    }
  }

  // MARK: Private

  /// Rounded less below a name, whose first letter would be cut off otherwise.
  private var dragShape: UnevenRoundedRectangle {
    let bottom = clip.name == nil ? TilePicture.cornerRadius : 8
    return UnevenRoundedRectangle(
      topLeadingRadius: TilePicture.cornerRadius,
      bottomLeadingRadius: bottom,
      bottomTrailingRadius: bottom,
      topTrailingRadius: TilePicture.cornerRadius,
    )
  }

  private var accessibilityValue: String {
    var parts = ["\(position) of \(count)"]
    if clip.isFavorite {
      parts.append("favorite")
    }

    switch activity {
    case .none: break
    case .playing: parts.append("playing")
    case .paused: parts.append("paused")
    }

    return parts.joined(separator: ", ")
  }

}

// MARK: - TilePicture

struct TilePicture: View {

  // MARK: Internal

  static let cornerRadius = 18.0

  let id: UUID
  let kind: Clip.Kind
  let activity: ClipTile.Activity

  var body: some View {
    ClipPicture(id: id)
      .aspectRatio(3 / 4, contentMode: .fit)
      .clipShape(.rect(cornerRadius: Self.cornerRadius))
      .overlay(alignment: .bottom) {
        HStack {
          if kind == .audio {
            Text("\(Image(systemName: "music.note")) Audio")
              .font(.caption)
              .fontWeight(.medium)
              .pictureBadge()
          }

          Spacer(minLength: 0)

          if activity != .none {
            SoundBars(isMoving: activity == .playing)
              .pictureBadge()
          }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(8)
      }
      .overlay {
        if activity != .none {
          RoundedRectangle(cornerRadius: Self.cornerRadius + Self.outlineDistance)
            .strokeBorder(.tint, lineWidth: Self.outlineWidth)
            .padding(-Self.outlineDistance)
        }
      }
  }

  // MARK: Private

  private static let outlineWidth = 3.0

  /// From the picture to the outer edge, so a thin gap separates the outline from any picture.
  private static let outlineDistance = 5.0

}

// MARK: - HeartButton

private struct HeartButton: View {
  let isFavorite: Bool
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: isFavorite ? "heart.fill" : "heart")
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.white)
        .contentTransition(.symbolEffect(.replace))
        .frame(width: 32, height: 32)
        .background(.black.opacity(0.5), in: .circle)
        .frame(width: 48, height: 48)
        .contentShape(.rect)
    }
    .buttonStyle(.plain)
  }
}

// MARK: - SoundBars

/// Frozen while paused, and still with Reduce Motion.
private struct SoundBars: View {

  // MARK: Internal

  let isMoving: Bool

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: !isMoving || reduceMotion)) { context in
      let time = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate

      HStack(spacing: 2) {
        ForEach(Self.speeds.indices, id: \.self) { index in
          Capsule()
            .frame(width: 3, height: height * level(of: index, at: time))
        }
      }
      .frame(height: height)
    }
  }

  // MARK: Private

  /// Different speeds, so the bars never move together.
  private static let speeds = [5.3, 7.9, 6.4, 9.1]

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @ScaledMetric(relativeTo: .caption)
  private var height = 14.0

  private func level(of index: Int, at time: TimeInterval) -> Double {
    let phase = time * Self.speeds[index] + Double(index) * 1.7
    return 0.6 + 0.25 * sin(phase) + 0.15 * sin(phase * 0.37)
  }

}

extension View {
  /// White on dark, which stays readable on any picture.
  fileprivate func pictureBadge() -> some View {
    foregroundStyle(.white)
      .padding(.horizontal, 8)
      .padding(.vertical, 5)
      .background(.black.opacity(0.6), in: .capsule)
  }
}
