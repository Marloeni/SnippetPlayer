import CoreGraphics
import Foundation

/// Cover art for clips without a picture: the clip's own waveform on a color that is derived from it.
/// The same sound always gets the same picture.
struct Artwork {

  // MARK: Lifecycle

  init(levels: [Double]) {
    let loudest = max(levels.max() ?? 0, .leastNormalMagnitude)
    let quantized = levels.map { UInt8(($0 / loudest * 255).rounded()) }

    // FNV-1a, because Swift's own hash changes with every launch.
    seed = quantized.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }

    let averages = (0..<Self.barCount).map { bar in
      let range = bar * levels.count / Self.barCount..<(bar + 1) * levels.count / Self.barCount
      let energy = levels[range].reduce(0) { $0 + $1 * $1 } / Double(max(1, range.count))
      return energy.squareRoot() / loudest
    }

    // Most songs are about equally loud throughout. Stretching the difference gives each its own shape.
    let highest = averages.max() ?? 0
    let spread = max(highest - (averages.min() ?? 0), 0.02)
    bars = averages.map { max(0.06, 1 - (highest - $0) / spread * 0.8) * (highest > 0 ? 1 : 0) }
  }

  // MARK: Internal

  let seed: UInt64
  let bars: [Double]

  func image() -> CGImage? {
    let size = CGSize(width: 900, height: 1200)
    guard
      let space = CGColorSpace(name: CGColorSpace.sRGB),
      let context = CGContext(
        data: nil,
        width: Int(size.width),
        height: Int(size.height),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: space,
        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
      )
    else { return nil }

    let palette = Palette(seed: seed)
    drawBackground(palette, in: context, size: size)

    drawGlow(
      Self.color(lightness: 0.69, chroma: 0.19, hue: palette.hue),
      center: palette.mainLight,
      radius: 0.7,
      in: context,
      size: size,
    )

    drawGlow(
      Self.color(lightness: 0.6, chroma: 0.21, hue: palette.accent),
      center: palette.accentLight,
      radius: 0.62,
      in: context,
      size: size,
    )

    drawBars(in: context, size: size, tint: Self.color(lightness: 0.86, chroma: 0.09, hue: palette.accent))
    return context.makeImage()
  }

  // MARK: Private

  private struct SeededGenerator {
    var state: UInt64

    /// SplitMix64
    mutating func next(in range: ClosedRange<Double>) -> Double {
      state &+= 0x9E37_79B9_7F4A_7C15
      var value = state
      value = (value ^ (value >> 30)) &* 0xBF58_476D_1CE4_E5B9
      value = (value ^ (value >> 27)) &* 0x94D0_49BB_1331_11EB
      value ^= value >> 31
      let fraction = Double(value >> 11) / Double(1 << 53)
      return range.lowerBound + fraction * (range.upperBound - range.lowerBound)
    }
  }

  private struct Palette {

    // MARK: Lifecycle

    init(seed: UInt64) {
      var random = SeededGenerator(state: seed)
      isMirrored = random.next(in: 0...1) < 0.5

      // From green over blue and pink to orange. Mustard and olive look dirty when they are dark,
      // so the second hue also turns away from them.
      let hues = 0.42...1.13
      hue = random.next(in: hues)
      let distance = random.next(in: 0.14...0.22)
      let prefersForward = random.next(in: 0...1) < 0.5
      let isForward = hues.contains(hue + distance)
        && (prefersForward || !hues.contains(hue - distance))

      accent = isForward ? hue + distance : hue - distance

      let mainX = random.next(in: 0.05...0.35)
      let accentX = random.next(in: 0.75...1)
      mainLight = CGPoint(x: isMirrored ? 1 - mainX : mainX, y: random.next(in: 0.75...0.95))
      accentLight = CGPoint(x: isMirrored ? 1 - accentX : accentX, y: random.next(in: 0.05...0.25))
    }

    // MARK: Internal

    let hue: Double
    let accent: Double
    let isMirrored: Bool
    let mainLight: CGPoint
    let accentLight: CGPoint

  }

  private static let barCount = 24

  /// Equal lightness looks equally deep in every hue, unlike in HSB.
  private static func color(
    lightness: Double,
    chroma: Double,
    hue: Double,
  ) -> CGColor {
    let a = chroma * cos(hue * 2 * .pi)
    let b = chroma * sin(hue * 2 * .pi)
    let l = pow(lightness + 0.3963377774 * a + 0.2158037573 * b, 3)
    let m = pow(lightness - 0.1055613458 * a - 0.0638541728 * b, 3)
    let s = pow(lightness - 0.0894841775 * a - 1.2914855480 * b, 3)
    let linear = [
      4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
      -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
      -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s,
    ]

    let encoded = linear.map { value in
      let value = min(max(value, 0), 1)
      return value <= 0.0031308 ? 12.92 * value : 1.055 * pow(value, 1 / 2.4) - 0.055
    }

    return CGColor(srgbRed: encoded[0], green: encoded[1], blue: encoded[2], alpha: 1)
  }

  private func drawBackground(_ palette: Palette, in context: CGContext, size: CGSize) {
    let start = CGPoint(x: palette.isMirrored ? size.width : 0, y: size.height)
    let end = CGPoint(x: palette.isMirrored ? 0 : size.width, y: 0)

    let colors = [
      Self.color(lightness: 0.5, chroma: 0.18, hue: palette.hue),
      Self.color(lightness: 0.27, chroma: 0.12, hue: (palette.hue + palette.accent) / 2),
    ]

    if let gradient = CGGradient(colorsSpace: nil, colors: colors as CFArray, locations: nil) {
      context.drawLinearGradient(gradient, start: start, end: end, options: [])
    }
  }

  /// A soft light, which makes the surface look lit instead of flat.
  /// - Parameter center: From 0 to 1, starting at the bottom left.
  private func drawGlow(
    _ color: CGColor,
    center: CGPoint,
    radius: Double,
    in context: CGContext,
    size: CGSize,
  ) {
    let stops = (0...8).map { Double($0) / 8 }

    // Fades like a cosine, because a straight fade shows a bright dot in the middle.
    let colors = stops.compactMap { color.copy(alpha: color.alpha * (1 + cos($0 * .pi)) / 2) }
    guard
      let gradient = CGGradient(
        colorsSpace: nil,
        colors: colors as CFArray,
        locations: stops.map { CGFloat($0) },
      )
    else { return }

    let center = CGPoint(x: center.x * size.width, y: center.y * size.height)
    context.drawRadialGradient(
      gradient,
      startCenter: center,
      startRadius: 0,
      endCenter: center,
      endRadius: radius * size.height,
      options: [],
    )
  }

  private func drawBars(in context: CGContext, size: CGSize, tint: CGColor) {
    let margin = 84.0
    let pitch = (size.width - 2 * margin) / (Double(bars.count) - 0.4)
    let width = pitch * 0.6
    let tallest = 560.0
    let path = CGMutablePath()

    for (index, level) in bars.enumerated() {
      let height = max(width, tallest * level)
      path.addRoundedRect(
        in: CGRect(
          x: margin + pitch * Double(index),
          y: (size.height - height) / 2,
          width: width,
          height: height,
        ),
        cornerWidth: width / 2,
        cornerHeight: width / 2,
      )
    }

    let colors = [CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1), tint] as CFArray
    guard let gradient = CGGradient(colorsSpace: nil, colors: colors, locations: [0.35, 1]) else { return }
    context.addPath(path)
    context.clip()

    context.drawLinearGradient(
      gradient,
      start: CGPoint(x: 0, y: (size.height + tallest) / 2),
      end: CGPoint(x: 0, y: (size.height - tallest) / 2),
      options: [],
    )
  }

}
