import PhotosUI
import SwiftUI

// MARK: - ClipPicker

enum ClipPicker: CaseIterable {
  case photos
  case files

  var title: String {
    switch self {
    case .photos: "Add from Photos"
    case .files: "Add from Files"
    }
  }

  var symbol: String {
    switch self {
    case .photos: "photo.on.rectangle"
    case .files: "folder"
    }
  }
}

// MARK: - AddButtons

/// The items of the + menu.
struct AddButtons: View {
  @Binding var picker: ClipPicker?

  var body: some View {
    ForEach(ClipPicker.allCases, id: \.self) { choice in
      Button(choice.title, systemImage: choice.symbol) {
        picker = choice
      }
    }
  }
}

extension View {
  /// Opens the system picker that is set, and hands over what was picked, in that order.
  func clipPickers(
    _ picker: Binding<ClipPicker?>,
    onPick: @escaping ([ImportSource]) -> Void,
  ) -> some View {
    modifier(ClipPickers(picker: picker, onPick: onPick))
  }
}

// MARK: - ClipPickers

private struct ClipPickers: ViewModifier {

  // MARK: Internal

  @Binding var picker: ClipPicker?

  let onPick: ([ImportSource]) -> Void

  func body(content: Content) -> some View {
    content
      // Without a photo library, the picker needs no permission.
      .photosPicker(
        isPresented: isPresented(.photos),
        selection: $photos,
        selectionBehavior: .ordered,
        matching: .videos,
        preferredItemEncoding: .current,
      )
      .onChange(of: photos) {
        guard !photos.isEmpty else { return }
        let sources = photos.map(ImportSource.photos)

        // Cleared, so the same clip can be picked again.
        photos = []
        onPick(sources)
      }
      .fileImporter(
        isPresented: isPresented(.files),
        allowedContentTypes: [.movie, .audio],
        allowsMultipleSelection: true,
      ) { result in
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        onPick(urls.map(ImportSource.file))
      }
  }

  // MARK: Private

  @State private var photos = [PhotosPickerItem]()

  private func isPresented(_ choice: ClipPicker) -> Binding<Bool> {
    Binding {
      picker == choice
    } set: { isPresented in
      if isPresented {
        picker = choice
      } else if picker == choice {
        picker = nil
      }
    }
  }

}
