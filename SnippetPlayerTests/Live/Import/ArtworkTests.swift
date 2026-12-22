import CoreGraphics
import Foundation
import Testing

@testable import SnippetPlayer

struct ArtworkTests {

  // MARK: Internal

  @Test
  func `the same sound always gets the same picture`() throws {
    let first = try #require(Artwork(levels: rising).image())
    let second = try #require(Artwork(levels: rising).image())
    #expect(first.dataProvider?.data == second.dataProvider?.data)

    // Pinned, so a hash that changes between launches or versions gets noticed.
    #expect(Artwork(levels: [0, 0.5, 1]).seed == 0xD79A_3718_6A9D_DA16)
  }

  @Test
  func `different sounds get different pictures`() throws {
    let first = try #require(Artwork(levels: rising).image())
    let second = try #require(Artwork(levels: rising.reversed()).image())
    #expect(first.dataProvider?.data != second.dataProvider?.data)
  }

  @Test
  func `colors differ widely between sounds`() throws {
    let reds = try (1...8).map { number in
      let levels = rising.map { abs(sin($0 * Double(number))) }
      let image = try #require(Artwork(levels: levels).image())
      return try #require(PixelColor(of: image, x: 0.5, y: 0.05)).red
    }

    #expect((reds.max() ?? 0) - (reds.min() ?? 0) > 0.4)
  }

  @Test
  func `bars follow the waveform at any volume`() {
    let loud = Artwork(levels: rising)
    let quiet = Artwork(levels: rising.map { $0 / 100 })
    #expect(loud.bars == loud.bars.sorted())
    #expect(zip(loud.bars, quiet.bars).allSatisfy { abs($0 - $1) < 0.001 })
  }

  @Test
  func `the picture is portrait`() throws {
    let image = try #require(Artwork(levels: rising).image())
    #expect(image.width == 900)
    #expect(image.height == 1200)
  }

  // MARK: Private

  private let rising = (0..<384).map { Double($0) / 384 }

}
