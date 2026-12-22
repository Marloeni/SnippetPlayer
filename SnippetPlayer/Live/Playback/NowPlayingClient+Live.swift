import ComposableArchitecture
import ImageIO
import MediaPlayer
import UIKit

// MARK: - NowPlayingClient + DependencyKey

extension NowPlayingClient: DependencyKey {
  static let liveValue: NowPlayingClient = {
    let commands = Broadcast<RemoteCommand>()
    return NowPlayingClient(
      update: { info, sequence in
        await NowPlayingCenter.shared.update(info, sequence: sequence, commands: commands)
      },
      commands: { commands.stream() },
    )
  }()
}

// MARK: - NowPlayingCenter

@MainActor
private final class NowPlayingCenter {

  // MARK: Internal

  static let shared = NowPlayingCenter()

  func update(_ info: NowPlaying?, sequence: Int, commands: Broadcast<RemoteCommand>) async {
    guard sequence > self.sequence else { return }
    self.sequence = sequence

    if !isRegistered {
      isRegistered = true
      RemoteCommands.register { commands.send($0) }
    }

    RemoteCommands.setEnabled(info != nil)

    guard let info else {
      MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
      return
    }

    show(info)

    if artwork?.clipID != info.clipID {
      let image = await LockScreenArtwork.image(for: info.clipID)

      // Another update may have been shown while the picture was loading.
      guard sequence == self.sequence else { return }
      artwork = image.map { (info.clipID, LockScreenArtwork.make($0)) }

      if artwork != nil {
        show(info)
      }
    }
  }

  // MARK: Private

  private var sequence = Int.min
  private var isRegistered = false
  private var artwork: (clipID: UUID, value: MPMediaItemArtwork)?

  private func show(_ info: NowPlaying) {
    var values: [String: Any] = [
      MPMediaItemPropertyTitle: info.title,
      MPMediaItemPropertyArtist: info.subtitle,
      MPMediaItemPropertyPlaybackDuration: info.duration,
      MPNowPlayingInfoPropertyMediaType: MPNowPlayingInfoMediaType.audio.rawValue,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: info.clock.position(at: .now, duration: info.duration),
      MPNowPlayingInfoPropertyPlaybackRate: info.isPlaying ? 1.0 : 0.0,
      MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0,
    ]

    if let artwork, artwork.clipID == info.clipID {
      values[MPMediaItemPropertyArtwork] = artwork.value
    }

    MPNowPlayingInfoCenter.default().nowPlayingInfo = values
  }

}

// MARK: - LockScreenArtwork

/// Not isolated, because the system asks for the picture on its own queue.
private enum LockScreenArtwork {
  @concurrent
  static func image(for clipID: UUID) async -> UIImage? {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: 900,
      kCGImageSourceShouldCacheImmediately: true,
    ]

    guard
      let source = CGImageSourceCreateWithURL(ClipFiles.picture(for: clipID) as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { return nil }

    return UIImage(cgImage: image)
  }

  nonisolated static func make(_ image: UIImage) -> MPMediaItemArtwork {
    MPMediaItemArtwork(boundsSize: image.size) { _ in image }
  }
}

// MARK: - RemoteCommands

/// Not isolated, because the system may call the handlers on any queue.
private enum RemoteCommands {
  nonisolated static func register(_ handler: @escaping @Sendable (RemoteCommand) -> Void) {
    let center = MPRemoteCommandCenter.shared()
    let simple: [(MPRemoteCommand, RemoteCommand)] = [
      (center.playCommand, .play),
      (center.pauseCommand, .pause),
      (center.togglePlayPauseCommand, .toggle),
      (center.nextTrackCommand, .next),
      (center.previousTrackCommand, .previous),
    ]

    for (command, value) in simple {
      command.addTarget { _ in
        handler(value)
        return .success
      }
    }

    center.changePlaybackPositionCommand.addTarget { event in
      guard let event = event as? MPChangePlaybackPositionCommandEvent else { return .commandFailed }
      handler(.seek(event.positionTime))
      return .success
    }
  }

  nonisolated static func setEnabled(_ isEnabled: Bool) {
    let center = MPRemoteCommandCenter.shared()
    let commands = [
      center.playCommand,
      center.pauseCommand,
      center.togglePlayPauseCommand,
      center.nextTrackCommand,
      center.previousTrackCommand,
      center.changePlaybackPositionCommand,
    ]

    for command in commands {
      command.isEnabled = isEnabled
    }
  }
}
