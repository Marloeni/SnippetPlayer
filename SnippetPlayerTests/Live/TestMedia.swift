import AVFoundation
import CoreGraphics
import CoreVideo
import Foundation

@testable import SnippetPlayer

// MARK: - TemporaryFolder

/// A folder that is removed together with the test that owns it.
final class TemporaryFolder: Sendable {

  // MARK: Lifecycle

  init() throws {
    url = .temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
  }

  deinit {
    try? FileManager.default.removeItem(at: url)
  }

  // MARK: Internal

  let url: URL

  var folders: ClipFolders {
    ClipFolders(root: url.appending(path: "Root", directoryHint: .isDirectory))
  }

  func names(in folder: URL) -> [String] {
    (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
  }

}

// MARK: - TestMedia

/// Writes small media files, so none have to be committed.
enum TestMedia {

  // MARK: Internal

  struct Part {
    var seconds: Double
    var decibels: Double
    var frequency = 997.0
  }

  struct Frame {
    var seconds: Double
    var paint: @Sendable (CGContext, CGSize) -> Void
  }

  static let sampleRate = 48000.0

  static let black = { @Sendable (context: CGContext, size: CGSize) in
    context.setFillColor(gray: 0, alpha: 1)
    context.fill(CGRect(origin: .zero, size: size))
  }

  /// Red on top, blue at the bottom.
  static let redOverBlue = { @Sendable (context: CGContext, size: CGSize) in
    context.setFillColor(red: 0, green: 0, blue: 1, alpha: 1)
    context.fill(CGRect(origin: .zero, size: size))
    context.setFillColor(red: 1, green: 0, blue: 0, alpha: 1)
    context.fill(CGRect(x: 0, y: size.height / 2, width: size.width, height: size.height / 2))
  }

  /// The level is the peak of the sine, as in the EBU's test signals.
  static func samples(_ parts: [Part], sampleRate: Double = sampleRate) -> [Float] {
    parts.flatMap { part in
      let amplitude = part.decibels.isFinite ? pow(10, part.decibels / 20) : 0
      return (0..<Int(part.seconds * sampleRate)).map { frame in
        Float(amplitude * sin(2 * .pi * part.frequency * Double(frame) / sampleRate))
      }
    }
  }

  static func writeSound(
    _ parts: [Part],
    to url: URL,
    sampleRate: Double = sampleRate,
    channelCount: Int = 2,
    format: AudioFormatID = kAudioFormatLinearPCM,
  ) throws {
    let file = try AVAudioFile(forWriting: url, settings: [
      AVFormatIDKey: format,
      AVSampleRateKey: sampleRate,
      AVNumberOfChannelsKey: channelCount,
    ])

    defer { file.close() }
    let samples = samples(parts, sampleRate: sampleRate)
    guard
      let buffer = AVAudioPCMBuffer(
        pcmFormat: file.processingFormat,
        frameCapacity: AVAudioFrameCount(samples.count),
      ),
      let channels = buffer.floatChannelData
    else { throw CocoaError(.fileWriteUnknown) }

    buffer.frameLength = AVAudioFrameCount(samples.count)

    for channel in 0..<channelCount {
      channels[channel].update(from: samples, count: samples.count)
    }

    try file.write(from: buffer)
  }

  /// Writes the given sound and pictures into one movie.
  /// - Parameter soundStart: Where in the movie the sound begins.
  static func writeMovie(
    _ frames: [Frame],
    sound: URL?,
    to url: URL,
    size: CGSize = CGSize(width: 64, height: 128),
    transform: CGAffineTransform = .identity,
    soundStart: Double = 0,
  ) async throws {
    let picture = url.deletingLastPathComponent().appending(path: "\(UUID().uuidString).mov")
    defer { try? FileManager.default.removeItem(at: picture) }
    try await writePicture(frames, to: picture, size: size)

    let movie = AVMutableMovie()
    try await insert(.video, of: picture, into: movie, at: 0, transform: transform)

    if let sound {
      try await insert(.audio, of: sound, into: movie, at: soundStart, transform: .identity)
    }

    guard
      let export = AVAssetExportSession(asset: movie, presetName: AVAssetExportPresetPassthrough)
    else { throw CocoaError(.fileWriteUnknown) }

    try await export.export(to: url, as: url.pathExtension == "mp4" ? .mp4 : .mov)
  }

