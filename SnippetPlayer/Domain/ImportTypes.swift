import Foundation
import PhotosUI
import SwiftUI

// MARK: - ImportSource

enum ImportSource: Equatable, Sendable {
  case photos(PhotosPickerItem)
  case file(URL)
}

// MARK: - ImportUpdate

enum ImportUpdate: Equatable, Sendable {
  case progress(Double?)
  case finished(Clip)
}

// MARK: - ImportFailure

enum ImportFailure: Error, CaseIterable, Equatable, Hashable, Sendable {
  case noSound
  case unsupportedFormat

  /// The file could not be fetched, for example from iCloud without a connection.
  case unavailable
  case notEnoughSpace
  case unknown
}

// MARK: - ImportSummary

/// Shown once after a group of imports in which some failed.
struct ImportSummary: Equatable, Sendable {
  var total: Int
  var failures: [ImportFailure]
}
