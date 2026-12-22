import Foundation

/// The volume of a clip at each frame. It depends only on the position, so fades are the same after
/// seeking, when repeating, and in the background.
struct GainEnvelope: Equatable, Sendable {

  // MARK: Lifecycle

  init(totalFrames: Int, loudness: Double, sampleRate: Double = PlaybackGraph.sampleRate) {
    self.totalFrames = totalFrames

    // The fades of a very short clip together take up at most half of it.
    let halfDuration = Double(totalFrames) / sampleRate / 2
    let scale = min(1, halfDuration / (Self.fadeIn + Self.fadeOut))
    fadeInFrames = Int(Self.fadeIn * scale * sampleRate)
    fadeOutFrames = Int(Self.fadeOut * scale * sampleRate)

    // The limiter behind the mixer catches the peaks of a boosted clip.
    let decibels = min(max(Self.targetLoudness - loudness, -24), 24)
    level = loudness.isFinite ? Float(pow(10, decibels / 20)) : 1
  }

  // MARK: Internal

  static let fadeIn: TimeInterval = 0.3
  static let fadeOut: TimeInterval = 0.5
  static let targetLoudness = -16.0

  let totalFrames: Int
  let fadeInFrames: Int
  let fadeOutFrames: Int

  /// The constant gain that brings the clip to the target loudness.
  let level: Float

  func gain(at frame: Int) -> Float {
    level * fade(at: frame)
  }

  /// Whether any frame in the range is inside a fade.
  func fades(in range: Range<Int>) -> Bool {
    range.lowerBound < fadeInFrames || range.upperBound > totalFrames - fadeOutFrames
  }

  // MARK: Private

  private func fade(at frame: Int) -> Float {
    guard frame >= 0, frame < totalFrames else { return 0 }
    let rising = fadeInFrames > 0 ? Float(frame) / Float(fadeInFrames) : 1
    let falling = fadeOutFrames > 0 ? Float(totalFrames - 1 - frame) / Float(fadeOutFrames) : 1
    return smooth(min(rising, 1)) * smooth(min(falling, 1))
  }

  private func smooth(_ value: Float) -> Float {
    value * value * (3 - 2 * value)
  }

}