  static func image(_ paint: (CGContext, CGSize) -> Void, size: CGSize) -> CGImage? {
    let context = CGContext(
      data: nil,
      width: Int(size.width),
      height: Int(size.height),
      bitsPerComponent: 8,
      bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
    )

    guard let context else { return nil }
    paint(context, size)
    return context.makeImage()
  }

  // MARK: Private

  private static func insert(
    _ type: AVMediaType,
    of url: URL,
    into movie: AVMutableMovie,
    at start: Double,
    transform: CGAffineTransform,
  ) async throws {
    let asset = AVURLAsset(url: url)
    let tracks = try await asset.load(.tracks).filter { $0.mediaType == type }
    guard
      let source = tracks.first,
      let track = movie.addMutableTrack(withMediaType: type, copySettingsFrom: source)
    else { throw CocoaError(.fileReadCorruptFile) }

    let range = try await source.load(.timeRange)
    try track.insertTimeRange(
      range,
      of: source,
      at: CMTime(seconds: start, preferredTimescale: 600),
      copySampleData: false,
    )

    track.preferredTransform = transform
  }

  private static func writePicture(_ frames: [Frame], to url: URL, size: CGSize) async throws {
    let writer = try AVAssetWriter(outputURL: url, fileType: .mov)

    let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
      AVVideoCodecKey: AVVideoCodecType.h264,
      AVVideoWidthKey: size.width,
      AVVideoHeightKey: size.height,
    ])

    let receiver = writer.inputPixelBufferReceiver(for: input, pixelBufferAttributes: nil)
    try writer.start()
    writer.startSession(atSourceTime: .zero)

    let rate = 10.0
    var index = 0
    for frame in frames {
      for _ in 0..<Int(frame.seconds * rate) {
        let buffer = try draw(frame, size: size)
        try await receiver.append(
          CVReadOnlyPixelBuffer(unsafeBuffer: buffer),
          with: CMTime(value: CMTimeValue(index), timescale: CMTimeScale(rate)),
        )

        index += 1
      }
    }

    receiver.finish()
    await writer.finishWriting()
  }

  private static func draw(_ frame: Frame, size: CGSize) throws -> sending CVPixelBuffer {
    var buffer: CVPixelBuffer?
    let attributes = [kCVPixelBufferIOSurfacePropertiesKey: [:] as CFDictionary] as CFDictionary
    CVPixelBufferCreate(nil, Int(size.width), Int(size.height), kCVPixelFormatType_32BGRA, attributes, &buffer)
    guard let buffer else { throw CocoaError(.fileWriteUnknown) }
    CVPixelBufferLockBaseAddress(buffer, [])
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }

    guard
      let context = CGContext(
        data: CVPixelBufferGetBaseAddress(buffer),
        width: Int(size.width),
        height: Int(size.height),
        bitsPerComponent: 8,
        bytesPerRow: CVPixelBufferGetBytesPerRow(buffer),
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
          | CGBitmapInfo.byteOrder32Little.rawValue,
      )
    else { throw CocoaError(.fileWriteUnknown) }

    frame.paint(context, size)
    return buffer
  }

}

// MARK: - PixelColor

/// The color at a position from 0 to 1, starting at the top left.
struct PixelColor {

  // MARK: Lifecycle

  init?(of image: CGImage, x: Double, y: Double) {
    var pixel = [UInt8](repeating: 0, count: 4)
    let isDrawn = pixel.withUnsafeMutableBytes { bytes in
      guard
        let context = CGContext(
          data: bytes.baseAddress,
          width: 1,
          height: 1,
          bitsPerComponent: 8,
          bytesPerRow: 4,
          space: CGColorSpaceCreateDeviceRGB(),
          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue,
        )
      else { return false }

      let width = Double(image.width)
      let height = Double(image.height)
      context.draw(image, in: CGRect(x: -x * width, y: -(1 - y) * height, width: width, height: height))
      return true
    }

    guard isDrawn else { return nil }
    red = Double(pixel[0]) / 255
    green = Double(pixel[1]) / 255
    blue = Double(pixel[2]) / 255
  }

  // MARK: Internal

  let red: Double
  let green: Double
  let blue: Double

}
