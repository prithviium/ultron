import Foundation
import MLX
import MLXNN

/// Sound in, words out: Qwen3-ASR 1.7B (Apache 2.0), on this Mac. Follows the reference code of mlx-qwen3-asr (Apache 2.0).
/// It hears Hindi, English and the mix, and listens for the names it is given.
actor Hear {
  static let folder = URL.applicationSupportDirectory.appending(path: "Jarvis/hearing")
  static var here: Bool { FileManager.default.fileExists(atPath: folder.appending(path: "model.safetensors").path) }
  private var bits = 4 // read from the model itself
  private var w: [String: MLXArray] = [:], letters: [Int: String] = [:], ids: [String: Int] = [:], ranks: [String: Int] = [:]
  private static let bytes: [Character: UInt8] = { // the tokenizer writes every byte as a printable letter
    var own = Array(33...126) + Array(161...172) + Array(174...255), map: [Character: UInt8] = [:]; for b in own { map[Character(UnicodeScalar(b)!)] = UInt8(b) }
    var n = 0; for b in 0..<256 where !own.contains(b) { map[Character(UnicodeScalar(256 + n)!)] = UInt8(b); n += 1 }; own = []; return map
  }()
  private static let toLetter = Dictionary(uniqueKeysWithValues: bytes.map { ($0.value, $0.key) })

  func load(from dir: URL = Hear.folder) throws {
    idle.again(); guard w.isEmpty else { return }
    ids = try JSONDecoder().decode([String: Int].self, from: Data(contentsOf: dir.appending(path: "vocab.json"))); letters = Dictionary(uniqueKeysWithValues: ids.map { ($0.value, $0.key) })
    for (i, l) in try String(contentsOf: dir.appending(path: "merges.txt"), encoding: .utf8).split(separator: "\n").enumerated() where !l.hasPrefix("#version") { ranks[String(l)] = i }
    Memory.cacheLimit = 200 << 20 // scratch space; without a limit it grows by gigabytes and the whole Mac slows down
    w = try loadArrays(url: dir.appending(path: "model.safetensors")); bits = w["model.embed_tokens.weight"]!.dim(1) / 64
    // The ear's own part comes at full size; at 8 bits it hears the same and takes half the room.
    for k in w.keys.filter({ $0.hasPrefix("audio_tower.layers.") && $0.hasSuffix(".weight") && w[$0]!.ndim == 2 }) { let q = quantized(w[k]!, groupSize: 64, bits: 8), n = String(k.dropLast(7)); w[k] = q.wq; w[n + ".scales"] = q.scales; w[n + ".offsets"] = q.biases; eval(q.wq, q.scales, q.biases!) }
    eval(Array(w.values)); Memory.clearCache()
    _ = try? text([Float](repeating: 0.001, count: 16000), names: []) // the first run prepares the graphics chip
  }
  private lazy var idle = Idle { [weak self] in await self?.unload() }
  private func unload() { w = [:]; Memory.clearCache() }

  /// samples: one voice, 16,000 a second. When it is unsure it can recite the names it was given instead of listening: then it listens again without them.
  func text(_ samples: [Float], names: [String]) throws -> String {
    let t = try write(samples, names: names); return Self.recites(t, names) ? try write(samples, names: []) : t
  }
  static func recites(_ t: String, _ names: [String]) -> Bool {
    let low = t.lowercased(); return zip(names, zip(names.dropFirst(), names.dropFirst(2))).contains { low.contains("\($0), \($1.0), \($1.1)".lowercased()) }
  }
  private func write(_ samples: [Float], names: [String]) throws -> String {
    try load(); guard samples.count > 3200 else { return "" }
    let sound = encode(mel(samples)), n = sound.dim(0)
    let prompt = [151644, 8948, 198] + tokens(names.joined(separator: ", ")) + [151645, 198, 151644, 872, 198, 151669], end = [151670, 151645, 198, 151644, 77091, 198]
    var cache = [(MLXArray, MLXArray)?](repeating: nil, count: 28), out: [Int] = []
    // Left alone it now and then takes Hindi for Bengali or Thai. It may choose between Hindi and English, nothing else.
    var logits = think(concatenated([embed(prompt), sound.expandedDimensions(axis: 0), embed(end + [11528])], axis: 1), &cache)
    let hindi = 43980, english = 6364, tongue = logits[0, -1, hindi].item(Float.self) > logits[0, -1, english].item(Float.self) ? hindi : english
    logits = think(embed([tongue, 151704]), &cache)
    let most = 24 + Int(Double(n) * 1.2) // a voice cannot say more than this, so it cannot run on
    while out.count < most {
      let t = argMax(logits[0, -1], axis: -1).item(Int.self); if t == 151645 || t == 151643 { break }
      out.append(t); logits = think(embed([t]), &cache)
    }
    // First comes the language it heard, then a mark, then the words.
    let words = out.lastIndex(of: 151704).map { out[($0 + 1)...] } ?? out[...]
    return String(decoding: words.flatMap { (letters[$0] ?? "").compactMap { Self.bytes[$0] } }, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  // MARK: Sound to picture

  private static let bank: MLXArray = { // 128 mel bands, the usual (Slaney) shape
    func hz(_ m: Double) -> Double { m < 15 ? m * 200 / 3 : 1000 * exp((m - 15) * log(6.4) / 27) }
    let top = 15 + log(8.0) * 27 / log(6.4), edge = (0..<130).map { hz(Double($0) * top / 129) }
    return MLXArray((0..<128).flatMap { b in (0..<201).map { f -> Float in let x = Double(f) * 40, l = edge[b], c = edge[b + 1], r = edge[b + 2]; return Float(max(0, min((x - l) / (c - l), (r - x) / (r - c))) * 2 / (r - l)) } }, [128, 201])
  }()
  private static let hann = MLXArray((0..<400).map { Float(0.5 - 0.5 * cos(2 * Double.pi * Double($0) / 400)) })
  private func mel(_ s: [Float]) -> MLXArray {
    let x = Array(s[1...200].reversed()) + s + Array(s[(s.count - 201)..<(s.count - 1)].reversed()), frames = 1 + (x.count - 400) / 160
    let power = square(abs(MLXFFT.rfft(asStrided(MLXArray(x), [frames, 400], strides: [160, 1]) * Self.hann)))
    var m = log10(maximum(matmul(Self.bank, power.transposed()), 1e-10))[0..., 0..<(frames - 1)]
    m = (maximum(m, m.max() - 8) + 4) / 4; return m.asType(.bfloat16)
  }

  // MARK: The ear: three looks at the picture, 24 layers

  private func line(_ x: MLXArray, _ k: String) -> MLXArray {
    let y = w[k + ".scales"].map { quantizedMM(x, w[k + ".weight"]!, scales: $0, biases: w[k + ".offsets"], transpose: true, groupSize: 64, bits: 8) } ?? matmul(x, w[k + ".weight"]!.transposed()); return w[k + ".bias"].map { y + $0 } ?? y }
  private func norm(_ x: MLXArray, _ k: String) -> MLXArray { MLXFast.layerNorm(x, weight: w[k + ".weight"]!, bias: w[k + ".bias"]!, eps: 1e-5) }
  private static let place: MLXArray = { let i = exp(MLXArray(0..<512).asType(.float32) * Float(-log(10000.0) / 511)), t = MLXArray(0..<13).asType(.float32).expandedDimensions(axis: 1) * i; return concatenated([sin(t), cos(t)], axis: -1).asType(.bfloat16) }()
  private func encode(_ mel: MLXArray) -> MLXArray {
    let total = mel.dim(1), parts = (total + 99) / 100, a = "audio_tower."
    var x = padded(mel, widths: [0, .init((0, parts * 100 - total))]).reshaped(128, parts, 100).transposed(1, 0, 2).expandedDimensions(axis: 3) // one second at a time
    for i in 1...3 { x = gelu(conv2d(x, w[a + "conv2d\(i).weight"]!, stride: 2, padding: 1) + w[a + "conv2d\(i).bias"]!) }
    x = line(x.transposed(0, 2, 3, 1).reshaped(parts, 13, -1), a + "conv_out") + Self.place
    let last = total - (parts - 1) * 100; x = x.reshaped(1, parts * 13, -1)[0..., 0..<((parts - 1) * 13 + (last + 7) / 8)]
    var done: [MLXArray] = [] // eight seconds see each other
    for from in stride(from: 0, to: x.dim(1), by: 104) {
      var h = x[0..., from..<min(from + 104, x.dim(1))]; let l = h.dim(1)
      for i in 0..<24 {
        let k = a + "layers.\(i).", y = norm(h, k + "self_attn_layer_norm")
        func heads(_ n: String) -> MLXArray { line(y, k + "self_attn." + n).reshaped(1, l, 16, 64).transposed(0, 2, 1, 3) }
        h = h + line(MLXFast.scaledDotProductAttention(queries: heads("q_proj"), keys: heads("k_proj"), values: heads("v_proj"), scale: 0.125, mask: .none).transposed(0, 2, 1, 3).reshaped(1, l, 1024), k + "self_attn.out_proj")
        h = h + line(gelu(line(norm(h, k + "final_layer_norm"), k + "fc1")), k + "fc2")
      }
      done.append(h)
    }
    return line(gelu(line(norm(concatenated(done, axis: 1), a + "ln_post"), a + "proj1")), a + "proj2")[0]
  }

  // MARK: The writer: 28 layers

  private func small(_ x: MLXArray, _ k: String) -> MLXArray { quantizedMM(x, w[k + ".weight"]!, scales: w[k + ".scales"]!, biases: w[k + ".biases"]!, transpose: true, groupSize: 64, bits: bits) }
  private func rms(_ x: MLXArray, _ k: String) -> MLXArray { MLXFast.rmsNorm(x, weight: w[k + ".weight"]!, eps: 1e-6) }
  private func embed(_ t: [Int]) -> MLXArray {
    let i = MLXArray(t), k = "model.embed_tokens."
    return dequantized(w[k + "weight"]![i], scales: w[k + "scales"]![i], biases: w[k + "biases"]![i], groupSize: 64, bits: bits).expandedDimensions(axis: 0)
  }
  private func think(_ x: MLXArray, _ cache: inout [(MLXArray, MLXArray)?]) -> MLXArray {
    var h = x; let l = x.dim(1), past = cache[0]?.0.dim(2) ?? 0
    for i in 0..<28 {
      let k = "model.layers.\(i).", y = rms(h, k + "input_layernorm")
      func heads(_ n: String, _ c: Int) -> MLXArray { small(y, k + "self_attn." + n).reshaped(1, l, c, 128) }
      func turn(_ v: MLXArray) -> MLXArray { MLXFast.RoPE(v.transposed(0, 2, 1, 3), dimensions: 128, traditional: false, base: 1_000_000, scale: 1, offset: past) }
      let q = turn(rms(heads("q_proj", 16), k + "self_attn.q_norm")); var key = turn(rms(heads("k_proj", 8), k + "self_attn.k_norm")), val = heads("v_proj", 8).transposed(0, 2, 1, 3)
      if let c = cache[i] { key = concatenated([c.0, key], axis: 2); val = concatenated([c.1, val], axis: 2) }; cache[i] = (key, val)
      h = h + small(MLXFast.scaledDotProductAttention(queries: q, keys: key, values: val, scale: 1 / Float(128).squareRoot(), mask: l > 1 ? .causal : .none).transposed(0, 2, 1, 3).reshaped(1, l, 2048), k + "self_attn.o_proj")
      let z = rms(h, k + "post_attention_layernorm"); h = h + small(silu(small(z, k + "mlp.gate_proj")) * small(z, k + "mlp.up_proj"), k + "mlp.down_proj")
    }
    return small(rms(h[0..., (-1)...], "model.norm"), "model.embed_tokens")
  }

  // MARK: Words to numbers, for the names

  private func tokens(_ t: String) -> [Int] {
    t.matches(of: #/ ?\p{L}+| ?\p{N}| ?[^\s\p{L}\p{N}]+|\s+/#).flatMap { m -> [Int] in
      var p = m.0.utf8.map { String(Self.toLetter[$0]!) }
      while p.count > 1, let best = (0..<(p.count - 1)).min(by: { ranks[p[$0] + " " + p[$0 + 1]] ?? .max < ranks[p[$1] + " " + p[$1 + 1]] ?? .max }), ranks[p[best] + " " + p[best + 1]] != nil { p[best] += p.remove(at: best + 1) }
      return p.compactMap { ids[$0] }
    }
  }
}
