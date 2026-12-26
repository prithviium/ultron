import AVFoundation
import COrt

/// Jarvis's voice: Supertonic 3, on this Mac. It loads on the first word and leaves memory after two quiet minutes.
@MainActor final class Voice {
  static let folder = URL.applicationSupportDirectory.appending(path: "Jarvis/voice")
  private let engine = AVAudioEngine(), player = AVAudioPlayerNode()
  private let format = AVAudioFormat(standardFormatWithSampleRate: Double(Mouth.rate), channels: 1)!
  private var speaking: Task<Void, Never>?, rest: Task<Void, Never>?
  private let mouth = Mouth(folder: Voice.folder)

  init() { engine.attach(player); engine.connect(player, to: engine.mainMixerNode, format: format) }

  /// Sentence by sentence, so the first words come quickly while the next are being made.
  func say(_ text: String, _ lang: Lang) async {
    stop(); rest?.cancel()
    let parts = Self.sentences(text), mouth = mouth, code = lang == .english ? "en" : "hi"
    let job = Task {
      do {
        try engine.start(); player.play()
        var last: Task<Void, Never>?
        for p in parts {
          let sound = try await mouth.speak(p, lang: code)
          if Task.isCancelled { return }
          let b = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(sound.count))!
          b.frameLength = b.frameCapacity; sound.withUnsafeBufferPointer { b.floatChannelData![0].update(from: $0.baseAddress!, count: sound.count) }
          let node = player
          last = Task { await withCheckedContinuation { c in node.scheduleBuffer(b, completionCallbackType: .dataPlayedBack) { _ in c.resume() } } }
          await Task.yield()
        }
        await last?.value
      } catch { print("voice: \(error)") }
    }
    speaking = job
    await job.value
    rest = Task { try? await Task.sleep(for: .seconds(120)); if !Task.isCancelled { await mouth.unload() } }
  }

  func warm() { rest?.cancel(); Task { await mouth.warm() } }
  func stop() { speaking?.cancel(); speaking = nil; player.stop(); engine.stop() }

  static func sentences(_ t: String) -> [String] {
    var out: [String] = []
    t.enumerateSubstrings(in: t.startIndex..., options: [.bySentences, .localized]) { s, _, _, _ in
      guard let s = s?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
      if let l = out.last, l.count < 12 { out[out.count - 1] = l + " " + s } else { out.append(s) } // "Arre!" alone sounds clipped
    }
    return out
  }
}

