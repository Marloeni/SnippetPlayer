import SwiftUI

// MARK: - PlayerScrubber

/// Shows the progress and seeks once, when the finger lifts.
struct PlayerScrubber: View {

  // MARK: Internal

  let clipID: UUID
  let duration: TimeInterval
  let clock: PlaybackClock
  let seek: (TimeInterval) -> Void

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: !clock.isAdvancing || isScrubbing)) { context in
      ScrubberBar(
        position: target ?? clock.position(at: context.date, duration: duration),
        duration: duration,
        isScrubbing: isScrubbing,
        scrub: { position in
          if isScrubbing {
            target = position
          }
        },
        setScrubbing: setScrubbing,
        seek: finish,
      )
    }
    .onChange(of: clock) {
      if !isScrubbing {
        target = nil
      }
    }
    .onChange(of: clipID) {
      isScrubbing = false
      target = nil
    }
    .task(id: seekCount) {
      // The clock normally answers a seek at once. This covers a seek that changes nothing.
      try? await Task.sleep(for: .seconds(1))

      if !Task.isCancelled, !isScrubbing {
        target = nil
      }
    }
  }

  // MARK: Private

  /// Where the finger is, and after lifting it, where playback is about to continue.
  @State private var target: TimeInterval?
  @State private var isScrubbing = false
  @State private var seekCount = 0

  private func setScrubbing(_ isEditing: Bool) {
    if isEditing {
      target = clock.position(at: .now, duration: duration)
      isScrubbing = true
    } else if isScrubbing {
      isScrubbing = false
      finish(target ?? 0)
    }
  }

  private func finish(_ position: TimeInterval) {
    let position = min(max(0, position), duration)
    target = position
    seekCount += 1
    seek(position)
  }

}

// MARK: - ScrubberBar

private struct ScrubberBar: View {

  // MARK: Internal

  let position: TimeInterval
  let duration: TimeInterval
  let isScrubbing: Bool
  let scrub: (TimeInterval) -> Void
  let setScrubbing: (Bool) -> Void
  let seek: (TimeInterval) -> Void

  var body: some View {
    VStack(spacing: 2) {
      Slider(value: Binding { position } set: { scrub($0) }, in: 0...max(duration, 0.1)) {
        Text("Position")
      } onEditingChanged: { isEditing in
        setScrubbing(isEditing)
      }
      .sliderThumbVisibility(.hidden)
      .tint(.primary)

      HStack {
        Text(Duration.seconds(elapsed), format: .time(pattern: .minuteSecond))
        Spacer()
        Text("-\(Duration.seconds(total - elapsed).formatted(.time(pattern: .minuteSecond)))")
      }
      .font(.caption.weight(.medium))
      .monospacedDigit()
      .foregroundStyle(isScrubbing ? .primary : .secondary)
    }
    .accessibilityElement()
    .accessibilityLabel("Position")
    .accessibilityValue("\(spoken(elapsed)) of \(spoken(total))")
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: seek(position + 5)
      case .decrement: seek(position - 5)
      @unknown default: break
      }
    }
  }

  // MARK: Private

  private var elapsed: Int {
    min(Int(position), total)
  }

  private var total: Int {
    Int(duration.rounded())
  }

  private func spoken(_ seconds: Int) -> String {
    Duration.seconds(seconds).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
  }

}
