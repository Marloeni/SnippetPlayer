import Foundation
import Testing

@testable import SnippetPlayer

struct LibraryTests {
  @Test(arguments: [
    // (view, moved, before, view afterwards, full order afterwards)
    (ClipScope.favorites, "E", "C", "AEC", "AbECd"),
    (.favorites, "E", "A", "EAC", "EAbCd"),
    (.favorites, "A", nil, "CEA", "bCdEA"),
    (.favorites, "A", "E", "CAE", "bCdAE"),
    (.favorites, "C", nil, "AEC", "AbdEC"),
    (.favorites, "AC", nil, "EAC", "bdEAC"),
    (.favorites, "CE", "A", "CEA", "CEAbd"),
    (.all, "E", "A", "EAbCd", "EAbCd"),
    (.all, "A", nil, "bCdEA", "bCdEA"),
    (.all, "d", "b", "AdbCE", "AdbCE"),
    (.all, "bd", "A", "bdACE", "bdACE"),
    (.all, "bd", "d", "ACbdE", "ACbdE"),
  ] as [(ClipScope, String, Character?, String, String)])
  func `moves in the view and in the full order`(
    scope: ClipScope,
    moved: String,
    before: Character?,
    visible: String,
    full: String,
  ) {
    var library = Library(clips: .letters("AbCdE"))
    let target = before.map { MoveTarget.before(.letter($0)) } ?? .end

    let hasMoved = library.move(moved.map(UUID.letter), to: target, in: scope)
    #expect(hasMoved)
    #expect(library.visibleItems(in: scope).letters == visible)
    #expect(library.clips.letters == full)
  }

  @Test
  func `moves to the end of favorites, not to the end of everything`() {
    var library = Library(clips: .letters("AbCde"))
    let hasMoved = library.move([.letter("A")], to: .end, in: .favorites)
    #expect(hasMoved)
    #expect(library.clips.letters == "bCAde")
  }

  @Test(arguments: [
    ("C", MoveTarget.before(.letter("E"))),
    ("C", .before(.letter("C"))),
    ("E", .end),
    ("b", .end),
    ("C", .before(.letter("b"))),
    ("C", .before(.letter("x"))),
    ("x", .end),
  ])
  func `ignores moves without effect or with unknown clips`(moved: String, target: MoveTarget) {
    var library = Library(clips: .letters("AbCdE"))
    let hasMoved = library.move(moved.map(UUID.letter), to: target, in: .favorites)
    #expect(!hasMoved)
    #expect(library.clips.letters == "AbCdE")
  }

  @Test
  func `keeps the picked order and the place of an import that was moved`() {
    var library = Library(clips: .letters("ab"))
    library.insertPlaceholders([.letter("x"), .letter("y")])
    #expect(library.visibleItems(in: .all).letters == "xyab")
    #expect(library.visibleItems(in: .favorites).isEmpty)
    #expect(library.clips.letters == "ab")

    library.move([.letter("x")], to: .end, in: .all)
    library.setProgress(0.5, for: .letter("x"))
    #expect(library.items[id: .letter("x")] == .importing(ImportingClip(id: .letter("x"), progress: 0.5)))

    library.finishImport(.fixture("x"))
    library.setProgress(0.9, for: .letter("x"))
    #expect(library.isImporting)
    #expect(library.clips.letters == "abx")

    library.remove(.letter("y"))
    library.finishImport(.fixture("y"))
    #expect(!library.isImporting)
    #expect(library.clips.letters == "abx")
  }

  @Test
  func `trims names and stores no empty ones`() {
    var library = Library(clips: .letters("a"))
    library.rename(.letter("a"), to: "  Forest one \n")
    #expect(library[.letter("a")]?.name == "Forest one")
    library.rename(.letter("a"), to: "  ")
    #expect(library[.letter("a")]?.name == nil)
  }

  @Test
  func `calculates the position between two reports`() {
    let start = Date(timeIntervalSince1970: 0)
    let playing = PlaybackClock(position: 4, date: start, isAdvancing: true)
    #expect(playing.position(at: start + 3, duration: 20) == 7)
    #expect(playing.position(at: start + 100, duration: 20) == 20)
    #expect(playing.position(at: start - 3, duration: 20) == 4)

    let paused = PlaybackClock(position: 4, date: start, isAdvancing: false)
    #expect(paused.position(at: start + 3, duration: 20) == 4)
  }

  @Test
  func `stored library survives encoding`() throws {
    let stored = StoredLibrary(
      clips: [.fixture("A", isFavorite: true, name: "Forest one"), .fixture("b")],
      isShuffled: true,
      repeatsOne: true,
      scope: .favorites,
      currentID: .letter("A"),
    )

    let decoded = try JSONDecoder().decode(StoredLibrary.self, from: JSONEncoder().encode(stored))
    #expect(decoded == stored)
  }

  @Test(arguments: [
    (#""ending":"playNext""#, false, false),
    (#""ending":"shuffle""#, true, false),
    (#""ending":"repeatOne""#, false, true),
    (#""ending":"unknown""#, false, false),
    (#""ending":7"#, false, false),
    (#""scope":"unknown","currentID":"unknown","isShuffled":"unknown""#, false, false),
    (#""isShuffled":true"#, true, false),
    (#""ending":"shuffle","isShuffled":false,"repeatsOne":true"#, false, true),
  ])
  func `missing and unknown settings never cost the clips`(
    settings: String,
    isShuffled: Bool,
    repeatsOne: Bool,
  ) throws {
    let clips = [Clip.fixture("a")]
    let encodedClips = try String(decoding: JSONEncoder().encode(clips), as: UTF8.self)
    let json = Data(#"{"clips":\#(encodedClips),\#(settings)}"#.utf8)
    let decoded = try JSONDecoder().decode(StoredLibrary.self, from: json)
    #expect(decoded == StoredLibrary(clips: clips, isShuffled: isShuffled, repeatsOne: repeatsOne))
  }

  @Test(arguments: ["{}", #"{"clips":[{}],"ending":"shuffle"}"#])
  func `unreadable clips are an error, not an empty library`(json: String) {
    #expect(throws: DecodingError.self) {
      try JSONDecoder().decode(StoredLibrary.self, from: Data(json.utf8))
    }
  }
}
