import Foundation
import Testing

@testable import SnippetPlayer

struct PlaybackQueueTests {

  // MARK: Internal

  @Test
  func `plays in order and starts over`() {
    var player = Player("abc", start: "a")
    #expect(player.playThrough(4) == "bcab")
    player.queue.goBack(in: player.clips, using: &player.generator)
    #expect(player.current == "a")
    player.queue.goBack(in: player.clips, using: &player.generator)
    #expect(player.current == "c")
  }

  @Test
  func `favorites skip the others`() {
    var player = Player("AbCdE", start: "C", scope: .favorites)
    #expect(player.playThrough(3) == "EAC")
  }

  @Test
  func `repeats, but skips to another clip`() {
    var player = Player("abc", start: "b", ending: .repeatOne)
    #expect(player.playThrough(2) == "bb")
    #expect(player.queue.skipTarget(in: player.clips) == .letter("c"))
    #expect(player.queue.previousTarget(in: player.clips) == .letter("a"))
  }

  @Test(arguments: EndingMode.allCases)
  func `a single clip follows itself`(ending: EndingMode) {
    var player = Player("a", start: "a", ending: ending)
    #expect(player.playThrough(3) == "aaa")
  }

  @Test(arguments: [EndingMode.playNext, .shuffle])
  func `a clip that left the view leads back into it`(ending: EndingMode) {
    var player = Player("AbCdE", start: "C", scope: .favorites, ending: ending)
    player.change { $0.toggleFavorite(.letter("C")) }
    #expect(player.current == "C")
    let next = player.queue.automaticNext(in: player.clips)?.letter
    #expect(ending == .playNext ? next == "E" : next == "A" || next == "E")
    #expect(Set(player.playThrough(2)) == ["A", "E"])
  }

  @Test(arguments: [EndingMode.playNext, .shuffle])
  func `nothing follows in an empty view`(ending: EndingMode) {
    var player = Player("Ab", start: "A", scope: .favorites, ending: ending)
    player.change { $0.toggleFavorite(.letter("A")) }
    #expect(player.current == "A")
    #expect(player.queue.automaticNext(in: player.clips) == nil)
    #expect(player.queue.skipTarget(in: player.clips) == nil)
    #expect(player.queue.previousTarget(in: player.clips) == nil)
  }

  @Test
  func `a removed current clip is forgotten`() {
    var player = Player("abc", start: "a", ending: .shuffle)
    player.change { $0.remove(.letter("a")) }
    #expect(player.queue.currentID == nil)
    #expect(player.queue.upcoming.isEmpty)
    #expect(player.queue.automaticNext(in: player.clips) == nil)
  }

  @Test(arguments: 1...8, 0..<20)
  func `shuffle plays every clip once per round and none twice in a row`(count: Int, seed: UInt64) {
    let letters = String("abcdefgh".prefix(count))
    var player = Player(letters, start: "a", ending: .shuffle, seed: seed)
    let order = "a" + player.playThrough(count * 6 - 1)

    for round in 0..<6 {
      #expect(String(order.dropFirst(round * count).prefix(count).sorted()) == letters)
    }

    #expect(count == 1 || zip(order, order.dropFirst()).allSatisfy { $0 != $1 })
  }

  @Test(arguments: 0..<30)
  func `going back in shuffle retraces, then plays the same clips again`(seed: UInt64) {
    var player = Player("abcde", start: "a", ending: .shuffle, seed: seed)
    let heard = "a" + player.playThrough(7)

    for expected in heard.dropLast().reversed() {
      player.queue.goBack(in: player.clips, using: &player.generator)
      player.checkInvariants()
      #expect(player.current == expected)
    }

    #expect(player.queue.previousTarget(in: player.clips) == nil)
    #expect(Set(player.playThrough(5)) == Set("abcde"))
  }

  @Test
  func `history joins no two plays of the same clip after a removal`() {
    var player = Player("abc", start: "a", ending: .shuffle)
    player.advance(to: "b")
    player.advance(to: "a")
    player.change { $0.remove(.letter("b")) }
    #expect(player.queue.history.isEmpty)

    player.advance(to: "c")
    #expect(player.queue.history.letters == "a")
  }

  @Test
  func `tapping in shuffle keeps the way back`() {
    var player = Player("AbC", start: "A", ending: .shuffle)
    player.queue.start(.letter("b"), scope: .all, in: player.clips, using: &player.generator)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
    #expect(Set(player.queue.upcoming.letters) == ["A", "C"])

    player.queue.start(.letter("C"), scope: .favorites, in: player.clips, using: &player.generator)
    #expect(player.queue.history.letters == "A")
    #expect(player.queue.upcoming.letters == "A")
  }

  @Test(arguments: 0..<30)
  func `a new clip joins the round without replacing what is up next`(seed: UInt64) {
    var player = Player("abcd", start: "a", ending: .shuffle, seed: seed)
    let next = player.queue.automaticNext(in: player.clips)

    player.change { library in
      library.insertPlaceholders([.letter("x")])
      library.finishImport(.fixture("x"))
    }

    #expect(player.queue.automaticNext(in: player.clips) == next)
    #expect(player.playThrough(4).sorted() == Array("bcdx"))
  }

