import AVFoundation

// MARK: - AudioSessionEvent

enum AudioSessionEvent: Equatable, Sendable {
  case interruptionBegan
  case interruptionEnded(shouldResume: Bool)
  case outputDisconnected
  case configurationChanged(ObjectIdentifier?)
  case mediaServicesReset
}

// MARK: - AudioSessionObserver

/// Turns the system's audio notifications into ``AudioSessionEvent`` values.
struct AudioSessionObserver {

  // MARK: Lifecycle

  init(handler: @escaping @Sendable (AudioSessionEvent) -> Void) {
    let center = NotificationCenter.default
    let session = AVAudioSession.sharedInstance()

    messageTokens = [
      center.addObserver(of: session, for: .didBecomeInactive) { message in
        if case .systemInterruption = message.deactivationResult {
          handler(.interruptionBegan)
        }
      },
      center.addObserver(of: session, for: .resumptionRecommendation) { message in
        handler(.interruptionEnded(shouldResume: message.recommendation == .shouldResume))
      },
    ]

    center.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: nil) { notification in
      let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
      if reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
        handler(.outputDisconnected)
      }
    }

    center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: nil) { notification in
      handler(.configurationChanged((notification.object as? AVAudioEngine).map(ObjectIdentifier.init)))
    }

    center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { _ in
      handler(.mediaServicesReset)
    }
  }

  // MARK: Private

  /// Observation ends when these are released.
  private let messageTokens: [NotificationCenter.ObservationToken]

}
