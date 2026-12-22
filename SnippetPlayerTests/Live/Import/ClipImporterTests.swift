import AVFoundation
import Foundation
import Testing

@testable import SnippetPlayer

struct ClipImporterTests {

  // MARK: Lifecycle

  init() throws {
    temporary = try TemporaryFolder()
    importer = ClipImporter(folders: temporary.folders)
  }

  // MARK: Internal

  @Test
  func `an audio file becomes a clip with its own copy`() async throws {
    let source = try sound([.init(seconds: 2, decibels: -23)])
    let id = UUID()
    let clip = try await importClip(source, id: id)
    try FileManager.default.removeItem(at: source)

    #expect(clip.id == id)
    #expect(clip.kind == .audio)
    #expect(clip.mediaFilename == "media.wav")
    #expect(clip.soundFilename == nil)
    #expect(clip.name == nil)
    #expect(!clip.isFavorite)
    #expect(abs(clip.duration - 2) < 0.01)
    #expect(abs(clip.loudness + 23) < 0.1)
    #expect(Set(temporary.names(in: folder(clip))) == ["media.wav", "picture.jpg"])
    #expect(temporary.names(in: temporary.folders.staging).isEmpty)
  }

  @Test
  func `a quiet clip measures lower than a loud one`() async throws {
    let quiet = try await importClip(sound([.init(seconds: 1, decibels: -40)]))
    let loud = try await importClip(sound([.init(seconds: 1, decibels: -6)]))
    #expect(abs(loud.loudness - quiet.loudness - 34) < 0.2)
  }

  @Test
  func `a video becomes a clip with a still frame`() async throws {
    let sound = try sound([.init(seconds: 2, decibels: -20)], format: kAudioFormatMPEG4AAC)
    let clip = try await importClip(movie(sound: sound, pathExtension: "mp4"))
    let picture = try picture(of: clip)
    #expect(clip.kind == .video)
    #expect(clip.mediaFilename == "media.mp4")
    #expect(clip.soundFilename == nil)
    #expect(abs(clip.duration - 2) < 0.1)
    #expect(picture.height > picture.width)
  }

  /// The audio engine can't open QuickTime movies on iOS, so they need a separate sound file.
  @Test
  func `the sound of a QuickTime movie can be played`() async throws {
    let sound = try sound([.init(seconds: 2, decibels: -23)], format: kAudioFormatMPEG4AAC)
    let clip = try await importClip(movie(sound: sound))
    let file = try AVAudioFile(
      forReading: folder(clip).appending(path: clip.soundFilename ?? clip.mediaFilename)
    )

    #expect(clip.mediaFilename == "media.mov")
    #expect(abs(clip.duration - 2) < 0.02)
    #expect(abs(clip.loudness + 23) < 0.2)
    #expect(abs(Double(file.length) / file.processingFormat.sampleRate - clip.duration) < 0.001)
  }

  @Test
  func `the still frame skips a black start`() async throws {
    let source = try await movie(
      [.init(seconds: 1.5, paint: TestMedia.black), .init(seconds: 2.5, paint: TestMedia.redOverBlue)],
      sound: sound([.init(seconds: 4, decibels: -20)]),
    )

    let picture = try await picture(of: importClip(source))
    let top = try #require(PixelColor(of: picture, x: 0.5, y: 0.2))
    #expect(top.red > 0.7)
  }

  @Test
  func `a black video still gets a picture`() async throws {
    let source = try await movie(
      [.init(seconds: 2, paint: TestMedia.black)],
      sound: sound([.init(seconds: 2, decibels: -20)]),
    )

    let clip = try await importClip(source)
    #expect(try picture(of: clip).width > 0)
  }

  @Test
  func `a rotated video gets an upright picture`() async throws {
    // Stored lying on its side, as iPhones record portrait video.
    let source = try await movie(
      sound: sound([.init(seconds: 2, decibels: -20)]),
      size: CGSize(width: 128, height: 64),
      transform: CGAffineTransform(a: 0, b: 1, c: -1, d: 0, tx: 64, ty: 0),
    )

    let picture = try await picture(of: importClip(source))
    #expect(picture.height == picture.width * 2)
    let right = try #require(PixelColor(of: picture, x: 0.8, y: 0.5))
    let left = try #require(PixelColor(of: picture, x: 0.2, y: 0.5))
    #expect(right.red > 0.7)
    #expect(left.blue > 0.7)
  }

