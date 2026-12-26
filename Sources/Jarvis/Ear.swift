import AVFoundation
import Speech

/// Listens from `start` until you go quiet, entirely on this Mac. One pack hears English, Hindi and the mix ("kal gym jaana hai").
@MainActor final class Ear {
  static let locale = Locale(identifier: "mul-IN")
  var people: [String] = [] // the names you are likely to say
  static let names = ["Jarvis", "WhatsApp", "YouTube", "Spotify", "GitHub", "gym", "meeting"]
  private let engine = AVAudioEngine()
  private var analyzer: SpeechAnalyzer?
  private var feed: AsyncStream<AnalyzerInput>.Continuation?
  private var watch: Task<Void, Never>?
  private(set) var listening = false

  enum Trouble: Error { case noMicrophone, noSpeechPack }

  /// Everything slow, done once when Jarvis starts, so that nothing stands between the key and the microphone.
  private var format: AVAudioFormat?
  func prepare() async throws -> AVAudioFormat {
    if let format { return format }
    let words = SpeechTranscriber(locale: Self.locale, preset: .progressiveTranscription)
    if let pack = try await AssetInventory.assetInstallationRequest(supporting: [words]) { try await pack.downloadAndInstall() }
    guard let f = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [words]) else { throw Trouble.noSpeechPack }
    format = f; return f
  }

  /// `open` is called when the microphone really hears you; `heard` gets the words so far; the result is everything said ("" when nothing was).
  func listen(open: @escaping @MainActor () -> Void, level: @escaping @MainActor (Double) -> Void, heard: @escaping @MainActor (String) -> Void, complete: @escaping @MainActor (String) -> Bool) async throws -> String {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? true : await AVCaptureDevice.requestAccess(for: .audio) else { throw Trouble.noMicrophone }
    let format = try await prepare()

    // The microphone first. What you say while the rest gets ready waits in line and is heard too.
    let (inputs, feed) = AsyncStream<AnalyzerInput>.makeStream()
    self.feed = feed
    let mic = engine.inputNode, from = mic.outputFormat(forBus: 0)
    guard from.sampleRate > 0, let convert = AVAudioConverter(from: from, to: format) else { throw Trouble.noMicrophone }
    let quiet = Quiet(), asked = Date(); var first = true
    mic.installTap(onBus: 0, bufferSize: 1024, format: from) { buffer, _ in
      let loud = Self.loudness(buffer)
      quiet.hear(loud)
      Task { @MainActor in if first { first = false; print("ear: open after \(Int(Date().timeIntervalSince(asked) * 1000)) ms"); open() }; level(min(1, loud * 14)) }
      let room = AVAudioFrameCount(Double(buffer.frameLength) * format.sampleRate / from.sampleRate) + 32
      guard let out = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: room) else { return }
      var given = false
      convert.convert(to: out, error: nil) { _, status in
        status.pointee = given ? .noDataNow : .haveData
        defer { given = true }
        return given ? nil : buffer
      }
      if out.frameLength > 0 { feed.yield(AnalyzerInput(buffer: out)) }
    }
    engine.prepare()
    try engine.start()
    listening = true

    let words = SpeechTranscriber(locale: Self.locale, preset: .progressiveTranscription), analyzer = SpeechAnalyzer(modules: [words]), hints = AnalysisContext()
    hints.contextualStrings[.general] = Self.names + people
    try await analyzer.setContext(hints)
    self.analyzer = analyzer
    try await analyzer.start(inputSequence: inputs)
    if !listening { Task { try? await analyzer.finalizeAndFinishThroughEndOfInput() } } // the key was pressed again meanwhile
    watch = Task { [weak self] in
      while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(100)); if quiet.finished { self?.stop(); return } }
    }

    var sure = "", maybe = ""
    for try await r in words.results {
      let text = String(r.text.characters)
      if r.isFinal { sure += text; maybe = "" } else { maybe = text }
      heard((sure + maybe).trimmingCharacters(in: .whitespaces)); quiet.patience = complete(sure + maybe) ? 0.55 : 1.1
    }
    return (sure + maybe).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  /// Closes the microphone at once; `listen` then returns what it heard.
  func stop() {
    guard listening else { return }
    listening = false
    watch?.cancel()
    engine.inputNode.removeTap(onBus: 0)
    engine.stop()
    feed?.finish()
    let a = analyzer
    Task { try? await a?.finalizeAndFinishThroughEndOfInput() }
  }

  private nonisolated static func loudness(_ b: AVAudioPCMBuffer) -> Double {
    guard let p = b.floatChannelData?[0], b.frameLength > 0 else { return 0 }
    var sum: Float = 0
    for i in 0..<Int(b.frameLength) { sum += p[i] * p[i] }
    return Double((sum / Float(b.frameLength)).squareRoot())
  }
}

/// Knows when you have finished: 1.1 s of quiet after talking, half that after a complete order,, or 7 s without a word. "Quiet" is judged against your own voice.
final class Quiet: @unchecked Sendable {
  private let lock = NSLock()
  private var began: Date, last: Date?, voice = 0.0, floor = 0.002, loudFor = 0
  private let now: () -> Date
  /// How long a silence means you are done: short when what you said is already a whole order ("volume kam karo").
  var patience: Double { get { lock.withLock { wait } } set { lock.withLock { wait = newValue } } }
  private var wait = 1.1
  init(now: @escaping () -> Date = Date.init) { self.now = now; began = now() }
  func hear(_ level: Double) {
    lock.withLock {
      floor = min(level, floor * 1.01 + 0.00005)
      voice = max(level, voice * 0.99)
      if level > max(0.006, floor * 3, voice * 0.22) { loudFor += 1; if loudFor >= 3 { last = now() } } else { loudFor = 0 }
    }
  }
  var finished: Bool {
    lock.withLock { let t = now(); return last.map { t.timeIntervalSince($0) > wait } ?? (t.timeIntervalSince(began) > 7) || t.timeIntervalSince(began) > 60 }
  }
}
