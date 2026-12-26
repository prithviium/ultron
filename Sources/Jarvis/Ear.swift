import AVFoundation
import Speech

/// Listens from `start` until you go quiet, entirely on this Mac. One pack hears English, Hindi and the mix ("kal gym jaana hai").
@MainActor final class Ear {
  static let locale = Locale(identifier: "mul-IN")
  var people: [String] = [] // the names you are likely to say: contacts, apps, sites
  let hear = Hear() // the better ear, when its model is there; Apple's shows the words while you speak and is the spare
  var calm = false // you are dictating a message: people stop to think
  /// How long a silence means you are done. After "search for" or "and" something is still to come.
  private func patience(_ t: String, whole: Bool, _ usual: Double) -> Double { calm || t.contains(#/(?i)\b(?:for|of|the|and|an?|my|with|ki|aur)\W*$/#) ? 1.6 : whole ? 0.5 : usual }
  static let names = ["Jarvis", "WhatsApp", "YouTube", "Spotify", "GitHub", "gym", "meeting"]
  private let engine = AVAudioEngine()
  private var analyzer: SpeechAnalyzer?
  private var feed: AsyncStream<AnalyzerInput>.Continuation?
  private var watch: Task<Void, Never>?
  private(set) var listening = false
  private(set) var lastWord: Date? // when you stopped speaking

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
  func listen(open: @escaping @MainActor () -> Void, level: @escaping @MainActor (Double) -> Void, heard: @escaping @MainActor (String) -> Void, complete: @escaping @MainActor (String) -> Bool, early: @escaping @MainActor (String) -> Void, from recording: AVAudioFile? = nil) async throws -> String {
    guard recording != nil || AVCaptureDevice.authorizationStatus(for: .audio) == .authorized ? true : await AVCaptureDevice.requestAccess(for: .audio) else { throw Trouble.noMicrophone }
    let format = try await prepare()

    // The microphone first. What you say while the rest gets ready waits in line and is heard too.
    let (inputs, feed) = AsyncStream<AnalyzerInput>.makeStream()
    self.feed = feed
    let mic = recording == nil ? engine.inputNode : nil, from = recording?.processingFormat ?? mic!.outputFormat(forBus: 0)
    guard from.sampleRate > 0, let convert = AVAudioConverter(from: from, to: format) else { throw Trouble.noMicrophone }
    let quiet = Quiet(), asked = Date(), tape = Tape(from: from), names = Array((Self.names + people).prefix(70)); var first = true; if calm { quiet.patience = 1.6 }
    let take: @Sendable (AVAudioPCMBuffer) -> Void = { buffer in
      let loud = Self.loudness(buffer)
      quiet.hear(loud); tape.add(buffer)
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
    if let mic { mic.installTap(onBus: 0, bufferSize: 1024, format: from) { b, _ in take(b) }; engine.prepare(); try engine.start() }
    else if let recording { // for tests: a recording at the speed it was spoken, then silence
      Task.detached {
        let n = AVAudioFrameCount(from.sampleRate / 40)
        for i in 0..<400 { let b = AVAudioPCMBuffer(pcmFormat: from, frameCapacity: n)!; if recording.framePosition < recording.length { try? recording.read(into: b, frameCount: n) } else { b.frameLength = n; for k in 0..<Int(n) { b.floatChannelData![0][k] = Float.random(in: -0.0008...0.0008) } }; take(b); _ = i; try? await Task.sleep(for: .milliseconds(25)) }
      }
    }
    listening = true

    let words = SpeechTranscriber(locale: Self.locale, preset: .progressiveTranscription), analyzer = SpeechAnalyzer(modules: [words]), hints = AnalysisContext()
    hints.contextualStrings[.general] = Self.names + people
    try await analyzer.setContext(hints)
    self.analyzer = analyzer
    try await analyzer.start(inputSequence: inputs)
    if !listening { Task { try? await analyzer.finalizeAndFinishThroughEndOfInput() } } // the key was pressed again meanwhile
    // In the pause after your last word he already works out what was said. Speak on, and that is thrown away and done again.
    var draft: (upTo: Date, job: Task<String, Never>)?
    let better = Hear.here, hear = hear
    func write() -> Task<String, Never> { let sound = tape.sound; return Task { Mend.words((try? await hear.text(sound, names: names)) ?? "", names: names + self.people) } }
    watch = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(40))
        if better, let last = quiet.lastWord, Date().timeIntervalSince(last) > 0.28, draft?.upTo != last {
          let job = write(); draft = (last, job)
          Task { let t = await job.value; if !t.isEmpty, quiet.lastWord == last { heard(t); quiet.patience = self?.patience(t, whole: complete(t), 0.9) ?? 0.9; early(t) } }
        }
        if quiet.finished { self?.stop(); return }
      }
    }

    // Apple's words come while you speak: they are shown, and are the spare when the better ear is not there.
    let spare = Task { () async throws -> String in
      var sure = "", maybe = ""
      for try await r in words.results {
        let text = String(r.text.characters)
        if r.isFinal { sure += text; maybe = "" } else { maybe = text }
        if better, let last = quiet.lastWord, draft?.upTo == last { continue } // the better ear has spoken
        heard((sure + maybe).trimmingCharacters(in: .whitespaces)); quiet.patience = self.patience(sure + maybe, whole: complete(sure + maybe), better ? 0.9 : 1.1)
      }
      return Mend.words((sure + maybe).trimmingCharacters(in: .whitespacesAndNewlines), names: names + people)
    }
    guard better else { return try await spare.value }
    while listening { try await Task.sleep(for: .milliseconds(15)) }
    guard let last = quiet.lastWord else { spare.cancel(); return "" }
    lastWord = last; let said = await (draft?.upTo == last ? draft!.job : write()).value
    if said.isEmpty { return try await spare.value }
    spare.cancel(); return said
  }

