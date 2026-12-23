import AVFoundation
import SwiftUI

// MARK: - VideoSurface

/// Shows the shared player's picture, but only while it belongs to this clip and is ready.
/// Otherwise it is transparent, so the still picture behind it stays visible.
struct VideoSurface: UIViewRepresentable {
  let clipID: UUID
  let player: AVPlayer
  let isShown: Bool

  static func dismantleUIView(_ view: VideoSurfaceView, coordinator _: ()) {
    view.disconnect()
  }

  func makeUIView(context _: Context) -> VideoSurfaceView {
    VideoSurfaceView(clipID: clipID)
  }

  func updateUIView(_ view: VideoSurfaceView, context _: Context) {
    view.connect(to: player)
    view.isShown = isShown
  }
}

// MARK: - VideoSurfaceView

final class VideoSurfaceView: UIView {

  // MARK: Lifecycle

  init(clipID: UUID) {
    self.clipID = clipID
    super.init(frame: .zero)
    isUserInteractionEnabled = false
    playerView.alpha = 0
    playerView.playerLayer?.videoGravity = .resizeAspect
    addSubview(playerView)
  }

  @available(*, unavailable)
  required init?(coder _: NSCoder) {
    fatalError("init(coder:) is not supported")
  }

  // MARK: Internal

  var isShown = false {
    didSet {
      if isShown != oldValue {
        updateVisibility()
      }
    }
  }

  override func layoutSubviews() {
    super.layoutSubviews()
    playerView.frame = bounds
    lastFrame?.frame = bounds
    matchHostClock()
  }

  override func didMoveToWindow() {
    super.didMoveToWindow()
    matchHostClock()
  }

  func connect(to player: AVPlayer) {
    guard let layer = playerView.playerLayer, layer.player !== player else { return }
    layer.player = player

    observations = [
      layer.observe(\.isReadyForDisplay) { [weak self] _, _ in
        onMain { self?.updateVisibility() }
      },
      player.observe(\.currentItem, options: [.prior]) { [weak self] _, change in
        let isPrior = change.isPrior
        onMain { isPrior ? self?.keepLastFrame() : self?.updateVisibility() }
      },
    ]

    // Also called when playing starts and after jumps.
    let interval = CMTime(value: 1, timescale: 2)
    let observer = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] _ in
      onMain { self?.matchHostClock() }
    }

    stopObservingTime = { player.removeTimeObserver(observer) }

    matchHostClock()
    updateVisibility()
  }

  func disconnect() {
    observations = []
    stopObservingTime?()
    stopObservingTime = nil
    playerView.playerLayer?.player = nil
  }

  // MARK: Private

  private let clipID: UUID
  private let playerView = PlayerLayerView()
  private var observations = [NSKeyValueObservation]()
  private var stopObservingTime: (() -> Void)?

  /// Covers the moment in which the player changes to another item, for example while this clip
  /// fades out and the next one is already loaded.
  private var lastFrame: UIView?

  private var isReady: Bool {
    guard
      let layer = playerView.playerLayer,
      layer.isReadyForDisplay,
      let asset = layer.player?.currentItem?.asset as? AVURLAsset
    else { return false }

    return asset.url.deletingLastPathComponent().lastPathComponent == clipID.uuidString
  }

  /// Undoes the delay of the window's clock. UIKit stops that clock while it takes the picture of a
  /// dragged view, and never catches up. Video frames carry the real time, so they appear late, and
  /// from about 0.1 seconds on not at all.
  private func matchHostClock() {
    guard let playerLayer = playerView.playerLayer else { return }
    let now = CACurrentMediaTime()
    let delay = now - layer.convertTime(now, from: nil)

    if abs(playerLayer.timeOffset - delay) > 0.002 {
      playerLayer.timeOffset = delay
    }
  }

  private func keepLastFrame() {
    guard playerView.alpha > 0, isReady, let snapshot = playerView.snapshotView(afterScreenUpdates: false) else { return }
    lastFrame?.removeFromSuperview()
    snapshot.frame = bounds
    addSubview(snapshot)
    lastFrame = snapshot
  }

  private func updateVisibility() {
    guard isShown, isReady else {
      playerView.alpha = 0

      if !isShown {
        lastFrame?.removeFromSuperview()
        lastFrame = nil
      }

      return
    }

    guard playerView.alpha == 0 else { return }

    let outgoing = lastFrame
    lastFrame = nil

    UIView.animate(withDuration: 0.2) {
      self.playerView.alpha = 1
      outgoing?.alpha = 0
    } completion: { _ in
      outgoing?.removeFromSuperview()
    }
  }

}

// MARK: - PlayerLayerView

private final class PlayerLayerView: UIView {
  override static var layerClass: AnyClass {
    AVPlayerLayer.self
  }

  var playerLayer: AVPlayerLayer? {
    layer as? AVPlayerLayer
  }
}

/// Runs at once if possible, because the last frame must be kept before the player moves on.
private nonisolated func onMain(_ action: @escaping @MainActor @Sendable () -> Void) {
  if Thread.isMainThread {
    MainActor.assumeIsolated(action)
  } else {
    Task { @MainActor in action() }
  }
}
