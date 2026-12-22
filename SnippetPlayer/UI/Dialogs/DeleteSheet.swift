import SwiftUI

// MARK: - DeleteSheet

/// Asks before deleting. A sheet instead of an alert, because it shows which snippet is meant.
struct DeleteSheet: View {

  // MARK: Internal

  let clip: Clip
  let confirm: () -> Void
  let cancel: () -> Void

  var body: some View {
    ScrollView {
      VStack(spacing: 24) {
        ClipPicture(id: clip.id)
          .frame(width: 108, height: 144)
          .clipShape(.rect(cornerRadius: 16, style: .continuous))
          .accessibilityHidden(true)

        VStack(spacing: 8) {
          Text(title)
            .font(.title3.weight(.semibold))
            .lineLimit(3)
            .accessibilityAddTraits(.isHeader)

          Text("This removes it from this app for good. Your original in Photos or Files is not touched.")
            .font(.subheadline)
            .foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)

        VStack(spacing: 12) {
          Button(role: .destructive, action: confirm) {
            Text("Delete Snippet")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.glassProminent)
          .tint(.red)

          Button(role: .cancel, action: cancel) {
            Text("Cancel")
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.glass)
        }
        .fontWeight(.semibold)
        .controlSize(.large)
      }
      .padding(.horizontal, 24)
      .padding(.top, 32)
      .padding(.bottom, 16)
      .onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
    }
    .scrollBounceBehavior(.basedOnSize)
    .presentationDetents([.height(height)])
  }

  // MARK: Private

  @State private var height: CGFloat = 400

  private var title: String {
    clip.name.map { "Delete “\($0)”?" } ?? "Delete Snippet?"
  }

}
