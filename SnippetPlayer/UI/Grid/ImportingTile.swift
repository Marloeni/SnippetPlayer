import SwiftUI

// MARK: - ImportingTile

/// Holds a clip's place while it is copied or fetched from iCloud.
struct ImportingTile: View {

  let progress: Double?

  var body: some View {
    RoundedRectangle(cornerRadius: TilePicture.cornerRadius)
      .fill(.fill.tertiary)
      .aspectRatio(3 / 4, contentMode: .fit)
      .overlay {
        if let progress {
          ProgressRing(progress: progress)
            .frame(width: 44, height: 44)
        } else {
          ProgressView()
            .controlSize(.large)
        }
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel("Adding snippet")
      .accessibilityValue(progress.map { $0.formatted(.percent.precision(.fractionLength(0))) } ?? "")
      .accessibilityAddTraits(.updatesFrequently)
  }

}

// MARK: - ProgressRing

/// iOS draws the circular progress style as a spinner even when the progress is known.
private struct ProgressRing: View {
  let progress: Double

  var body: some View {
    Circle()
      .stroke(.fill, lineWidth: 4)
      .overlay {
        Circle()
          .trim(from: 0, to: max(0.02, min(1, progress)))
          .stroke(.secondary, style: StrokeStyle(lineWidth: 4, lineCap: .round))
          .rotationEffect(.degrees(-90))
      }
      .padding(2)
      .animation(.linear(duration: 0.2), value: progress)
  }
}

#Preview {
  HStack(spacing: 12) {
    ImportingTile(progress: nil)
    ImportingTile(progress: 0.4)
  }
  .padding()
}
