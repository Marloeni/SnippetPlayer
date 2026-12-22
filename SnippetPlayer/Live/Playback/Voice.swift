import AVFoundation

/// One play-through of a clip on one of the two players.
final class Voice {

  // MARK: Lifecycle

  init(id: Int, item: PlayItem, node: AVAudioPlayerNode, startFrame: Int = 0) throws {
    self.id = id
    self.item = item
    self.node = node
    reader = try ClipReader(url: ClipFiles.sound(for: item.clip), loudness: item.clip.loudness)
    reader.seek(to: startFrame)
    self.startFrame = reader.frame
  }

  // MARK: Internal

  enum Progress: Sendable {
    case consumed
    case ended
  }

  /// Recognizes callbacks that belong to an earlier voice.
  let id: Int
  let item: PlayItem
  let node: AVAudioPlayerNode
  let startFrame: Int

  /// Whether the player was told when to start.
  var isStarted = false

  /// Whether the exact time it became audible was reported.
  var isMeasured = false

  var totalFrames: Int {
    reader.totalFrames
  }

  /// The next frame to render and when it is due, or `nil` if the player hasn't rendered yet.
  var rendered: (frame: Int, time: AVAudioTime)? {
    guard
      node.isPlaying,
      let nodeTime = node.lastRenderTime,
      nodeTime.isSampleTimeValid,
      let playerTime = node.playerTime(forNodeTime: nodeTime)
    else { return nil }

    return (startFrame + Int(playerTime.sampleTime), nodeTime)
  }

  var isRunningLow: Bool {
    guard let rendered else { return false }
    return reader.frame < totalFrames && reader.frame - rendered.frame < Self.piece
  }

  /// When the clip ends, on the timeline that both players share.
  var end: AVAudioTime? {
    guard rendered != nil else { return nil }

    let length = AVAudioTime(
      sampleTime: AVAudioFramePosition(totalFrames - startFrame),
      atRate: PlaybackGraph.sampleRate,
    )

    guard let time = node.nodeTime(forPlayerTime: length), time.isSampleTimeValid else { return nil }

    // Without the host time, so that only the exact sample time counts.
    return AVAudioTime(sampleTime: time.sampleTime, atRate: time.sampleRate)
  }

  /// Schedules pieces until enough is waiting. The first piece is short, to start without delay.
  func topUp(onProgress: @escaping @Sendable (Progress) -> Void) throws {
    while queuedPieces < Self.maximumPieces {
      let size = reader.frame == startFrame ? Self.firstPiece : Self.piece
      guard let buffer = try reader.read(size) else { return }
      let isLast = reader.frame >= totalFrames
      node.scheduleBuffer(
        buffer,
        completionCallbackType: isLast ? .dataPlayedBack : .dataConsumed,
      ) {
        onProgress(isLast ? .ended : .consumed)
      }

      queuedPieces += 1
    }
  }

  func pieceConsumed() {
    queuedPieces -= 1
  }

  // MARK: Private

  private static let firstPiece = 4800
  private static let piece = 24000
  private static let maximumPieces = 5

  private let reader: ClipReader
  private var queuedPieces = 0

}