  @Test
  func `sound that starts later stays in sync with the video`() async throws {
    let source = try await movie(
      [.init(seconds: 3, paint: TestMedia.redOverBlue)],
      sound: sound([.init(seconds: 2, decibels: -20)]),
      soundStart: 1,
    )

    let clip = try await importClip(source)
    #expect(clip.soundFilename == "sound.m4a")
    #expect(abs(clip.duration - 3) < 0.1)

    let file = try AVAudioFile(forReading: folder(clip).appending(path: "sound.m4a"))
    let buffer = try #require(AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 144_000))
    try file.read(into: buffer)
    let samples = try #require(buffer.floatChannelData)[0]
    #expect((0..<47500).allSatisfy { abs(samples[$0]) < 0.01 })
    #expect((48000..<48500).contains { abs(samples[$0]) > 0.09 })
  }

  @Test
  func `embedded artwork is used`() async throws {
    let plain = try sound([.init(seconds: 1, decibels: -20)], format: kAudioFormatMPEG4AAC)
    let source = temporary.url.appending(path: "artwork.m4a")
    let cover = try #require(TestMedia.image(TestMedia.redOverBlue, size: CGSize(width: 300, height: 300)))
    let coverFile = temporary.url.appending(path: "cover.jpg")
    try ClipImage.write(cover, to: coverFile)

    let item = AVMutableMetadataItem()
    item.identifier = .commonIdentifierArtwork
    item.dataType = kCMMetadataBaseDataType_JPEG as String
    item.value = try Data(contentsOf: coverFile) as NSData

    let export = try #require(AVAssetExportSession(
      asset: AVURLAsset(url: plain),
      presetName: AVAssetExportPresetPassthrough,
    ))

    export.metadata = [item]
    try await export.export(to: source, as: .m4a)

    let clip = try await importClip(source)
    let picture = try picture(of: clip)
    #expect(clip.kind == .audio)
    #expect(picture.width == picture.height)
    #expect(try #require(PixelColor(of: picture, x: 0.5, y: 0.2)).red > 0.7)
  }

  @Test
  func `a video without sound fails`() async throws {
    let source = try await movie(sound: nil)
    await expectFailure(.noSound, for: source)
  }

  @Test
  func `silence fails as no sound`() async throws {
    let silence = try sound([.init(seconds: 1, decibels: -.infinity)])
    await expectFailure(.noSound, for: silence)
    try await expectFailure(.noSound, for: movie(sound: silence))
  }

  @Test
  func `unreadable data fails as unsupported`() async throws {
    let source = temporary.url.appending(path: "broken.mp4")
    try Data("not a video".utf8).write(to: source)
    await expectFailure(.unsupportedFormat, for: source)
  }

  @Test(arguments: [Float.nan, .infinity])
  func `a damaged sound file with impossible values fails as unsupported`(value: Float) async throws {
    let source = temporary.url.appending(path: "damaged.wav")
    try {
      let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1))
      let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48000))
      buffer.frameLength = 48000
      let samples = try #require(buffer.floatChannelData)[0]
      for index in 0..<48000 {
        samples[index] = index == 20000 ? value : 0.2 * sin(Float(index) / 10)
      }

      try AVAudioFile(forWriting: source, settings: format.settings).write(from: buffer)
    }()

    await #expect(throws: ImportFailure.unsupportedFormat) { try await importClip(source) }
    #expect(temporary.names(in: temporary.folders.staging).isEmpty)
  }

  @Test
  func `a missing file fails as unavailable`() async {
    await expectFailure(.unavailable, for: temporary.url.appending(path: "missing.mp4"))
  }

  @Test
  func `the same source twice gives two independent clips`() async throws {
    let source = try sound([.init(seconds: 1, decibels: -20)])
    let first = try await importClip(source)
    let second = try await importClip(source)
    #expect(first.id != second.id)

    try FileManager.default.removeItem(at: folder(first))
    #expect(Set(temporary.names(in: folder(second))) == ["media.wav", "picture.jpg"])
  }

  @Test
  func `a cancelled import leaves no files`() async throws {
    let source = try sound([.init(seconds: 60, decibels: -20)])
    let (started, continuation) = AsyncStream<Void>.makeStream()
    let importer = importer
    let task = Task {
      for try await _ in importer.run(.file(source), id: UUID()) {
        // The file is copied and the analysis runs.
        continuation.yield()
      }
    }

    for await _ in started {
      break
    }

    task.cancel()
    _ = await task.result

    // The slot is only free again after the files were removed, so this waits for that.
    let slots = importer.slots
    try await slots.take()
    try await slots.take()
    #expect(temporary.names(in: temporary.folders.staging).isEmpty)
    #expect(temporary.names(in: temporary.folders.clips).isEmpty)
  }

  @Test
  func `many imports at once all finish`() async throws {
    let source = try sound([.init(seconds: 1, decibels: -20)])
    let importer = importer
    let count = try await withThrowingTaskGroup(of: Clip.self) { group in
      for _ in 0..<6 {
        group.addTask { try await Self.lastClip(of: importer.run(.file(source), id: UUID())) }
      }

      return try await group.reduce(into: 0) { count, _ in count += 1 }
    }

    #expect(count == 6)
    #expect(temporary.names(in: temporary.folders.clips).count == 6)
  }

  @Test
  func `a full disk is recognized inside other errors`() {
    let full = CocoaError(.fileWriteOutOfSpace)
    let wrapped = NSError(domain: "Picker", code: 1, userInfo: [NSUnderlyingErrorKey: full])
    #expect(ImportFailure(wrapped, fallback: .unavailable) == .notEnoughSpace)
    #expect(ImportFailure(NSError(domain: "Picker", code: 1), fallback: .unavailable) == .unavailable)
  }

  // MARK: Private

  private let temporary: TemporaryFolder
  private let importer: ClipImporter

  private static func lastClip(
    of updates: AsyncThrowingStream<ImportUpdate, any Error>
  ) async throws -> Clip {
    var clip: Clip?
    for try await case .finished(let finished) in updates {
      clip = finished
    }
    return try #require(clip)
  }

  private func importClip(_ source: URL, id: UUID = UUID()) async throws -> Clip {
    try await Self.lastClip(of: importer.run(.file(source), id: id))
  }

  private func expectFailure(_ failure: ImportFailure, for source: URL) async {
    await #expect(throws: failure) {
      try await importClip(source)
    }

    #expect(temporary.names(in: temporary.folders.staging).isEmpty)
    #expect(temporary.names(in: temporary.folders.clips).isEmpty)
  }

  private func folder(_ clip: Clip) -> URL {
    temporary.folders.folder(for: clip.id)
  }

  private func picture(of clip: Clip) throws -> CGImage {
    let data = try Data(contentsOf: folder(clip).appending(path: ClipFiles.pictureFilename))
    return try #require(ClipImage.decode(data))
  }

  private func sound(
    _ parts: [TestMedia.Part],
    format: AudioFormatID = kAudioFormatLinearPCM,
  ) throws -> URL {
    let pathExtension = format == kAudioFormatLinearPCM ? "wav" : "m4a"
    let url = temporary.url.appending(path: "\(UUID().uuidString).\(pathExtension)")
    try TestMedia.writeSound(parts, to: url, format: format)
    return url
  }

  private func movie(
    _ frames: [TestMedia.Frame] = [.init(seconds: 2, paint: TestMedia.redOverBlue)],
    sound: URL?,
    size: CGSize = CGSize(width: 64, height: 128),
    transform: CGAffineTransform = .identity,
    soundStart: Double = 0,
    pathExtension: String = "mov",
  ) async throws -> URL {
    let url = temporary.url.appending(path: "\(UUID().uuidString).\(pathExtension)")
    try await TestMedia.writeMovie(
      frames,
      sound: sound,
      to: url,
      size: size,
      transform: transform,
      soundStart: soundStart,
    )

    return url
  }

}
