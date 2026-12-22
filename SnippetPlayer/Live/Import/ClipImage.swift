import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Reads and writes pictures of clips.
enum ClipImage {
  static let longestSide = 1200

  /// - Returns: `nil` if the data isn't a picture.
  static func decode(_ data: Data) -> CGImage? {
    guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }

    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: longestSide,
    ]

    return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  }

  static func write(_ image: CGImage, to url: URL) throws {
    let data = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)
    else { throw ImportFailure.unknown }

    let options = [kCGImageDestinationLossyCompressionQuality: 0.88]
    CGImageDestinationAddImage(destination, image, options as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { throw ImportFailure.unknown }
    try (data as Data).write(to: url)
  }
}
