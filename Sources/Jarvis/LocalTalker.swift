import Foundation
import MLX
import MLXHuggingFace
import MLXLLM
import MLXLMCommon
import Tokenizers

/// The friend: an open model on this Mac. It loads when you call Jarvis and leaves memory after three quiet minutes.
actor LocalTalker: Talker {
  static let folder = URL.applicationSupportDirectory.appending(path: "Jarvis/model")
  private var loading: Task<ModelContainer, Error>?
  private var rest: Task<Void, Never>?

  /// Called the moment the shortcut is pressed, so loading overlaps with your talking.
  func warm() { if loading == nil { loading = Task { try await loadModelContainer(from: Self.folder, using: #huggingFaceTokenizerLoader()) } }; stayAWhile() }

  private func model() async throws -> ModelContainer {
    warm()
    do { return try await loading!.value } catch { loading = nil; throw error }
  }

  func reply(to said: String, in lang: Lang, past: [Turn], facts: [String], mind: String) async throws -> String {
    let model = try await model()
    let text = facts.isEmpty ? "[\(mind)]\n\(said)" : said + (lang == .english ? "\n\n(What the user told you before:\n" : "\n\n(user ने तुझे पहले यह बताया था:\n") + facts.map { "- " + $0 }.joined(separator: "\n") + (lang == .english ? "\nAnswer only from this and from this call. If it is not there, say you don't know that about them yet. Never guess.)" : "\nइसी से या इस call से जवाब दे। इसमें नहीं है तो बोल कि यह मुझे नहीं पता। अंदाज़ा मत लगा।)")
    defer { stayAWhile() }
    let first = try await ask(model, lang == .english ? text + " (reply in English)" : text, lang, past)
    // Now and then it slips into Roman letters, which the voice cannot read: ask once more.
    let latin = first.split(whereSeparator: { !$0.isLetter }).filter { $0.allSatisfy(\.isASCII) }.joined(separator: " ")
    // Or it only says your own words back.
    let mine = Set(Notebook.keywords(said)), echo = mine.count > 1 && Set(Notebook.keywords(first)).isSubset(of: mine)
    if echo { return try await ask(model, text + (lang == .english ? " (react to it, don't repeat it)" : " (इस पर अपना reaction दे, मेरी बात मत दोहरा)"), lang, past) }
    guard lang == .hinglish, language(of: latin) == .hinglish else { return first }
    return try await ask(model, text + " (हिंदी शब्द देवनागरी में लिख)", lang, past)
  }

  func hindi(_ roman: String) async -> String {
    let shots = [Turn(you: "gym jaana hai", jarvis: "gym जाना है"), Turn(you: "Maa ko call karna", jarvis: "माँ को call करना"), Turn(you: "bijli ka bill bharna", jarvis: "बिजली का bill भरना"), Turn(you: "dentist appointment", jarvis: "dentist appointment")].flatMap { [Chat.Message.user($0.you), .assistant($0.jarvis)] }
    guard let model = try? await model() else { return roman }
    defer { stayAWhile() }
    let out = try? await ChatSession(model, instructions: "Hinglish line को देवनागरी में लिख। English शब्द English letters में ही रहें। वही शब्द, कुछ जोड़ना नहीं।", history: shots, generateParameters: GenerateParameters(maxTokens: 60, temperature: 0), additionalContext: ["enable_thinking": false]).respond(to: roman).trimmingCharacters(in: .whitespacesAndNewlines)
    // It must still be one short line of about as many words; otherwise read the title as it is.
    guard let out, !out.contains("\n"), abs(out.split(separator: " ").count - roman.split(separator: " ").count) <= 2 else { return roman }
    return out
  }

  func question(_ about: String) async -> String {
    let shots = [Turn(you: "if he's coming tonight", jarvis: "Are you coming tonight?"), Turn(you: "what time the party is", jarvis: "What time is the party?"), Turn(you: "where she is", jarvis: "Where are you?"), Turn(you: "to send me the notes", jarvis: "Can you send me the notes?"), Turn(you: "how his exam went", jarvis: "How did your exam go?")].flatMap { [Chat.Message.user($0.you), .assistant($0.jarvis)] }
    guard let model = try? await model() else { return about }
    defer { stayAWhile() }
    let out = try? await ChatSession(model, instructions: "The user wants to ask a friend something. Write the one short message to send to that friend, in the user's words. Add nothing.", history: shots, generateParameters: GenerateParameters(maxTokens: 50, temperature: 0), additionalContext: ["enable_thinking": false]).respond(to: about).trimmingCharacters(in: .whitespacesAndNewlines)
    guard let out, !out.contains("\n"), out.count < about.count * 2 + 20 else { return about }
    return out
  }

  /// One line that says what was meant: "message | Rahul | main late hoon", "volume_down", "talk". See Grasp.
  func grasp(_ said: String) async -> String {
    guard let model = try? await model() else { return "" }
    defer { stayAWhile() }
    return (try? await answer(model, "grasp", Grasp.rules, Grasp.examples.map { Turn(you: $0.0, jarvis: $0.1) }, [], said, GenerateParameters(maxTokens: 80, temperature: 0))) ?? ""
  }

  private func ask(_ model: ModelContainer, _ text: String, _ lang: Lang, _ past: [Turn]) async throws -> String {
    try await answer(model, lang.rawValue, Persona.rules(lang), Persona.examples(lang), past, text, GenerateParameters(maxTokens: 120, temperature: 0.6, topP: 0.9))
  }

  /// "and Messi?" -> "how many career goals has Messi scored?": one small job, done before anything else is decided.
  func standalone(_ said: String, after past: [Turn]) async -> String {
    guard let model = try? await model() else { return said }
    defer { stayAWhile() }
    // "and Messi?", "aur Rohit?": said this way it is never mistaken for a new subject.
    let said = said.replacing(#/(?i)^(?:and|aur) ([^?.!]{2,40})[?.!]*$/#) { $0.1.split(separator: " ").count <= 3 && !$0.1.contains(#/(?i)\b(when|why|how|who|where|what|kab|kyu|kyun|kaise|kaun|kahan|kam|zyada|tell|then|now)\b/#) ? "what about \($0.1)?" : String($0.0) }
    let before = past.suffix(3).map { "User: \(($0.meant ?? $0.you).prefix(160))\nFriend: \($0.jarvis.prefix(100))" }.joined(separator: "\n")
    let out = (try? await answer(model, "standalone", Persona.rewriting, Persona.rewrites, [], "\(before)\nUser: \(said)", GenerateParameters(maxTokens: 60, temperature: 0))) ?? said
    return out.isEmpty || out.contains("\n") || out.count > said.count + 120 ? said : out
  }

  /// A question in any words -> the same in plain English, and what to type into a search.
  func plan(_ question: String) async -> (question: String, search: String) {
    guard let model = try? await model() else { return (question, question) }
    defer { stayAWhile() }
    let out = (try? await answer(model, "plan", "Write the user's question as one clear English question, then | and the 2 to 6 English words to search for. Keep every name. Never answer it.", [Turn(you: "Taj Mahal kisne banwaya", jarvis: "Who built the Taj Mahal? | Taj Mahal built by"), Turn(you: "search online who won the last world cup and tell me", jarvis: "Who won the last world cup? | last world cup winner"), Turn(you: "petrol kitne ka hai Pune mein", jarvis: "What is the petrol price in Pune? | petrol price Pune today"), Turn(you: "how old is Virat's wife", jarvis: "How old is Virat Kohli's wife? | Virat Kohli wife age")], [], question, GenerateParameters(maxTokens: 60, temperature: 0))) ?? ""
    let f = out.split(separator: "|").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    return f.count == 2 && !f[1].isEmpty ? (f[0], f[1]) : (question, question)
  }

  /// The answer to a question from pages just read, or nil when it is not in them. Every name and number in it must be in the pages.
  func tell(_ question: String, from pages: [String], today: String, in lang: Lang) async throws -> String? {
    let model = try await model(); defer { stayAWhile() }
    let page = pages.map { "- " + $0 }.joined(separator: "\n")
    let said = try await answer(model, "tell", Persona.reading, Persona.readings, [], "Today is \(today).\nPages:\n\(page)\nQuestion: \(question)", GenerateParameters(maxTokens: 110, temperature: 0))
    guard !said.uppercased().contains("NOT FOUND"), !said.contains(#/(?i)\b(?:do|does|did|is|are) ?(?:not|n['’]t) (?:\w+ )?(?:specif|mention|say|state|contain|given|provide|name)|no information|not specified|the pages? |the team that\b/#), grounded(said, in: page + question + today), Web.fits(said, question) else { return nil }
    return lang == .english ? said : try await inHindi(said)
  }
  /// What he believes without having read it; nil when he is not sure himself.
  func recollect(_ question: String, in lang: Lang) async throws -> String? {
    let model = try await model(); defer { stayAWhile() }
    let said = try await answer(model, "recollect", "Answer the question in at most ten words, only if you are certain. If it can change with time, or you are not certain, write only: UNSURE", [Turn(you: "who painted the Mona Lisa", jarvis: "Leonardo da Vinci."), Turn(you: "gold price today", jarvis: "UNSURE"), Turn(you: "phone number of the Taj hotel", jarvis: "UNSURE")], [], question, GenerateParameters(maxTokens: 40, temperature: 0))
    return said.uppercased().contains("UNSURE") ? nil : lang == .english ? said : try await inHindi(said)
  }
  /// The same thing in his Hindi, with names and numbers left as they are, and checked.
  private func inHindi(_ english: String) async throws -> String {
    let out = try await answer(try await model(), "hindi", "Say the English line the way a Delhi friend would, in short Hinglish: Hindi words in देवनागरी; names, numbers and English words stay in English letters exactly as they are. Add nothing.", [Turn(you: "Sachin Tendulkar has 100 centuries. He retired in 2013.", jarvis: "Sachin Tendulkar की 100 centuries हैं। वो 2013 में retire हुआ था।"), Turn(you: "His wife is Anjali Tendulkar, a doctor.", jarvis: "उसकी wife Anjali Tendulkar है, doctor है।"), Turn(you: "It costs around 45,000 rupees.", jarvis: "करीब 45,000 rupees का है।")], [], english, GenerateParameters(maxTokens: 130, temperature: 0))
    return grounded(out, in: english) ? out : english
  }

  /// Lasting facts about you in what you just said, as short English lines. Mostly there are none.
  func learn(from said: String, before: [Turn], today: String) async -> [String] {
    guard let model = try? await model() else { return [] }
    defer { stayAWhile() }
    let line = "Today is \(today). \(Grasp.inContext(said, before))"
    guard let out = try? await answer(model, "learn", Persona.learning, Persona.lessons, [], line, GenerateParameters(maxTokens: 70, temperature: 0)), !out.lowercased().hasPrefix("nothing") else { return [] }
    return out.split(whereSeparator: { $0 == "\n" || $0 == ";" }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " -•.")).replacing(#/(?i)^(?:and )?(?:his|her|their) /#, with: "User's ").replacing(#/(?i)^(?:and )?(?:he|she|they) /#, with: "User ") }.filter { $0.count > 8 && $0.count < 140 && grounded($0.replacing(#/\b\d{1,2} [A-Z][a-z]+(?: \d{4})?/#, with: ""), in: line) }
  }

  /// Reading the same rules and examples again took over a second each time. They are read once and kept; every request starts from a copy.
  private var ready: [String: ChatSession] = [:]
  private func answer(_ model: ModelContainer, _ kind: String, _ rules: String, _ examples: [Turn], _ past: [Turn], _ text: String, _ how: GenerateParameters) async throws -> String {
    func lines(_ t: [Turn]) -> [Chat.Message] { t.flatMap { [Chat.Message.user($0.you), .assistant($0.jarvis)] } }
    if ready[kind] == nil {
      let s = ChatSession(model, instructions: rules, history: lines(examples), generateParameters: GenerateParameters(maxTokens: 30, temperature: 0), additionalContext: ["enable_thinking": false])
      _ = try await s.respond(to: "hello"); ready[kind] = s
    }
    // Understanding just goes on from the copy (after the hello), the quickest way; a chat goes on from what you two really said.
    let s = kind == "grasp" ? await ready[kind]!.fork() : await ready[kind]!.fork(history: lines(examples + past)); s.generateParameters = how
    // His own notes are in [brackets] and stay his; talk of "the article" is not how a friend answers.
    return try await s.respond(to: text).replacing(#/\[[^\]]*\]?/#, with: "").replacingOccurrences(of: "(?i)(?<=[.!?])\\s+[^.!?]*\\b(?:this information|the article|the pages?|the information provided)\\b[^.!?]*[.!?]", with: "", options: .regularExpression).replacing(#/(?i)^as of the information provided, /#, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private func stayAWhile() {
    rest?.cancel()
    rest = Task { try? await Task.sleep(for: .seconds(180)); if !Task.isCancelled { loading = nil; ready = [:]; Memory.clearCache() } }
  }
}
