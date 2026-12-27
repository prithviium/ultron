import Foundation

/// Optional: much bigger open models (gpt-oss 120B, with Qwen 3.8 27B behind it) on Groq's free servers, for chat and questions about the world. It needs your own key
/// (./groqkey.sh). Everything else, and everything when this gives nothing back, is thought about on this Mac.
actor Cloud {
  static let file = URL.applicationSupportDirectory.appending(path: "Jarvis/groq.key")
  static var key: String? { (try? String(contentsOf: file, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) }
  /// Only the answers themselves go: the free plan allows a few thousand words a minute, so the small steps before an answer stay here, as do
  /// commands, messages, the screen and what to remember.
  static let jobs: Set<String> = [Lang.english.rawValue, Lang.hinglish.rawValue, "tell", "solve", "recollect"]
  /// What he remembers about you, your notes and anything that sounds like a secret never go.
  static func stays(_ text: String) -> Bool { text.contains(#/(?i)You remember:|What the user told you before|user ने तुझे पहले|\b(?:password|passcode|otp|pin|cvv|card number|aadhaar|upi)\b/#) }

  /// In this order. Each has its own free limit: when one says "later", the next is asked, and only then this Mac.
  private static let models: [(name: String, how: [String: any Sendable])] = [("openai/gpt-oss-120b", ["reasoning_effort": "low", "include_reasoning": false]), ("qwen/qwen3.8-27b", ["reasoning_effort": "none"])]

  typealias Send = @Sendable (URLRequest) async throws -> (Data, URLResponse)
  private let key: @Sendable () -> String?, send: Send
  private var rest: [String: Date] = [:] // the free plan said "later", or the key is wrong
  init(key: @escaping @Sendable () -> String? = { Cloud.key }, send: @escaping Send = { try await URLSession.shared.data(for: $0) }) { self.key = key; self.send = send }

  /// nil: think about it here instead.
  func ask(_ job: String, rules: String, examples: [Turn], past: [Turn], text: String, maxTokens: Int, temperature: Float) async -> String? {
    guard Self.jobs.contains(job), !Self.stays(text), let key = key(), !key.isEmpty else { return nil }
    // Of what was said before, only what was chat or a search in the first place.
    let turns = (examples + past.filter { $0.shared == true }).flatMap { [["role": "user", "content": $0.you], ["role": "assistant", "content": $0.jarvis]] }
    let messages = [["role": "system", "content": rules]] + turns + [["role": "user", "content": text]]
    for model in Self.models where Date() > rest[model.name, default: .distantPast] {
      var r = URLRequest(url: URL(string: "https://api.groq.com/openai/v1/chat/completions")!, timeoutInterval: 6)
      r.httpMethod = "POST"; r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      // Its own thinking counts against the limit, so there is room for that on top of the answer.
      var body: [String: Any] = ["model": model.name, "messages": messages, "max_completion_tokens": maxTokens + 450, "temperature": Double(temperature)]; body.merge(model.how) { a, _ in a }
      r.httpBody = try? JSONSerialization.data(withJSONObject: body)
      do {
        let (data, answer) = try await self.send(r), http = answer as? HTTPURLResponse
        switch http?.statusCode {
        case 200: break
        case 429: rest[model.name] = Date() + (http?.value(forHTTPHeaderField: "retry-after").flatMap(Double.init) ?? 60); print("cloud: \(model.name) is at its free limit"); continue
        case 401, 403: for m in Self.models { rest[m.name] = Date() + 3600 }; print("cloud: the key was not accepted"); return nil
        default: print("cloud: \(model.name) answered \(http?.statusCode ?? 0)"); continue
        }
        struct Back: Decodable { struct Choice: Decodable { struct Message: Decodable { let content: String? }; let message: Message; let finish_reason: String? }; let choices: [Choice] }
        // It likes odd spaces and hyphens, and stars for bold: the window and the voice want plain text.
        let choice = try JSONDecoder().decode(Back.self, from: data).choices.first
        var said = choice?.message.content?.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{2011}", with: "-").replacingOccurrences(of: "**", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        // Ran out of room: end at the last whole sentence, not halfway through a word.
        if choice?.finish_reason == "length", let all = said, let end = all.lastIndex(where: { ".!?।".contains($0) }) { said = String(all[...end]) }
        print("cloud: \(model.name) answered (\(job))")
        if let said, !said.isEmpty { return said }
      } catch { print("cloud: \(error.localizedDescription)"); return nil }
    }
    return nil
  }
}
