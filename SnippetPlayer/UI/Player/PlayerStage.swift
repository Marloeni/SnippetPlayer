import AVFoundation
import ComposableArchitecture
import ImageIO
import SwiftUI

// MARK: - PlayerStage

/// The moving video or the artwork, always shown in full.
struct PlayerStage: View {

  // MARK: Internal

  let clipID: UUID
  let isVideo: Bool

  /// The still picture was chosen to be recognizable, while the first video frame is often black.
  /// So the video appears only once the clip has started.
  let hasStarted: Bool

  var body: some View {
    ZStack {
      ClipStage(clipID: clipID, isVideo: isVideo, hasStarted: hasStarted)
        .id(clipID)
        .transition(.opacity.combined(with: .scale(reduceMotion ? 1 : 0.94)))
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .animation(.smooth(duration: 0.45), value: clipID)
    .accessibilityHidden(true)
  }

  // MARK: Private

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

}

// MARK: - ClipStage

private struct ClipStage: View {

  // MARK: Internal

  let clipID: UUID
  let isVideo: Bool
  let hasStarted: Bool

  var body: some View {
    ClipPicture(id: clipID)
      .overlay {
        if isVideo, let player = playback.videoPlayer() {
          VideoSurface(clipID: clipID, player: player, isShown: hasStarted)
        }
      }
      .aspectRatio(aspectRatio, contentMode: .fit)
      .clipShape(.rect(cornerRadius: 20, style: .continuous))
      .shadow(color: .black.opacity(0.18), radius: 20, y: 8)
  }

  // MARK: Private

  @Dependency(\.playback) private var playback

  /// Reads only the header of the picture file. The picture has the same shape as the video.
  private var aspectRatio: CGFloat {
    guard
      let source = CGImageSourceCreateWithURL(ClipFiles.picture(for: clipID) as CFURL, nil),
      let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
      let width = properties[kCGImagePropertyPixelWidth] as? CGFloat,
      let height = properties[kCGImagePropertyPixelHeight] as? CGFloat,
      width > 0,
      height > 0
    else {
      return 3 / 4
    }

    return width / height
  }

}
