import SwiftUI

/// "When a snippet ends", with its three visible choices.
struct EndingControl: View {
  let selection: EndingMode
  let select: (EndingMode) -> Void

  var body: some View {
    EmptyView()
  }
}
