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
  }

  @Test(arguments: [false, true])
  func `previous stops at the first clip of the view`(repeatsOne: Bool) {
    var player = Player("aBcDe", start: "D", scope: .favorites, repeatsOne: repeatsOne)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("B"))
    player.queue.goBack(in: player.clips, using: &player.generator)
    #expect(player.current == "B")
    #expect(player.queue.previousTarget(in: player.clips) == nil)
    player.queue.goBack(in: player.clips, using: &player.generator)
    #expect(player.current == "B")
  }

  @Test
  func `previous leads back into the view from where a clip left it`() {
    var player = Player("AbCdE", start: "C", scope: .favorites)
    player.change { $0.toggleFavorite(.letter("C")) }
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
    player.change { $0.toggleFavorite(.letter("A")) }
    #expect(player.queue.previousTarget(in: player.clips) == nil)
  }

  @Test
  func `favorites skip the others`() {
    var player = Player("AbCdE", start: "C", scope: .favorites)
    #expect(player.playThrough(3) == "EAC")
  }

  @Test
  func `repeats, but skips to another clip`() {
    var player = Player("abc", start: "b", repeatsOne: true)
    #expect(player.playThrough(2) == "bb")
    #expect(player.queue.skipTarget(in: player.clips) == .letter("c"))
    #expect(player.queue.previousTarget(in: player.clips) == .letter("a"))
    player.advance(to: "c")
    #expect(player.playThrough(2) == "cc")
  }

  @Test(arguments: 0..<30)
  func `repeating in shuffle changes neither the round nor the way back`(seed: UInt64) {
    var player = Player("abcde", start: "a", isShuffled: true, seed: seed)
    player.playThrough(3)
    let expected = player.queue
    let current = player.current

    player.queue.setRepeatsOne(true)
    #expect(player.playThrough(3).allSatisfy { $0 == current })
    #expect(player.queue.skipTarget(in: player.clips) == expected.skipTarget(in: player.clips))
    #expect(player.queue.previousTarget(in: player.clips) == expected.previousTarget(in: player.clips))

    player.queue.setRepeatsOne(false)
    #expect(player.queue == expected)
  }

  @Test(arguments: [false, true])
  func `turning shuffle on and off keeps the clip and the repeat`(repeatsOne: Bool) {
    var player = Player("abcd", start: "b", repeatsOne: repeatsOne)
    let expected = player.queue

    player.queue.setShuffled(true, in: player.clips, using: &player.generator)
    #expect(player.current == "b")
    #expect(player.queue.repeatsOne == repeatsOne)
    #expect(Set(player.queue.upcoming.letters) == ["a", "c", "d"])

    player.queue.setShuffled(false, in: player.clips, using: &player.generator)
    #expect(player.queue == expected)
  }

  @Test(arguments: [false, true], [false, true])
  func `a single clip follows itself`(isShuffled: Bool, repeatsOne: Bool) {
    var player = Player("a", start: "a", isShuffled: isShuffled, repeatsOne: repeatsOne)
    #expect(player.playThrough(3) == "aaa")
    #expect(player.queue.skipTarget(in: player.clips) == .letter("a"))
    #expect(player.queue.previousTarget(in: player.clips) == nil)
  }

  @Test(arguments: [false, true])
  func `a clip that left the view leads back into it`(isShuffled: Bool) {
    var player = Player("AbCdE", start: "C", scope: .favorites, isShuffled: isShuffled)
    player.change { $0.toggleFavorite(.letter("C")) }
    #expect(player.current == "C")
    let next = player.queue.automaticNext(in: player.clips)?.letter
    #expect(isShuffled ? next == "A" || next == "E" : next == "E")
    #expect(Set(player.playThrough(2)) == ["A", "E"])
  }

  @Test(arguments: [false, true], [false, true])
  func `without favorites, playback goes on with all clips`(isShuffled: Bool, repeatsOne: Bool) {
    var player = Player("aBc", start: "B", scope: .favorites, isShuffled: isShuffled, repeatsOne: repeatsOne)
    player.change { $0.toggleFavorite(.letter("B")) }
    player.checkInvariants()
    #expect(player.current == "B")
    #expect(player.queue.scope == .all)

    if repeatsOne {
      #expect(player.playThrough(2) == "BB")
      player.queue.setRepeatsOne(false)
    }

    if isShuffled {
      #expect(Set(player.playThrough(2)) == ["a", "c"])
    } else {
      #expect(player.playThrough(3) == "caB")
    }

    player.change { $0.toggleFavorite(.letter("a")) }
    #expect(player.queue.scope == .all)
  }

  @Test(arguments: [false, true], [false, true])
  func `the next clip follows a removed one`(isShuffled: Bool, repeatsOne: Bool) {
    var player = Player("abcd", start: "b", isShuffled: isShuffled, repeatsOne: repeatsOne)
    let next = player.queue.skipTarget(in: player.clips)
    player.change { $0.remove(.letter("b")) }
    player.checkInvariants()
    #expect(player.queue.currentID == next)
    #expect(isShuffled || player.current == "c")
  }

  @Test(arguments: [false, true], [false, true])
  func `the next of all clips follows the removed last favorite`(isShuffled: Bool, repeatsOne: Bool) {
    var player = Player("aBc", start: "B", scope: .favorites, isShuffled: isShuffled, repeatsOne: repeatsOne)
    player.change { $0.remove(.letter("B")) }
    player.checkInvariants()
    #expect(player.queue.scope == .all)
    #expect(isShuffled ? player.current != nil : player.current == "c")
  }

  @Test(arguments: [false, true], [false, true])
  func `nothing is left after removing the only clip`(isShuffled: Bool, repeatsOne: Bool) {
    var player = Player("a", start: "a", isShuffled: isShuffled, repeatsOne: repeatsOne)
    player.change { $0.remove(.letter("a")) }
    #expect(player.queue.currentID == nil)
    #expect(player.queue.upcoming.isEmpty)
    #expect(player.queue.automaticNext(in: player.clips) == nil)
  }

  @Test(arguments: 1...8, 0..<20)
  func `shuffle plays every clip once per round and none twice in a row`(count: Int, seed: UInt64) {
    let letters = String("abcdefgh".prefix(count))
    var player = Player(letters, start: "a", isShuffled: true, seed: seed)
    let order = "a" + player.playThrough(count * 6 - 1)

    for round in 0..<6 {
      #expect(String(order.dropFirst(round * count).prefix(count).sorted()) == letters)
    }

    #expect(count == 1 || zip(order, order.dropFirst()).allSatisfy { $0 != $1 })
  }

  @Test(arguments: 0..<30)
  func `going back in shuffle retraces, then plays the same clips again`(seed: UInt64) {
    var player = Player("abcde", start: "a", isShuffled: true, seed: seed)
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
    var player = Player("abcde", start: "a", isShuffled: true, seed: seed)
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
    var player = Player("ABCDE", start: "A", scope: .favorites, isShuffled: true, seed: seed)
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
    var player = Player("abc", start: "a", isShuffled: true)
    player.advance(to: "b")
    player.advance(to: "a")
    player.change { $0.remove(.letter("b")) }
    #expect(player.queue.previousTarget(in: player.clips) == nil)

    player.advance(to: "c")
    #expect(player.queue.previousTarget(in: player.clips) == .letter("a"))
  }

  @Test
  func `tapping in shuffle keeps the way back`() {
    var player = Player("AbC", start: "A", isShuffled: true)
    player.queue.start(.letter("b"), scope: .all, in: player.clips, using: &player.generator)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
    #expect(Set(player.queue.upcoming.letters) == ["A", "C"])

    player.queue.start(.letter("C"), scope: .favorites, in: player.clips, using: &player.generator)
    #expect(player.queue.previousTarget(in: player.clips) == .letter("A"))
    #expect(player.queue.upcoming.letters == "A")
  }

  @Test(arguments: 0..<30)
  func `a new clip joins the round without replacing what is up next`(seed: UInt64) {
    var player = Player("abcd", start: "a", isShuffled: true, seed: seed)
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
    var player = Player("AbCdEf", start: "A", isShuffled: true, seed: seed)
    var dice = SeededGenerator(seed: seed &+ 1000)
    var unused = Array("ghijklmnopqrstuvwxyz")

    for _ in 0..<150 {
      let clip = player.clips.randomElement(using: &dice)

      switch Int.random(in: 0..<13, using: &dice) {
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
        player.queue.setShuffled(!player.queue.isShuffled, in: player.clips, using: &player.generator)

      case 8:
        player.toggleRepeat()

      case 9:
        if let clip {
          player.change { $0.toggleFavorite(clip.id) }
        }

      case 10:
        guard let letter = unused.popLast() else { break }
        let upNext = player.queue.upcoming.first

        player.change { library in
          library.insertPlaceholders([.letter(letter)])
          library.finishImport(.fixture(letter))
        }

        // Only a clip that would follow itself gives way.
        #expect(upNext == player.queue.currentID || player.queue.upcoming.first == upNext)

      case 11:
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
    player.queue.setRepeatsOne(false)
    player.queue.setShuffled(false, in: player.clips, using: &player.generator)
    player.queue.start(first.id, scope: .all, in: player.clips, using: &player.generator)
    player.queue.setShuffled(true, in: player.clips, using: &player.generator)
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
      isShuffled: Bool = false,
      repeatsOne: Bool = false,
      seed: UInt64 = 1,
    ) {
      library = Library(clips: .letters(letters))
      generator = SeededGenerator(seed: seed)
      queue.setRepeatsOne(repeatsOne)
      queue.setShuffled(isShuffled, in: library.clips, using: &generator)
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

    /// Repeat decides only what follows on its own.
    mutating func toggleRepeat() {
      let old = queue
      queue.setRepeatsOne(!old.repeatsOne)
      #expect(queue.currentID == old.currentID)
      #expect(queue.upcoming == old.upcoming)
      #expect(queue.skipTarget(in: clips) == old.skipTarget(in: clips))
      #expect(queue.previousTarget(in: clips) == old.previousTarget(in: clips))

      var restored = queue
      restored.setRepeatsOne(old.repeatsOne)
      #expect(restored == old)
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

      let next = queue.skipTarget(in: clips)
      #expect(next.map(members.contains) ?? members.isEmpty)
      #expect(!hasOthers || next != currentID)
      #expect(queue.automaticNext(in: clips) == (queue.repeatsOne ? currentID : next))

      if let previous = queue.previousTarget(in: clips) {
        #expect(members.contains(previous) && previous != currentID)
      }

      if queue.isShuffled {
        #expect(upcoming.isEmpty == members.isEmpty)
        #expect(next == upcoming.first)
        #expect(!hasOthers || zip([currentID] + upcoming, upcoming).allSatisfy { $0 != $1 })
      } else {
        #expect(upcoming.isEmpty)
        #expect(currentID != members.first || queue.previousTarget(in: clips) == nil)
      }
    }

    /// Neither going back nor a clip that briefly leaves the view changes what a round still plays.
    func checkRounds() {
      guard queue.isShuffled, let currentID = queue.currentID else { return }
      let members = clips.filter(queue.scope.contains).map(\.id)

      if members.contains(currentID), queue.previousTarget(in: clips) != nil {
        var returned = self
        returned.queue.goBack(in: clips, using: &returned.generator)

        if let next = returned.queue.skipTarget(in: clips) {
          returned.advance(to: next.letter)
        }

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
