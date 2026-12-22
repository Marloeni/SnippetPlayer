import AVFoundation
import CoreGraphics

/// Picks a frame that says something about the video. Many start black or fade in.
enum StillFrame {

  // MARK: Internal

  @concurrent
  static func image(of asset: AVURLAsset, duration: TimeInterval) async throws -> CGImage {
    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.maximumSize = CGSize(width: ClipImage.longestSide, height: ClipImage.longestSide)
    generator.dynamicRangePolicy = .forceSDR
    generator.requestedTimeToleranceBefore = CMTime(seconds: 0.2, preferredTimescale: 600)
    generator.requestedTimeToleranceAfter = CMTime(seconds: 0.2, preferredTimescale: 600)

    var brightest: (image: CGImage, brightness: Double)?

    for time in times(duration: duration) {
      try Task.checkCancellation()
      let time = CMTime(seconds: time, preferredTimescale: 600)
      guard
        let image = try? await generator.image(at: time).image,
        let look = Look(image)
      else { continue }

      if look.isClear {
        return image
      }

      if look.brightness > brightest?.brightness ?? -1 {
        brightest = (image, look.brightness)
      }
    }

    guard let brightest else { throw ImportFailure.unsupportedFormat }
    return brightest.image
  }

  static func times(duration: TimeInterval) -> [TimeInterval] {
    let early = [0.5, 1].filter { $0 < duration }
    return early + [0.1, 0.25, 0.5, 0.75].map { $0 * duration }.filter { $0 > early.last ?? 0 } + [0]
  }

  // MARK: Private

  private struct Look {

    // MARK: Lifecycle

    init?(_ image: CGImage) {
      let side = 32
      var pixels = [UInt8](repeating: 0, count: side * side)
      let isDrawn = pixels.withUnsafeMutableBytes { bytes in
        guard
          let context = CGContext(
            data: bytes.baseAddress,
            width: side,
            height: side,
            bitsPerComponent: 8,
            bytesPerRow: side,
            space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue,
          )
        else { return false }

        context.interpolationQuality = .medium
        context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
        return true
      }

      guard isDrawn else { return nil }

      let values = pixels.map { Double($0) / 255 }
      let mean = values.reduce(0, +) / Double(values.count)
      brightness = mean
      contrast = (values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / Double(values.count)).squareRoot()
    }

    // MARK: Internal

    let brightness: Double
    let contrast: Double

    var isClear: Bool {
      brightness > 0.12 && contrast > 0.03
    }

  }

}
