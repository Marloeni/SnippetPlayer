import AVFoundation
import Testing
import UIKit
@testable import SnippetPlayer

@MainActor
struct VideoSurfaceTests {

  // MARK: Internal

  @Test
  func `Video keeps the real time in a window whose clock is behind`() throws {
    let window = CALayer()
    window.timeOffset = -0.2
    let surface = VideoSurfaceView(clipID: UUID())
    window.addSublayer(surface.layer)
    let player = AVPlayer()

    surface.connect(to: player)
    #expect(try abs(delay(of: surface)) < 0.005)

    window.timeOffset = -0.5
    surface.setNeedsLayout()
    surface.layoutIfNeeded()
    #expect(try abs(delay(of: surface)) < 0.005)

    surface.disconnect()
  }

  // MARK: Private

  private func delay(of surface: VideoSurfaceView) throws -> TimeInterval {
    let video = try #require(surface.layer.sublayers?.first { $0 is AVPlayerLayer })
    let now = CACurrentMediaTime()
    return video.convertTime(now, from: nil) - now
  }

}
