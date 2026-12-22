import AVFoundation
import UIKit

// MARK: - VideoTarget

struct VideoTarget: Equatable, Sendable {
  let clip: Clip
  let anchor: PlaybackAnchor
}

// MARK: - VideoFollower

/// Shows the moving picture of a clip in time with the sound, which comes from ``AudioEngine``.
///
/// iOS stops videos in the background. The sound doesn't depend on this player, so it simply waits
/// and catches up when the app returns.
@MainActor
final class VideoFollower {

  // MARK: Lifecycle

  init() {
    player.isMuted = true
    player.automaticallyWaitsToMinimizeStalling = false
    player.allowsExternalPlayback = false
    player.actionAtItemEnd = .pause
    player.sourceClock = CMClockGetHostTimeClock()
  }

  // MARK: Internal

  let player = AVPlayer()

  func follow(_ targets: AsyncStream<VideoTarget?>) async {
    isInBackground = UIApplication.shared.applicationState == .background
    let center = NotificationCenter.default
    let background = Task { [weak self] in
      for await _ in center.notifications(named: UIApplication.didEnterBackgroundNotification).map({ _ in }) {
        self?.isInBackground = true
        self?.update()
      }
    }

    let foreground = Task { [weak self] in
      for await _ in center.notifications(named: UIApplication.willEnterForegroundNotification).map({ _ in }) {
        self?.isInBackground = false
        self?.update()
      }
    }

    for await target in targets where target != self.target {
      self.target = target
      update()
    }

    background.cancel()
    foreground.cancel()
  }

  // MARK: Private

  /// How far picture and sound may be apart before the picture jumps.
  private static let tolerance: TimeInterval = 0.04

  private var target: VideoTarget?
  private var isInBackground = false

  /// How much later each clip's sound is than its picture. See ``SoundOffset``.
  private var offsets = [UUID: TimeInterval]()
  private var loadedClip: UUID?
  private var readiness: NSKeyValueObservation?
  private var driftCheck: Task<Void, Never>?

  private func update() {
    driftCheck?.cancel()
    driftCheck = nil

    guard !isInBackground, let target else {
      player.pause()

      if target == nil {
        readiness = nil
        loadedClip = nil
        player.replaceCurrentItem(with: nil)
      }

      return
    }

    if loadedClip != target.clip.id || player.currentItem?.status == .failed {
      load(target.clip)
    } else if let item = player.currentItem {
      synchronizeIfReady(item)
    }
  }

  private func load(_ clip: Clip) {
    loadedClip = clip.id
    let item = AVPlayerItem(url: ClipFiles.media(for: clip))
    readiness = item.observe(\.status) { [weak self] _, _ in
      Task { @MainActor in self?.synchronizeIfReady(item) }
    }

    player.pause()
    player.replaceCurrentItem(with: item)
    measureOffset(of: clip)
  }

  private func measureOffset(of clip: Clip) {
    guard offsets[clip.id] == nil else { return }
    offsets[clip.id] = 0

    Task { [weak self] in
      let offset = await SoundOffset.measure(clip)
      guard abs(offset) > 0.005, let self else { return }
      offsets[clip.id] = offset

      if loadedClip == clip.id, let item = player.currentItem {
        synchronizeIfReady(item)
      }
    }
  }

  private func synchronizeIfReady(_ item: AVPlayerItem) {
    guard item === player.currentItem, item.status == .readyToPlay else { return }
    synchronize()
  }

  private func synchronize() {
    guard !isInBackground, let anchor = target?.anchor else { return }

    guard anchor.isAdvancing else {
      player.pause()
      player.seek(to: time(videoPosition(anchor.position)), toleranceBefore: .zero, toleranceAfter: .zero)
      return
    }

    // Slightly ahead, so that the picture has time to load instead of starting late.
    let hostTime = max(PlaybackAnchor.now, anchor.hostTime) + 0.05
    player.setRate(1, time: time(videoPosition(anchor.position(at: hostTime))), atHostTime: time(hostTime))
    startDriftCheck()
  }

  private func startDriftCheck() {
    driftCheck?.cancel()

    driftCheck = Task { [weak self] in
      try? await Task.sleep(for: .seconds(1))
      guard !Task.isCancelled, let self, let anchor = target?.anchor, let item = player.currentItem else { return }
      let expected = videoPosition(anchor.position(at: PlaybackAnchor.now))
      if expected >= item.duration.seconds {
        // The picture can be shorter than the sound. Its last frame stays.
        return
      }

      if abs(player.currentTime().seconds - expected) > Self.tolerance {
        synchronize()
      } else {
        startDriftCheck()
      }
    }
  }

  private func videoPosition(_ soundPosition: TimeInterval) -> TimeInterval {
    max(0, soundPosition - (loadedClip.flatMap { offsets[$0] } ?? 0))
  }

  private func time(_ seconds: TimeInterval) -> CMTime {
    CMTime(seconds: seconds, preferredTimescale: 48000)
  }

}
