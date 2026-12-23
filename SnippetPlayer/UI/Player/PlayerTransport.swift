import SwiftUI

// MARK: - PlayerTransport

struct PlayerTransport: View {
  let isPlaying: Bool
  let isShuffled: Bool
  let repeatsOne: Bool
  let send: (AppFeature.Player) -> Void

  var body: some View {
    HStack(spacing: 0) {
      ToggleButton.shuffle(isOn: isShuffled, style: .plain) { send(.shuffleButtonTapped) }

      Spacer(minLength: 0)

      Button("Previous", systemImage: "backward.end.fill") {
        send(.previousButtonTapped)
      }
      .font(.system(size: 30))
      .buttonStyle(TransportButtonStyle())

      Spacer(minLength: 0)

      Button(isPlaying ? "Pause" : "Play", systemImage: isPlaying ? "pause.fill" : "play.fill") {
        send(.playPauseButtonTapped)
      }
      .font(.system(size: 46))
      .contentTransition(.symbolEffect(.replace.offUp))
      .buttonStyle(TransportButtonStyle())

      Spacer(minLength: 0)

      Button("Next", systemImage: "forward.end.fill") {
        send(.nextButtonTapped)
      }
      .font(.system(size: 30))
      .buttonStyle(TransportButtonStyle())

      Spacer(minLength: 0)

      ToggleButton.repeatOne(isOn: repeatsOne) { send(.repeatButtonTapped) }
    }
    .labelStyle(.iconOnly)
  }
}

// MARK: - TransportButtonStyle

/// Plain symbols that answer a touch at once with a soft circle, like in the Music app.
private struct TransportButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .frame(width: 68, height: 68)
      .background(.primary.opacity(configuration.isPressed ? 0.1 : 0), in: .circle)
      .scaleEffect(configuration.isPressed ? 0.88 : 1)
      .contentShape(.circle)
      .animation(.snappy(duration: 0.2), value: configuration.isPressed)
  }
}
