import Testing

@testable import SnippetPlayer

struct GainEnvelopeTests {
  @Test
  func `fades in and out and is even in between`() {
    let envelope = GainEnvelope(totalFrames: 480_000, loudness: -16)

    #expect(envelope.fadeInFrames == 14400)
    #expect(envelope.fadeOutFrames == 24000)
    #expect(envelope.gain(at: 0) == 0)
    #expect(envelope.gain(at: 7200) == 0.5)
    #expect(envelope.gain(at: 14400) == 1)
    #expect(envelope.gain(at: 240_000) == 1)
    #expect(envelope.gain(at: 455_999) == 1)
    #expect(envelope.gain(at: 479_999) == 0)
    #expect(envelope.gain(at: 480_000) == 0)
    #expect(!envelope.fades(in: 14400..<456_000))
    #expect(envelope.fades(in: 14399..<20000))
    #expect(envelope.fades(in: 20000..<456_001))
  }

  @Test
  func `fades never overlap in a very short clip`() {
    let envelope = GainEnvelope(totalFrames: 9600, loudness: -16)

    #expect(envelope.fadeInFrames + envelope.fadeOutFrames <= 4800)
    #expect(envelope.gain(at: 4000) == 1)
  }

  @Test(arguments: [
    (-16.0, Float(1)),
    (-22.0, Float(1.995)),
    (-10.0, Float(0.501)),
    (-60.0, Float(15.849)),
    (20.0, Float(0.0631)),
    (-Double.infinity, Float(1)),
  ])
  func `level brings the clip to the target within limits`(loudness: Double, level: Float) {
    let envelope = GainEnvelope(totalFrames: 480_000, loudness: loudness)

    #expect(abs(envelope.level - level) < 0.001)
  }
}
