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

  @Test(arguments: EndingMode.allCases)
  func `without favorites, playback goes on with all clips`(ending: EndingMode) {
    var player = Player("aBc", start: "B", scope: .favorites, ending: ending)
    player.change { $0.toggleFavorite(.letter("B")) }
    player.checkInvariants()
    #expect(player.current == "B")
    #expect(player.queue.scope == .all)

    switch ending {
    case .playNext: #expect(player.playThrough(3) == "caB")
    case .repeatOne: #expect(player.playThrough(2) == "BB")
    case .shuffle: #expect(Set(player.playThrough(2)) == ["a", "c"])
    }

    player.change { $0.toggleFavorite(.letter("a")) }
    #expect(player.queue.scope == .all)
  }

  @Test(arguments: EndingMode.allCases)
  func `the next clip follows a removed one`(ending: EndingMode) {
    var player = Player("abcd", start: "b", ending: ending)
    let next = player.queue.skipTarget(in: player.clips)
    player.change { $0.remove(.letter("b")) }
    player.checkInvariants()
    #expect(player.queue.currentID == next)
    #expect(ending == .shuffle || player.current == "c")
  }

  @Test(arguments: EndingMode.allCases)
  func `the next of all clips follows the removed last favorite`(ending: EndingMode) {
    var player = Player("aBc", start: "B", scope: .favorites, ending: ending)
    player.change { $0.remove(.letter("B")) }
    player.checkInvariants()
    #expect(player.queue.scope == .all)
    #expect(ending == .shuffle ? player.current != nil : player.current == "c")
  }

  @Test(arguments: EndingMode.allCases)
  func `nothing is left after removing the only clip`(ending: EndingMode) {
    var player = Player("a", start: "a", ending: ending)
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
    #expect("a" + player.playThrough(7) == heard)
  }

  @Test(arguments: 1...3, 0..<30)
  func `going back over the start of a round changes neither round`(steps: Int, seed: UInt64) {
    var player = Player("abcde", start: "a", ending: .shuffle, seed: seed)
    player.playThrough(5)
    let expected = player.queue.upcoming

    for _ in 0..<steps {
      player.queue.goBack(in: player.clips, using: &player.generator)
      player.checkInvariants()
    }

    player.playThrough(steps)
    #expect(player.queue.upcoming == expected)
  }

  @Test(arguments: 0..<30)
  func `a heard clip that leaves the view and returns waits for the next round`(seed: UInt64) {
    var player = Player("ABCDE", start: "A", scope: .favorites, ending: .shuffle, seed: seed)
    player.playThrough(2)
    let expected = player.queue.upcoming
    player.change { $0.toggleFavorite(.letter("A")) }
    player.change { $0.toggleFavorite(.letter("A")) }
    #expect(player.queue.upcoming == expected)
    player.playThrough(2)
    #expect(Set(player.playThrough(5)) == Set("ABCDE"))
  }

  @Test
  func `previous never leads to the current clip after a removal`() {
    var player = Player("abc", start: "a", ending: .shuffle)
    player.advance(to: "b")
    player.advance(to: "a")
    player.change { $0.remove(.letter("b")) }
    #expect(player.queue.previousTarget(in: player.clips) == nil)

    player.advance(to: "c")
    #expect(player.queue.previousTarget(in: player.clips) == .letter("a"))
  }

  @Test
  func `tapping in shuffle keeps the way back`() {
    var player = Player("AbC", start: "A", ending: .shuffle)
    player.queue.start(.letter("b"), scope: .all, in: player.clips, using: &player.generator)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
    #expect(Set(player.queue.upcoming.letters) == ["A", "C"])

    player.queue.start(.letter("C"), scope: .favorites, in: player.clips, using: &player.generator)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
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
        let upNext = player.queue.upcoming.first

        player.change { library in
          library.insertPlaceholders([.letter(letter)])
          library.finishImport(.fixture(letter))
        }

        // Only a clip that would follow itself gives way.
        #expect(upNext == player.queue.currentID || player.queue.upcoming.first == upNext)

      case 10:
        if let clip {
          player.change { $0.move([clip.id], to: .end, in: .all) }
        }

      default:
        guard let clip, player.clips.count > 1 else { break }
        player.change { $0.remove(clip.id) }
      }

      player.checkInvariants()
      player.checkRounds()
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
      #expect(Set(upcoming).isSubset(of: members))

      guard let currentID = queue.currentID else { return }
      #expect(clips.contains { $0.id == currentID })
      let hasOthers = members.contains { $0 != currentID }

      switch queue.ending {
      case .shuffle:
        #expect(upcoming.isEmpty == members.isEmpty)
        #expect(queue.automaticNext(in: clips) == upcoming.first)
        #expect(!hasOthers || zip([currentID] + upcoming, upcoming).allSatisfy { $0 != $1 })

        if let previous = queue.previousTarget(in: clips) {
          #expect(members.contains(previous) && previous != currentID)
        }

      case .playNext:
        #expect(upcoming.isEmpty)
        #expect(!hasOthers || queue.automaticNext(in: clips) != currentID)

      case .repeatOne:
        #expect(upcoming.isEmpty)
        #expect(queue.automaticNext(in: clips) == currentID)
        #expect(!hasOthers || queue.skipTarget(in: clips) != currentID)
      }
    }

    /// Neither going back nor a clip that briefly leaves the view changes what a round still plays.
    func checkRounds() {
      guard queue.ending == .shuffle, let currentID = queue.currentID else { return }
      let members = clips.filter(queue.scope.contains).map(\.id)

      if members.contains(currentID), queue.previousTarget(in: clips) != nil {
        var returned = self
        returned.queue.goBack(in: clips, using: &returned.generator)
        returned.playThrough(1)
        #expect(returned.queue.currentID == currentID)
        #expect(returned.queue.upcoming == queue.upcoming)
      }

      guard queue.scope == .favorites else { return }

      for id in members where !queue.upcoming.contains(id) {
        var toggled = self
        toggled.change { $0.toggleFavorite(id) }
        toggled.change { $0.toggleFavorite(id) }
        #expect(toggled.queue.upcoming == queue.upcoming)
      }
    }

  }

}
