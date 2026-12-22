import SwiftUI

// MARK: - EmptyLibraryView

struct EmptyLibraryView: View {
  @Binding var picker: ClipPicker?

  var body: some View {
    ScrollView {
      VStack(spacing: 32) {
        VStack(spacing: 16) {
          Image(systemName: "music.note.square.stack")
            .font(.system(size: 56))
            .foregroundStyle(.secondary)
            .accessibilityHidden(true)

          Text("Add song snippets from your videos and listen to them anytime, even with your phone locked.")
            .font(.title3)
            .multilineTextAlignment(.center)
        }

        VStack(spacing: 12) {
          Button {
            picker = .photos
          } label: {
            Label(ClipPicker.photos.title, systemImage: ClipPicker.photos.symbol)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.borderedProminent)

          Button {
            picker = .files
          } label: {
            Label(ClipPicker.files.title, systemImage: ClipPicker.files.symbol)
              .frame(maxWidth: .infinity)
          }
          .buttonStyle(.bordered)
        }
        .fontWeight(.semibold)
        .controlSize(.large)
        .buttonBorderShape(.roundedRectangle(radius: 26))
        .frame(maxWidth: 320)
      }
      .padding(.horizontal, 32)
      .padding(.vertical, 24)
      .frame(maxWidth: .infinity)
    }
    .defaultScrollAnchor(.center, for: .alignment)
    .scrollBounceBehavior(.basedOnSize)
  }
}

// MARK: - EmptyFavoritesView

struct EmptyFavoritesView: View {
  let showAll: () -> Void

  var body: some View {
    ContentUnavailableView {
      Label("No Favorites", systemImage: "heart")
    } description: {
      Text("Go back to all snippets and tap the heart on the ones you like.")
    } actions: {
      Button("Show All Snippets", action: showAll)
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
    }
    .padding(.top, 48)
  }
}

#Preview("No clips") {
  EmptyLibraryView(picker: .constant(nil))
}

#Preview("No favorites") {
  EmptyFavoritesView { }
}