  /// Closes the microphone at once; `listen` then returns what it heard.
  func stop() {
    guard listening else { return }
    listening = false
    watch?.cancel()
    if engine.isRunning { engine.inputNode.removeTap(onBus: 0); engine.stop() }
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

/// What the microphone heard, at 16,000 samples a second, only in memory and only until he has understood it.
final class Tape: @unchecked Sendable {
  private let lock = NSLock(), convert: AVAudioConverter?, to = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: 16000, channels: 1, interleaved: false)!, rate: Double
  private var all: [Float] = []
  init(from: AVAudioFormat) { convert = AVAudioConverter(from: from, to: to); rate = from.sampleRate }
  func add(_ b: AVAudioPCMBuffer) {
    guard let convert, let out = AVAudioPCMBuffer(pcmFormat: to, frameCapacity: AVAudioFrameCount(Double(b.frameLength) * 16000 / rate) + 32) else { return }
    var given = false; convert.convert(to: out, error: nil) { _, s in s.pointee = given ? .noDataNow : .haveData; defer { given = true }; return given ? nil : b }
    if let p = out.floatChannelData?[0] { lock.withLock { all += UnsafeBufferPointer(start: p, count: Int(out.frameLength)) } }
  }
  var sound: [Float] { lock.withLock { all } }
}

/// Knows when you have finished: 1.1 s of quiet after talking, half that after a complete order,, or 7 s without a word. "Quiet" is judged against your own voice.
final class Quiet: @unchecked Sendable {
  private let lock = NSLock()
  private var began: Date, last: Date?, voice = 0.0, floor = 0.002, loudFor = 0
  private let now: () -> Date
  /// How long a silence means you are done: short when what you said is already a whole order ("volume kam karo").
  var patience: Double { get { lock.withLock { wait } } set { lock.withLock { wait = newValue } } }
  private var wait = 1.1
  var lastWord: Date? { lock.withLock { last } }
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
