import ComposableArchitecture
import CoreTransferable
import Foundation
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

// MARK: - SourceFetcher

/// Copies the picked original into a folder of the app.
struct SourceFetcher: Sendable {

  // MARK: Internal

  /// - Returns: The copy, named `media` with the extension of the original.
  @concurrent
  func fetch(
    _ source: ImportSource,
    into folder: URL,
    progress: @escaping @Sendable (Double) -> Void,
  ) async throws -> URL {
    switch source {
    case .file(let url):
      return try await copyFile(url, into: folder)
    case .photos(let item):
      let file = try await loadMovie(item, progress: progress)
      defer { try? FileManager.default.removeItem(at: file) }
      let copy = Self.destination(for: file, in: folder)
      try FileManager.default.moveItem(at: file, to: copy)
      return copy
    }
  }

  // MARK: Private

  private static func destination(for original: URL, in folder: URL) -> URL {
    let type = try? original.resourceValues(forKeys: [.contentTypeKey]).contentType
    let pathExtension = original.pathExtension.isEmpty
      ? type?.preferredFilenameExtension ?? "mov"
      : original.pathExtension.lowercased()

    return folder.appending(path: "media.\(pathExtension)")
  }

  private static func cancel(
    _ loading: LockIsolated<Progress?>,
    _ pending: LockIsolated<CheckedContinuation<URL, any Error>?>,
  ) {
    loading.value?.cancel()

    let continuation = pending.withValue { pending in
      defer { pending = nil }
      return pending
    }

    continuation?.resume(throwing: CancellationError())
  }

  /// Coordination downloads files that are only in iCloud. It blocks, so it gets its own thread.
  private func copyFile(_ url: URL, into folder: URL) async throws -> URL {
    // Used on one thread only, except for `cancel()`, which is allowed on any.
    nonisolated(unsafe) let coordinator = NSFileCoordinator()
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
          let isScoped = url.startAccessingSecurityScopedResource()
          defer {
            if isScoped {
              url.stopAccessingSecurityScopedResource()
            }
          }

          var coordinationError: NSError?
          var result: Result<URL, any Error>?
          coordinator.coordinate(readingItemAt: url, error: &coordinationError) { readableURL in
            result = Result {
              let copy = Self.destination(for: readableURL, in: folder)
              try FileManager.default.copyItem(at: readableURL, to: copy)
              return copy
            }
          }

          continuation.resume(
            with: result ?? .failure(coordinationError ?? ImportFailure.unavailable)
          )
        }
      }
    } onCancel: {
      coordinator.cancel()
    }
  }

  private func loadMovie(
    _ item: PhotosPickerItem,
    progress report: @escaping @Sendable (Double) -> Void,
  ) async throws -> URL {
    let pending = LockIsolated<CheckedContinuation<URL, any Error>?>(nil)
    let loading = LockIsolated<Progress?>(nil)
    let observation = LockIsolated<NSKeyValueObservation?>(nil)
    defer { observation.value?.invalidate() }

    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        pending.setValue(continuation)

        let progress = item.loadTransferable(type: PickedMovie.self) { result in
          let continuation = pending.withValue { pending in
            defer { pending = nil }
            return pending
          }

          if let continuation {
            continuation.resume(with: result.flatMap { movie in
              movie.map { .success($0.file) } ?? .failure(ImportFailure.unsupportedFormat)
            })
          } else if case .success(let movie?) = result {
            // The import was cancelled while the last bytes arrived.
            try? FileManager.default.removeItem(at: movie.file)
          }
        }

        loading.setValue(progress)

        observation.setValue(progress.observe(\.fractionCompleted) { progress, _ in
          report(progress.fractionCompleted)
        })

        if Task.isCancelled {
          Self.cancel(loading, pending)
        }
      }
    } onCancel: {
      Self.cancel(loading, pending)
    }
  }

}

// MARK: - PickedMovie

/// The picker deletes its file when the closure returns, so the copy has to happen inside it.
private struct PickedMovie: Transferable {
  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .movie) { received in
      let folder = ClipFolders.live.staging
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)

      let copy = folder
        .appending(path: UUID().uuidString)
        .appendingPathExtension(received.file.pathExtension)

      try FileManager.default.copyItem(at: received.file, to: copy)
      return PickedMovie(file: copy)
    }
  }

  let file: URL
}
