import Foundation

extension ImportFailure {

  // MARK: Lifecycle

  /// Finds the reason users can act on. Pickers and file coordination wrap the original error.
  init(_ error: any Error, fallback: ImportFailure) {
    if let failure = error as? ImportFailure {
      self = failure
    } else if Self.chain(from: error as NSError).contains(where: Self.isOutOfSpace) {
      self = .notEnoughSpace
    } else {
      self = fallback
    }
  }

  // MARK: Private

  private static func chain(from error: NSError) -> [NSError] {
    [error] + error.underlyingErrors.flatMap { chain(from: $0 as NSError) }
  }

  private static func isOutOfSpace(_ error: NSError) -> Bool {
    switch (error.domain, error.code) {
    case (NSCocoaErrorDomain, CocoaError.fileWriteOutOfSpace.rawValue),
         (NSPOSIXErrorDomain, Int(ENOSPC)),
         (NSOSStatusErrorDomain, Int(ENOSPC)):
      true
    default:
      false
    }
  }

}
