import Foundation

/// Everything that survives a restart. The order of `clips` is the shared order.
struct StoredLibrary: Equatable, Codable, Sendable {
  var version = 1
  var clips = [Clip]()
  var ending = EndingMode.playNext
  var scope = ClipScope.all
  var currentID: UUID?
}
