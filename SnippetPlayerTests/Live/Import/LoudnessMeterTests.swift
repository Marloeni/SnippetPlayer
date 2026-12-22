import Testing

@testable import SnippetPlayer

struct LoudnessMeterTests {

  // MARK: Internal

  @Test(arguments: [44100.0, 48000, 96000])
  func `a stereo sine at -23 dBFS measures -23 LUFS`(sampleRate: Double) throws {
    let loudness = try measure([.init(seconds: 5, decibels: -23)], sampleRate: sampleRate)
    #expect(abs(loudness + 23) < 0.1)
  }

  @Test
  func `mono is as loud as the same signal in stereo`() throws {
    let loudness = try measure([.init(seconds: 5, decibels: -23)], channelCount: 1)
    #expect(abs(loudness + 23) < 0.1)
  }

  @Test
  func `low frequencies count less`() throws {
    let loudness = try measure([.init(seconds: 5, decibels: -23, frequency: 30)])
    #expect(loudness < -28)
  }

  /// EBU Tech 3341, test case 3.
  @Test
  func `quiet parts are left out`() throws {
    let loudness = try measure([
      .init(seconds: 10, decibels: -36),
      .init(seconds: 60, decibels: -23),
      .init(seconds: 10, decibels: -36),
    ])

    #expect(abs(loudness + 23) < 0.1)
  }

  /// EBU Tech 3341, test case 4.
  @Test
  func `silent parts don't lower the threshold`() throws {
    let loudness = try measure([
      .init(seconds: 10, decibels: -72),
      .init(seconds: 10, decibels: -36),
      .init(seconds: 60, decibels: -23),
      .init(seconds: 10, decibels: -36),
      .init(seconds: 10, decibels: -72),
    ])

    #expect(abs(loudness + 23) < 0.1)
  }

  @Test
  func `a sound shorter than one block is measured`() throws {
    let loudness = try measure([.init(seconds: 0.25, decibels: -23)])
    #expect(abs(loudness + 23) < 0.5)
  }

  @Test
  func `silence has no loudness`() throws {
    var meter = try #require(LoudnessMeter(sampleRate: 48000, channelCount: 1))
    #expect(meter.integrated() == nil)
    meter.add([[Double](repeating: 0, count: 96000)])
    #expect(meter.integrated() == nil)
    meter.add([TestMedia.samples([.init(seconds: 1, decibels: -90)]).map(Double.init)])
    #expect(meter.integrated() == nil)
  }

  // MARK: Private

  /// Feeds uneven chunks, because files don't end at block boundaries either.
  private func measure(
    _ parts: [TestMedia.Part],
    sampleRate: Double = TestMedia.sampleRate,
    channelCount: Int = 2,
  ) throws -> Double {
    var meter = try #require(LoudnessMeter(sampleRate: sampleRate, channelCount: channelCount))
    let samples = TestMedia.samples(parts, sampleRate: sampleRate).map(Double.init)
    for start in stride(from: 0, to: samples.count, by: 10007) {
      let chunk = Array(samples[start..<min(start + 10007, samples.count)])
      meter.add(Array(repeating: chunk, count: channelCount))
    }

    return try #require(meter.integrated())
  }

}
