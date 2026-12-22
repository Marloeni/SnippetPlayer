import Accelerate
import Foundation

/// Integrated loudness as defined in ITU-R BS.1770-4, for mono and stereo.
struct LoudnessMeter {

  // MARK: Lifecycle

  init?(sampleRate: Double, channelCount: Int) {
    let coefficients = Self.weighting(sampleRate: sampleRate)
    for _ in 0..<channelCount {
      guard
        let filter = vDSP.Biquad(
          coefficients: coefficients,
          channelCount: 1,
          sectionCount: 2,
          ofType: Double.self,
        )
      else { return nil }

      filters.append(filter)
    }

    stepLength = Int((sampleRate / 10).rounded())

    // Mono comes out of both speakers, which makes it as loud as the same signal in stereo.
    channelWeight = channelCount == 1 ? 2 : 1
  }

  // MARK: Internal

  /// Adds the same number of samples for every channel.
  mutating func add(_ channels: [[Double]]) {
    guard let count = channels.first?.count, count > 0 else { return }
    let weighted = channels.indices.map { filters[$0].apply(input: channels[$0]) }
    var position = 0

    while position < count {
      let length = min(stepLength - stepPosition, count - position)
      for channel in weighted {
        stepEnergy += channelWeight * vDSP.sumOfSquares(channel[position..<position + length])
      }

      position += length
      stepPosition += length

      if stepPosition == stepLength {
        steps.append(stepEnergy / Double(stepLength))
        stepEnergy = 0
        stepPosition = 0
      }
    }
  }

  /// In LUFS. `nil` if nothing is loud enough to be heard.
  func integrated() -> Double? {
    var blocks = steps.indices.dropLast(3).map { vDSP.mean(steps[$0..<$0 + 4]) }

    if blocks.isEmpty {
      // Shorter than one block, so everything there is counts.
      let length = steps.count * stepLength + stepPosition
      guard length > 0 else { return nil }
      blocks = [(steps.reduce(0, +) * Double(stepLength) + stepEnergy) / Double(length)]
    }

    let audible = blocks.filter { Self.loudness(of: $0) > Self.silence }
    guard !audible.isEmpty else { return nil }
    let threshold = Self.loudness(of: vDSP.mean(audible)) - 10
    return Self.loudness(of: vDSP.mean(audible.filter { Self.loudness(of: $0) > threshold }))
  }

  // MARK: Private

  private static let silence = -70.0

  private let stepLength: Int
  private let channelWeight: Double
  private var filters = [vDSP.Biquad<Double>]()

  /// Mean energy of each finished 100 ms. Four of them make one overlapping block.
  private var steps = [Double]()
  private var stepEnergy = 0.0
  private var stepPosition = 0

  private static func loudness(of energy: Double) -> Double {
    -0.691 + 10 * log10(energy)
  }

  /// The standard only lists coefficients for 48 kHz. These are the analog filters behind them,
  /// so every sample rate works.
  private static func weighting(sampleRate: Double) -> [Double] {
    let gain = pow(10, 3.999843853973347 / 20)
    let bandGain = pow(gain, 0.4996667741545416)
    let shelfQ = 0.7071752369554196
    let shelfK = tan(.pi * 1681.974450955533 / sampleRate)
    let shelf = 1 + shelfK / shelfQ + shelfK * shelfK
    let passQ = 0.5003270373238773
    let passK = tan(.pi * 38.13547087602444 / sampleRate)
    let pass = 1 + passK / passQ + passK * passK

    return [
      (gain + bandGain * shelfK / shelfQ + shelfK * shelfK) / shelf,
      2 * (shelfK * shelfK - gain) / shelf,
      (gain - bandGain * shelfK / shelfQ + shelfK * shelfK) / shelf,
      2 * (shelfK * shelfK - 1) / shelf,
      (1 - shelfK / shelfQ + shelfK * shelfK) / shelf,
      1,
      -2,
      1,
      2 * (passK * passK - 1) / pass,
      (1 - passK / passQ + passK * passK) / pass,
    ]
  }

}
