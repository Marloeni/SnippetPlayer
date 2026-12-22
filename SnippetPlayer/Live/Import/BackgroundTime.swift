import UIKit

/// Keeps the app running for a while if the user leaves it, so that picked clips still arrive.
@MainActor
final class BackgroundTime {

  // MARK: Lifecycle

  init(for name: String) {
    identifier = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
      // The system ends the app if the time runs out and nobody gives it back.
      self?.end()
    }
  }

  // MARK: Internal

  func end() {
    guard identifier != .invalid else { return }
    UIApplication.shared.endBackgroundTask(identifier)
    identifier = .invalid
  }

  // MARK: Private

  private var identifier = UIBackgroundTaskIdentifier.invalid

}