  /// Random use of everything the queue offers.
  @Test(arguments: 0..<200)
  func `invariants hold whatever happens`(seed: UInt64) throws {
    var player = Player("AbCdEf", start: "A", ending: .shuffle, seed: seed)
    var dice = SeededGenerator(seed: seed &+ 1000)
    var unused = Array("ghijklmnopqrstuvwxyz")

    for _ in 0..<150 {
      let clip = player.clips.randomElement(using: &dice)

      switch Int.random(in: 0..<12, using: &dice) {
      case 0...3:
        player.playThrough(1)

      case 4:
        if let id = player.queue.skipTarget(in: player.clips) {
          player.advance(to: id.letter)
        }

      case 5:
        player.queue.goBack(in: player.clips, using: &player.generator)

      case 6:
        guard let clip else { break }
        let scope: ClipScope = clip.isFavorite && Bool.random(using: &dice) ? .favorites : .all
        player.queue.start(clip.id, scope: scope, in: player.clips, using: &player.generator)

      case 7:
        guard let ending = EndingMode.allCases.randomElement(using: &dice) else { break }
        player.queue.setEnding(ending, in: player.clips, using: &player.generator)

      case 8:
        if let clip {
          player.change { $0.toggleFavorite(clip.id) }
        }

      case 9:
        guard let letter = unused.popLast() else { break }

        player.change { library in
          library.insertPlaceholders([.letter(letter)])
          library.finishImport(.fixture(letter))
        }

      case 10:
        if let clip {
          player.change { $0.move([clip.id], to: .end, in: .all) }
        }

      default:
        guard let clip, player.clips.count > 1 else { break }

        // As the app does it: move on first, then delete.
        if clip.id == player.queue.currentID {
          guard let target = player.queue.skipTarget(in: player.clips), target != clip.id else { break }
          player.advance(to: target.letter)
        }

        player.change { $0.remove(clip.id) }
      }

      player.checkInvariants()
    }

    // However it got here, a whole round still plays every clip exactly once.
    let first = try #require(player.clips.first)
    player.queue.setEnding(.playNext, in: player.clips, using: &player.generator)
    player.queue.start(first.id, scope: .all, in: player.clips, using: &player.generator)
    player.queue.setEnding(.shuffle, in: player.clips, using: &player.generator)
    let others = player.playThrough(player.clips.count - 1)
    #expect((String(first.id.letter) + others).sorted() == player.clips.letters.sorted())
  }

  // MARK: Private

  /// A queue with the library it plays from.
  private struct Player {

    // MARK: Lifecycle

    init(
      _ letters: String,
      start: Character,
      scope: ClipScope = .all,
      ending: EndingMode = .playNext,
      seed: UInt64 = 1,
    ) {
      library = Library(clips: .letters(letters))
      generator = SeededGenerator(seed: seed)
      queue.setEnding(ending, in: library.clips, using: &generator)
      queue.start(.letter(start), scope: scope, in: library.clips, using: &generator)
    }

    // MARK: Internal

    var library: Library
    var queue = PlaybackQueue()
    var generator: SeededGenerator

    var clips: [Clip] {
      library.clips
    }

    var current: Character? {
      queue.currentID?.letter
    }

    mutating func advance(to letter: Character) {
      queue.advance(to: .letter(letter), in: clips, using: &generator)
    }

    /// Lets clips end on their own and returns what was heard.
    @discardableResult
    mutating func playThrough(_ count: Int) -> String {
      var heard = ""
      for _ in 0..<count {
        guard let next = queue.automaticNext(in: clips) else { break }
        advance(to: next.letter)
        #expect(queue.currentID == next)
        heard.append(next.letter)
      }

      return heard
    }

    mutating func change(_ change: (inout Library) -> Void) {
      let old = clips
      change(&library)
      queue.reconcile(from: old, to: clips, using: &generator)
    }

    func checkInvariants() {
      let members = clips.filter(queue.scope.contains).map(\.id)
      let upcoming = queue.upcoming
      #expect(Set(upcoming).count == upcoming.count)
      #expect(Set(upcoming).isSubset(of: members))
      #expect(Set(queue.history).isSubset(of: members))
      #expect(queue.history.isEmpty || queue.history.last != queue.currentID)
      #expect(zip(queue.history, queue.history.dropFirst()).allSatisfy { $0 != $1 })

      guard let currentID = queue.currentID else { return }
      #expect(clips.contains { $0.id == currentID })
      let hasOthers = members.contains { $0 != currentID }

      switch queue.ending {
      case .shuffle:
        #expect(upcoming.isEmpty == members.isEmpty)
        #expect(queue.automaticNext(in: clips) == upcoming.first)
        #expect(!hasOthers || upcoming.first != currentID)

      case .playNext:
        #expect(upcoming.isEmpty && queue.history.isEmpty)
        #expect(!hasOthers || queue.automaticNext(in: clips) != currentID)

      case .repeatOne:
        #expect(upcoming.isEmpty && queue.history.isEmpty)
        #expect(queue.automaticNext(in: clips) == currentID)
        #expect(!hasOthers || queue.skipTarget(in: clips) != currentID)
      }
    }

  }

}