/// Text in, 44.1 kHz sound out. Follows Supertonic's reference code (MIT), one sentence at a time.
actor Mouth {
  static let rate = 44100
  private static let chunk = 512 * 6, depth = 24 * 6, steps = 8
  enum Trouble: Error { case engine(String), missing }
  private struct Style: Decodable { struct Part: Decodable { let data: [[[Float]]]; let dims: [Int64] }; let style_ttl, style_dp: Part }
  private struct Kit { let length, text, shape, sound: Model; let letters: [Int64]; let tone, pace: (Tensor) }
  private let folder: URL
  private var kit: Kit?
  init(folder: URL) { self.folder = folder }
  func unload() { kit = nil }
  func warm() { _ = try? load() }

  private func load() throws -> Kit {
    if let kit { return kit }
    let style = try JSONDecoder().decode(Style.self, from: Data(contentsOf: folder.appending(path: "M3.json"))) // voice 2
    func tensor(_ p: Style.Part) -> Tensor { Tensor(floats: p.data.joined().flatMap { $0 }, p.dims) }
    func model(_ n: String) throws -> Model { try Model(folder.appending(path: n + ".onnx").path) }
    let k = try Kit(length: model("duration_predictor"), text: model("text_encoder"), shape: model("vector_estimator"), sound: model("vocoder"),
      letters: JSONDecoder().decode([Int64].self, from: Data(contentsOf: folder.appending(path: "unicode_indexer.json"))), tone: tensor(style.style_ttl), pace: tensor(style.style_dp))
    kit = k; return k
  }

  func speak(_ text: String, lang: String) throws -> [Float] {
    let k = try load()
    let ids = Self.clean(text, lang).unicodeScalars.map { Int($0.value) < k.letters.count ? k.letters[Int($0.value)] : -1 }, n = Int64(ids.count)
    let words = Tensor(ints: ids, [1, n]), mask = Tensor(floats: .init(repeating: 1, count: ids.count), [1, 1, n])
    let seconds = try k.length.run(["text_ids": words, "style_dp": k.pace, "text_mask": mask], "duration")[0] / 1.05
    let meaning = try k.text.run(["text_ids": words, "style_ttl": k.tone, "text_mask": mask], "text_emb")
    let samples = Int(seconds * Float(Self.rate)), long = (samples + Self.chunk - 1) / Self.chunk
    var x = (0..<Self.depth * long).map { _ in sqrt(-2 * log(Float.random(in: 0.0001...1))) * cos(2 * .pi * Float.random(in: 0...1)) }
    let shape: [Int64] = [1, Int64(Self.depth), Int64(long)], all = Tensor(floats: .init(repeating: 1, count: long), [1, 1, Int64(long)])
    let sense = Tensor(floats: meaning, [1, Int64(meaning.count) / n, n])
    for s in 0..<Self.steps {
      try Task.checkCancellation()
      x = try k.shape.run(["noisy_latent": Tensor(floats: x, shape), "text_emb": sense, "style_ttl": k.tone, "latent_mask": all, "text_mask": mask,
        "current_step": Tensor(floats: [Float(s)], [1]), "total_step": Tensor(floats: [Float(Self.steps)], [1])], "denoised_latent")
    }
    return Array(try k.sound.run(["latent": Tensor(floats: x, shape)], "wav_tts").prefix(samples)) + [Float](repeating: 0, count: Self.rate / 6)
  }

  static func clean(_ text: String, _ lang: String) -> String {
    var t = String(String.UnicodeScalarView(text.unicodeScalars.filter { !($0.properties.isEmojiPresentation || (0x2600...0x27BF).contains($0.value) || $0.value == 0xFE0F) }))
    for (a, b) in [("–", "-"), ("—", ", "), ("…", "."), ("“", "\""), ("”", "\""), ("‘", "'"), ("’", "'"), ("।", "."), ("*", ""), ("_", " "), ("#", " "), ("/", " "), ("@", " at ")] { t = t.replacingOccurrences(of: a, with: b) }
    t = t.replacing(#/\s+/#, with: " ").trimmingCharacters(in: .whitespaces)
    if let l = t.last, !".!?;:,'\")".contains(l) { t += "." }
    return "<\(lang)>\(t.decomposedStringWithCompatibilityMapping)</\(lang)>"
  }
}

struct Tensor {
  let floats: [Float], ints: [Int64], shape: [Int64]
  init(floats: [Float], _ s: [Int64]) { self.floats = floats; ints = []; shape = s }
  init(ints: [Int64], _ s: [Int64]) { self.ints = ints; floats = []; shape = s }
}

private final class Model {
  private let raw: UnsafeMutableRawPointer
  init(_ path: String) throws {
    var why = [CChar](repeating: 0, count: 400)
    guard let r = cort_open(path, &why, why.count) else { throw Mouth.Trouble.engine(String(cString: why)) }
    raw = r
  }
  deinit { cort_close(raw) }
  func run(_ inputs: [String: Tensor], _ out: String) throws -> [Float] {
    // ONNX Runtime reads the memory during the call, so names, numbers and shapes are held in place until it is over.
    var held: [UnsafeMutableRawPointer] = []; defer { held.forEach { free($0) } }
    func hold<T>(_ a: [T]) -> UnsafeMutableRawPointer { let n = a.count * MemoryLayout<T>.stride, p = malloc(max(1, n))!; a.withUnsafeBytes { if n > 0 { memcpy(p, $0.baseAddress!, n) } }; held.append(p); return p }
    let given = inputs.map { name, t in
      cort_in(name: hold(Array(name.utf8CString)).assumingMemoryBound(to: CChar.self), data: t.ints.isEmpty ? hold(t.floats) : hold(t.ints), is_int64: t.ints.isEmpty ? 0 : 1, shape: hold(t.shape).assumingMemoryBound(to: Int64.self), rank: Int32(t.shape.count))
    }
    var result: UnsafeMutablePointer<Float>?, count = 0, why = [CChar](repeating: 0, count: 400)
    guard cort_run(raw, given, Int32(given.count), out, &result, &count, &why, why.count) == 0, let result else { throw Mouth.Trouble.engine(String(cString: why)) }
    defer { free(result) }
    return Array(UnsafeBufferPointer(start: result, count: count))
  }
}
