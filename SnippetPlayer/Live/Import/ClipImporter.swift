import AVFoundation
import ComposableArchitecture
import Foundation

// MARK: - ClipImporter

/// Copies and analyzes clips. All files of an import are prepared in a staging folder, which becomes
/// the clip's folder in one step at the end.
struct ClipImporter: Sendable {

  // MARK: Internal

  let folders: ClipFolders

  let slots = ImportSlots(count: 2)

  func run(_ source: ImportSource, id: UUID) -> AsyncThrowingStream<ImportUpdate, any Error> {
    AsyncThrowingStream { continuation in
      let task = Task {
        let backgroundTime = await BackgroundTime(for: "Import")

        do {
          let clip = try await makeClip(from: source, id: id) { continuation.yield(.progress($0)) }

          if case .terminated = continuation.yield(.finished(clip)) {
            // Nobody will learn about this clip anymore.
            try? FileManager.default.removeItem(at: folders.folder(for: id))
          }

          continuation.finish()
        } catch {
          continuation.finish(throwing: error)
        }

        await backgroundTime.end()
      }

      continuation.onTermination = { _ in task.cancel() }
    }
  }

  // MARK: Private

  /// The part of the progress that is reached once the file is copied.
  private static let fetchedProgress = 0.9

  @concurrent
  private func makeClip(
    from source: ImportSource,
    id: UUID,
    progress: @escaping @Sendable (Double) -> Void,
  ) async throws -> Clip {
    try await slots.take()
    let folder = folders.stagingFolder(for: id)

    do {
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let media = try await fetch(source, into: folder, progress: progress)
      progress(Self.fetchedProgress)
      let clip = try await analyze(media, id: id)
      try publish(folder, id: id)
      await slots.release()
      return clip
    } catch {
      try? FileManager.default.removeItem(at: folder)
      await slots.release()
      try Task.checkCancellation()
      throw ImportFailure(error, fallback: .unknown)
    }
  }

  private func fetch(
    _ source: ImportSource,
    into folder: URL,
    progress: @escaping @Sendable (Double) -> Void,
  ) async throws -> URL {
    let reported = LockIsolated(0.0)
    do {
      return try await SourceFetcher().fetch(source, into: folder) { fraction in
        let isWorthShowing = reported.withValue { reported in
          guard fraction >= reported + 0.01 else { return false }
          reported = fraction
          return true
        }

        if isWorthShowing {
          progress(min(fraction, 1) * Self.fetchedProgress)
        }
      }
    } catch {
      throw ImportFailure(error, fallback: .unavailable)
    }
  }

  private func analyze(_ media: URL, id: UUID) async throws -> Clip {
    let folder = media.deletingLastPathComponent()
    let inspection: MediaInspection
    let sound: URL
    let measurement: SoundMeasurement

    do {
      inspection = try await MediaInspection(media)
      sound = try await inspection.playableSound(in: folder)
      measurement = try SoundMeasurement(reading: sound)
    } catch {
      throw ImportFailure(error, fallback: .unsupportedFormat)
    }

    guard let loudness = measurement.loudness else { throw ImportFailure.noSound }
    let picture = try await inspection.picture(levels: measurement.levels)
    try ClipImage.write(picture, to: folder.appending(path: ClipFiles.pictureFilename))

    return Clip(
      id: id,
      kind: inspection.kind,
      mediaFilename: media.lastPathComponent,
      soundFilename: sound == media ? nil : sound.lastPathComponent,
      duration: measurement.duration,
      loudness: loudness,
    )
  }

  private func publish(_ folder: URL, id: UUID) throws {
    let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    for file in files {
      // A copy can inherit stricter protection, which would stop playback while the phone is locked.
      try FileManager.default.setAttributes(
        [.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
        ofItemAtPath: file.path,
      )
    }

    try FileManager.default.createDirectory(at: folders.clips, withIntermediateDirectories: true)
    try Task.checkCancellation()
    try FileManager.default.moveItem(at: folder, to: folders.folder(for: id))
  }

}
