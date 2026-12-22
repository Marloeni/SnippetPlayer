import AVFoundation
import CoreGraphics

/// Finds out what is in a media file and which parts of it the app can use.
struct MediaInspection: Sendable {

  // MARK: Lifecycle

  init(_ url: URL) async throws {
    asset = AVURLAsset(url: url, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    let (tracks, isProtected) = try await asset.load(.tracks, .hasProtectedContent)
    let audioTracks = tracks.filter { $0.mediaType == .audio }
    let videoTrack = tracks.first { $0.mediaType == .video }
    guard !isProtected, !audioTracks.isEmpty || videoTrack != nil else {
      throw ImportFailure.unsupportedFormat
    }

    // Recordings can have several versions of the same sound, of which one is enabled.
    var enabledTrack: AVAssetTrack?
    for track in audioTracks where enabledTrack == nil {
      if try await track.load(.isEnabled) {
        enabledTrack = track
      }
    }

    guard let audioTrack = enabledTrack ?? audioTracks.first else { throw ImportFailure.noSound }

    audioTrackID = audioTrack.trackID
    hasOneAudioTrack = audioTracks.count == 1
    audioRange = try await audioTrack.load(.timeRange)
    videoDuration = try await videoTrack?.load(.timeRange).end.seconds
  }

  // MARK: Internal

  var kind: Clip.Kind {
    videoDuration == nil ? .audio : .video
  }

  /// - Returns: The media itself if the audio engine can read it, otherwise a new file.
  func playableSound(in folder: URL) async throws -> URL {
    if isSoundPlayable {
      return asset.url
    }

    let sound = folder.appending(path: "sound.m4a")
    try await SoundExtractor.extract(audioTrackID, of: asset, to: sound)
    return sound
  }

  func picture(levels: [Double]) async throws -> CGImage {
    if let videoDuration {
      return try await StillFrame.image(of: asset, duration: videoDuration)
    }

    if let embedded = await embeddedPicture() {
      return embedded
    }

    guard let artwork = Artwork(levels: levels).image() else { throw ImportFailure.unknown }
    return artwork
  }

  // MARK: Private

  private let asset: AVURLAsset
  private let audioTrackID: CMPersistentTrackID
  private let hasOneAudioTrack: Bool
  private let audioRange: CMTimeRange

  /// `nil` for audio files.
  private let videoDuration: TimeInterval?

  private var isSoundPlayable: Bool {
    guard
      hasOneAudioTrack,
      let file = try? AVAudioFile(forReading: asset.url),
      file.length > 0,
      file.processingFormat.channelCount <= 2,
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 4096),
      (try? file.read(into: buffer)) != nil
    else { return false }

    guard kind == .video else { return true }

    // An audio file knows nothing about the movie's timeline, so both have to match.
    let duration = Double(file.length) / file.processingFormat.sampleRate
    return audioRange.start.seconds < 0.03 && abs(duration - audioRange.duration.seconds) < 0.1
  }

  private func embeddedPicture() async -> CGImage? {
    guard let metadata = try? await asset.load(.metadata) else { return nil }

    let items = AVMetadataItem.metadataItems(
      from: metadata,
      filteredByIdentifier: .commonIdentifierArtwork,
    )

    for item in items {
      if let data = try? await item.load(.dataValue), let image = ClipImage.decode(data) {
        return image
      }
    }

    return nil
  }

}
