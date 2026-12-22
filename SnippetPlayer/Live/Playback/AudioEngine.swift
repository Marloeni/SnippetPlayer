import AVFoundation
import os

// MARK: - PlaybackAnchor

/// Ties a position in the clip to the moment it is heard.
struct PlaybackAnchor: Equatable, Sendable {
  static var now: TimeInterval {
    AVAudioTime.seconds(forHostTime: mach_absolute_time())
  }

  var position: TimeInterval

  /// In seconds of the system's host clock.
  var hostTime: TimeInterval
  var isAdvancing: Bool

  var clock: PlaybackClock {
    PlaybackClock(
      position: position,
      date: Date(timeIntervalSinceNow: hostTime - Self.now),
      isAdvancing: isAdvancing,
    )
  }

  func position(at hostTime: TimeInterval) -> TimeInterval {
    isAdvancing ? position + max(0, hostTime - self.hostTime) : position
  }
}

// MARK: - AudioEngine

/// Makes the sound. It follows the latest ``PlaybackIntent`` and reports what is heard.
///
/// Starting audio hardware can block for a moment, so the actor has its own queue and never waits on
/// the main thread or on Swift's shared threads.
actor AudioEngine {

  // MARK: Lifecycle

  init(isOffline: Bool = false) {
    self.isOffline = isOffline
  }

  // MARK: Internal

  nonisolated let events = Broadcast<PlaybackEvent>()

  /// What the moving picture should show.
  nonisolated let video = Broadcast<VideoTarget?>()

  nonisolated var unownedExecutor: UnownedSerialExecutor {
    queue.asUnownedSerialExecutor()
  }

  func apply(_ intent: PlaybackIntent, sequence: Int) {
    let isNew = sequence > appliedSequence
    if isNew {
      appliedSequence = sequence
      latestIntent = intent
    }

    // Even an outdated pause shows that the reducer knows about the stop.
    let endsWait = waitsForPause && !intent.isPlaying
    if endsWait {
      waitsForPause = false
    }

    if isNew || endsWait {
      follow(latestIntent)
    }
  }

  /// Seeks have their own sequence: one that overtakes the intent loading its clip must not make
  /// that intent look outdated.
  func seek(_ ref: PlayRef, to position: TimeInterval, sequence: Int) {
    guard sequence > seekSequence else { return }
    seekSequence = sequence

    guard ref == current?.ref else {
      if ref.number > current?.ref.number ?? -1 {
        earlySeek = (ref, position)
      }

      return
    }

    let target = Int((max(0, position.isFinite ? position : 0) * PlaybackGraph.sampleRate).rounded())
    if isPlaying {
      play(from: target)
    } else {
      frame = min(target, max(0, Int((current?.clip.duration ?? 0) * PlaybackGraph.sampleRate)))
      report(PlaybackAnchor(position: seconds(frame), hostTime: PlaybackAnchor.now, isAdvancing: false))
    }
  }

  func handle(_ event: AudioSessionEvent) {
    switch event {
    case .interruptionBegan:
      stopUnasked()
      events.send(.interruptionBegan)

    case .interruptionEnded(let shouldResume):
      events.send(.interruptionEnded(shouldResume: shouldResume))

    case .outputDisconnected:
      stopUnasked()
      events.send(.outputDisconnected)

    case .configurationChanged(let engine):
      guard let graph, engine == ObjectIdentifier(graph.engine) else { return }
      restartSoon()

    case .mediaServicesReset:
      frame = audibleFrame
      voice = nil
      preloaded = nil
      graph = nil
      isSessionConfigured = false
      restartSoon()
    }
  }

  /// Offline only: renders the next frames per channel, fewer if playback stops.
  func render(_ count: Int) async throws -> [[Float]] {
    guard let graph, graph.isOffline, let format = PlaybackGraph.format else { return [] }
    var result = [[Float]](repeating: [], count: Int(format.channelCount))
    while result[0].count < count, graph.engine.isRunning {
      let size = AVAudioFrameCount(min(512, count - result[0].count))
      guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: size) else { break }
      _ = try graph.engine.renderOffline(size, to: buffer)
      guard let channels = buffer.floatChannelData, buffer.frameLength > 0 else { break }

      for index in result.indices {
        result[index] += UnsafeBufferPointer(start: channels[index], count: Int(buffer.frameLength))
      }

      if let voice {
        startNext(after: voice.id)

        if let rendered = voice.rendered, rendered.frame >= voice.totalFrames {
          ended(voice.id)
        }
      }

      // Without hardware nothing sets the pace, so wait for the refill.
      while voice?.isRunningLow == true {
        try await Task.sleep(for: .milliseconds(1))
      }
    }

    return result
  }

  // MARK: Private

  /// Closer to the end than this, the preloaded clip can't be replaced in time and is heard anyway.
  private static let exchangeMargin: TimeInterval = 0.25

  private static let logger = Logger(subsystem: "SnippetPlayer", category: "AudioEngine")

  private let queue = DispatchSerialQueue(label: "AudioEngine", qos: .userInitiated)
  private let isOffline: Bool
  private var observer: AudioSessionObserver?

  private var graph: PlaybackGraph?
  private var isSessionConfigured = false
  private var appliedSequence = Int.min
  private var latestIntent = PlaybackIntent()
  private var waitsForPause = false
  private var seekSequence = Int.min
  private var earlySeek: (ref: PlayRef, position: TimeInterval)?

  private var current: PlayItem?

  /// The newest wish. Just before the end, another clip may already be preloaded.
  private var next: PlayItem?
  private var isPlaying = false
  private var showsVideo = false

  /// Where the current clip continues when it isn't playing.
  private var frame = 0

  /// Exist only while playing.
  private var voice: Voice?
  private var preloaded: Voice?
  private var voiceCount = 0
  private var anchor = PlaybackAnchor(position: 0, hostTime: 0, isAdvancing: false)

  private var state: EngineState {
    EngineState(current: current?.ref, next: next?.ref, isPlaying: isPlaying)
  }

  private var isTooLateToExchange: Bool {
    guard preloaded != nil, let voice, let rendered = voice.rendered else { return false }
    return seconds(voice.totalFrames - rendered.frame) < Self.exchangeMargin
  }

  /// The position that is heard right now.
  private var audibleFrame: Int {
    guard isPlaying, let voice else { return frame }
    let position = measuredAnchor(of: voice)?.position(at: PlaybackAnchor.now) ?? anchor.position(at: PlaybackAnchor.now)
    return min(max(voice.startFrame, Int(position * PlaybackGraph.sampleRate)), voice.totalFrames)
  }

  private var outputLatency: TimeInterval {
    isOffline ? 0 : AVAudioSession.sharedInstance().outputLatency
  }

  private func seconds(_ frames: Int) -> TimeInterval {
    Double(frames) / PlaybackGraph.sampleRate
  }

  private func measuredAnchor(of voice: Voice) -> PlaybackAnchor? {
    guard let rendered = voice.rendered, rendered.time.isHostTimeValid, graph?.engine.isRunning == true else {
      return nil
    }

    // Negative while the start is still ahead.
    let position = seconds(rendered.frame - voice.startFrame)
    let hostTime = AVAudioTime.seconds(forHostTime: rendered.time.hostTime) + outputLatency
    return PlaybackAnchor(
      position: seconds(voice.startFrame) + max(0, position),
      hostTime: hostTime + max(0, -position),
      isAdvancing: true,
    )
  }

  private func follow(_ intent: PlaybackIntent) {
    var intent = intent
    intent.isPlaying = intent.isPlaying && !waitsForPause
    showsVideo = intent.showsVideo

    for step in EnginePlan.steps(from: state, to: intent) {
      switch step {
      case .unload:
        unload()

      case .load(let item, let next, let isPlaying):
        load(item, next: next, isPlaying: isPlaying)

      case .setNext(let item):
        next = item

        if isPlaying, !isTooLateToExchange {
          preloadNext()
        }

      case .setPlaying(true):
        play(from: frame)

      case .setPlaying(false):
        halt()
      }
    }

    sendVideo()
  }

  private func load(_ item: PlayItem, next: PlayItem?, isPlaying: Bool) {
    stopVoices()
    current = item
    self.next = next
    frame = 0

    if let seek = earlySeek, seek.ref == item.ref {
      frame = Int(max(0, seek.position) * PlaybackGraph.sampleRate)
    }

    earlySeek = nil

    if isPlaying {
      play(from: frame)
    } else {
      rest()
    }
  }

  private func unload() {
    stopVoices()
    current = nil
    next = nil
    frame = 0
    isPlaying = false
    anchor = PlaybackAnchor(position: 0, hostTime: 0, isAdvancing: false)
    graph?.engine.pause()
  }

  /// The one way playback starts: play, resume, seek, skip and recovery all end up here.
  private func play(from startFrame: Int) {
    guard let current else { return }
    stopVoices()
    frame = startFrame

    do {
      let graph = try graph ?? makeGraph()
      let voice = try makeVoice(current, node: graph.players.0, startFrame: startFrame)
      try topUp(voice)
      try activateSession()
      try graph.start()
      try voice.node.playAudio()
      voice.isStarted = true
      self.voice = voice
      frame = voice.startFrame
      isPlaying = true
    } catch {
      Self.logger.error("Starting failed: \(error)")
      stopVoices()
      fail(current.ref)
      return
    }

    report(
      PlaybackAnchor(
        position: seconds(frame),
        hostTime: PlaybackAnchor.now + outputLatency + (isOffline ? 0 : AVAudioSession.sharedInstance().ioBufferDuration),
        isAdvancing: true,
      )
    )

    preloadNext()
  }

  /// Stops the sound but keeps the clip and its position.
  private func halt() {
    guard isPlaying else { return }
    frame = audibleFrame
    stopVoices()
    rest()
  }

  /// Stops for a reason the reducer doesn't know yet. It answers with a pause. Until then, intents to
  /// play are older than the stop and must not bring the sound back, for example on the speaker.
  private func stopUnasked() {
    // Otherwise there may be nothing to pause, and so no answer to wait for.
    guard isPlaying else { return }
    waitsForPause = true
    halt()
  }

  private func rest() {
    isPlaying = false
    graph?.engine.pause()
    report(PlaybackAnchor(position: seconds(frame), hostTime: PlaybackAnchor.now, isAdvancing: false))
  }

  private func fail(_ ref: PlayRef) {
    isPlaying = false
    graph?.engine.pause()
    report(PlaybackAnchor(position: seconds(frame), hostTime: PlaybackAnchor.now, isAdvancing: false))
    events.send(.failed(ref))
  }

  private func stopVoices() {
    voice = nil
    preloaded = nil
    graph?.silence()
  }

  private func makeGraph() throws -> PlaybackGraph {
    let graph = try PlaybackGraph(isOffline: isOffline)
    self.graph = graph

    if observer == nil, !isOffline {
      observer = AudioSessionObserver { [weak self] event in
        Task { await self?.handle(event) }
      }
    }

    return graph
  }

  private func activateSession() throws {
    guard !isOffline, graph?.engine.isRunning != true else { return }
    let session = AVAudioSession.sharedInstance()
    if !isSessionConfigured {
      try session.setCategory(.playback)
      isSessionConfigured = true
    }

    try session.setActive(true)
  }

  private func makeVoice(_ item: PlayItem, node: AVAudioPlayerNode, startFrame: Int = 0) throws -> Voice {
    voiceCount += 1
    return try Voice(id: voiceCount, item: item, node: node, startFrame: startFrame)
  }

  private func topUp(_ voice: Voice) throws {
    let id = voice.id
    try voice.topUp { [weak self] progress in
      // Not directly: stopping a player inside its callback would deadlock.
      Task { await self?.progressed(id, progress) }
    }
  }

  private func progressed(_ id: Int, _ progress: Voice.Progress) {
    switch progress {
    case .ended:
      ended(id)

    case .consumed:
      guard let voice = [voice, preloaded].compactMap(\.self).first(where: { $0.id == id }) else { return }
      voice.pieceConsumed()

      do {
        try topUp(voice)
      } catch {
        Self.logger.error("Reading failed: \(error)")
        guard voice === self.voice else { return }
        frame = audibleFrame
        stopVoices()
        fail(voice.item.ref)
      }
    }
  }

  private func preloadNext() {
    guard let graph, let voice else { return }
    preloaded?.node.stop()
    preloaded = nil
    guard let next else { return }

    do {
      let node = voice.node === graph.players.0 ? graph.players.1 : graph.players.0
      let preloaded = try makeVoice(next, node: node)
      try topUp(preloaded)
      self.preloaded = preloaded
    } catch {
      // Reported when it is its turn. See `ended`.
      Self.logger.error("Preparing the next clip failed: \(error)")
    }

    startNext(after: voice.id)
  }

  /// Tells the other player to start at the exact end of the current clip. The end is unknown until
  /// the current player has rendered something, so this may take several attempts.
  private func startNext(after id: Int) {
    guard isPlaying, let voice, voice.id == id else { return }

    guard let end = voice.end else {
      if !isOffline {
        Task { [weak self] in
          try? await Task.sleep(for: .milliseconds(10))
          await self?.startNext(after: id)
        }
      }

      return
    }

    if let measured = measuredAnchor(of: voice), !voice.isMeasured {
      voice.isMeasured = true
      report(measured)
    }

    guard let preloaded, !preloaded.isStarted else { return }

    do {
      try preloaded.node.playAudio(at: end)
      preloaded.isStarted = true
    } catch {
      Self.logger.error("Starting the next clip failed: \(error)")
    }
  }

  /// The current clip was heard to its end.
  private func ended(_ id: Int) {
    guard isPlaying, let voice, voice.id == id else { return }

    let started = preloaded?.isStarted == true ? preloaded : nil

    guard let following = started?.item ?? next else {
      frame = 0
      stopVoices()
      isPlaying = false
      graph?.engine.pause()
      events.send(.finished(voice.item.ref))
      report(PlaybackAnchor(position: 0, hostTime: PlaybackAnchor.now, isAdvancing: false))
      return
    }

    current = following
    next = nil
    frame = 0
    events.send(.advanced(following.ref))

    guard let started else {
      // Preparing it failed or took too long.
      play(from: 0)
      return
    }

    started.isMeasured = true
    self.voice = started
    preloaded = nil
    voice.node.stop()

    report(
      measuredAnchor(of: started)
        ?? PlaybackAnchor(position: 0, hostTime: PlaybackAnchor.now, isAdvancing: true)
    )
  }

  /// Waits a little, because losing headphones also changes the configuration, and then playback
  /// must stop instead of continuing on the speaker.
  private func restartSoon() {
    guard isPlaying, let current else { return }
    frame = audibleFrame
    voiceCount += 1
    let id = voiceCount
    stopVoices()
    report(PlaybackAnchor(position: seconds(frame), hostTime: PlaybackAnchor.now, isAdvancing: false))

    Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(250))
      await self?.restart(current.ref, ifUnchangedSince: id)
    }
  }

  private func restart(_ ref: PlayRef, ifUnchangedSince id: Int) {
    guard isPlaying, current?.ref == ref, voiceCount == id else { return }
    play(from: frame)
  }

  private func report(_ anchor: PlaybackAnchor) {
    self.anchor = anchor
    guard let current else { return }
    events.send(.clock(current.ref, anchor.clock))
    sendVideo()
  }

  private func sendVideo() {
    guard showsVideo, let current, current.clip.kind == .video else {
      video.send(nil)
      return
    }

    video.send(VideoTarget(clip: current.clip, anchor: anchor))
  }

}
