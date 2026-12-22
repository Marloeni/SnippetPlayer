import SwiftUI

// MARK: - ClipPicture

/// A clip's still frame or artwork. It fills the space it is offered; the caller sets the shape.
///
/// Pictures much wider than that space are shown whole, in front of a blurred copy, unless they are
/// thumbnails.
struct ClipPicture: View {

  // MARK: Internal

  let id: UUID

  var body: some View {
    GeometryReader { geometry in
      LoadedPicture(
        request: PictureRequest(id: id, size: geometry.size, scale: displayScale),
        size: geometry.size,
      )
    }
    .accessibilityHidden(true)
  }

  // MARK: Private

  @Environment(\.displayScale) private var displayScale

}

// MARK: - LoadedPicture

private struct LoadedPicture: View {

  // MARK: Internal

  let request: PictureRequest
  let size: CGSize

  var body: some View {
    // The cache is read here, so a tile that scrolls back into view doesn't flash.
    let image = PictureCache.shared[request] ?? (loaded?.request.id == request.id ? loaded?.image : nil)

    ZStack {
      Rectangle()
        .fill(.fill.tertiary)

      if let image {
        if showsWhole(image) {
          filling(image)
            .blur(radius: size.width / 10, opaque: true)
            .overlay(.black.opacity(0.2))

          Image(uiImage: image)
            .resizable()
            .scaledToFit()
        } else {
          filling(image)
        }
      }
    }
    .frame(width: size.width, height: size.height)
    .clipped()
    .task(id: request) {
      var image = PictureCache.shared[request]
      if image == nil {
        image = await request.load()
        PictureCache.shared[request] = image
      }

      guard let image else { return }
      guard !Task.isCancelled else { return }
      loaded = (request, image)
    }
  }

  // MARK: Private

  private static let thumbnailWidth = 100.0

  @State private var loaded: (request: PictureRequest, image: UIImage)?

  private func filling(_ image: UIImage) -> some View {
    Image(uiImage: image)
      .resizable()
      .scaledToFill()
      .frame(width: size.width, height: size.height)
      .clipped()
  }

  private func showsWhole(_ image: UIImage) -> Bool {
    guard size.width > Self.thumbnailWidth, size.height > 0, image.size.height > 0 else { return false }
    return image.size.width / image.size.height > size.width / size.height * 1.25
  }

}

// MARK: - PictureRequest

private struct PictureRequest: Hashable, Sendable {

  // MARK: Lifecycle

  init(id: UUID, size: CGSize, scale: CGFloat) {
    self.id = id

    // Still frames are mostly 9:16 and fill the width, so they are taller than their space.
    let longestSide = max(size.width * 16 / 9, size.height) * scale
    pixels = Self.steps.first { CGFloat($0) >= longestSide } ?? Self.largest
  }

  // MARK: Internal

  let id: UUID

  /// The longest side. Only a few sizes exist, so small layout changes don't load a picture again.
  let pixels: Int

  @concurrent
  func load() async -> UIImage? {
    let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
    let url = ClipFiles.picture(for: id) as CFURL

    let options = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: pixels,
    ] as [CFString: Any] as CFDictionary

    guard
      !Task.isCancelled,
      let source = CGImageSourceCreateWithURL(url, sourceOptions),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options)
    else { return nil }

    return UIImage(cgImage: image)
  }

  // MARK: Private

  private static let largest = 1200
  private static let steps = [256, 640, 960, largest]

}

// MARK: - PictureCache

/// A clip's picture never changes, so nothing has to be invalidated.
@MainActor
private final class PictureCache {

  // MARK: Lifecycle

  private init() {
    images.totalCostLimit = 120 * 1024 * 1024
  }

  // MARK: Internal

  static let shared = PictureCache()

  subscript(request: PictureRequest) -> UIImage? {
    get {
      images.object(forKey: key(for: request))
    }
    set {
      guard let newValue else { return }
      let pixels = newValue.size.width * newValue.size.height
      images.setObject(newValue, forKey: key(for: request), cost: Int(pixels) * 4)
    }
  }

  // MARK: Private

  private let images = NSCache<NSString, UIImage>()

  private func key(for request: PictureRequest) -> NSString {
    "\(request.id)-\(request.pixels)" as NSString
  }

}
