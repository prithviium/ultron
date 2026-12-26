import ApplicationServices
import Contacts
import Foundation

/// mark: the time on the chat, only when two chats carry the same name, so they can be told apart.
struct Person: Sendable, Equatable { var name: String, handles: [String] = [], mark: String? = nil; var label: String { mark.map { "\(name) (\($0))" } ?? name } }

func far(_ a: String, _ b: String) -> Int { // edits between two words
  let a = Array(a), b = Array(b); guard !a.isEmpty, !b.isEmpty else { return max(a.count, b.count) }
  var row = Array(0...b.count)
  for i in 1...a.count { var last = row[0]; row[0] = i; for j in 1...b.count { let keep = last + (a[i - 1] == b[j - 1] ? 0 : 1); last = row[j]; row[j] = min(keep, row[j] + 1, row[j - 1] + 1) } }
  return row[b.count]
}
/// "ma'am", "madam" and the "Mam" you saved are one word, and belong to the name: "Kavita ma'am" is a person, not a message.
enum Respect {
  private static let same = ["maam": "mam", "madam": "mam", "madame": "mam", "mam": "mam", "mem": "mam", "mams": "mam", "sir": "sir", "sirji": "sir", "ser": "sir", "bhaiya": "bhaiya", "bhaiyya": "bhaiya", "bhaia": "bhaiya", "bhaya": "bhaiya", "bhai": "bhai", "bro": "bhai", "didi": "didi", "di": "didi", "aunty": "aunty", "auntie": "aunty", "aunti": "aunty", "uncle": "uncle", "ankal": "uncle", "ji": "ji", "sahab": "saab", "saab": "saab", "sahib": "saab"]
  static func bare(_ w: some StringProtocol) -> String { w.lowercased().folding(options: .diacriticInsensitive, locale: nil).filter { $0.isLetter || $0.isNumber } }
  static func plain(_ w: some StringProtocol) -> String { let b = bare(w); return same[b] ?? b }
  static func isTitle(_ w: some StringProtocol) -> Bool { same[bare(w)] != nil }
}

/// Not sure enough to pick, close enough to ask: "Did you mean Rahul?"
func guess(_ said: String, from people: [Person]) -> Person? {
  let q = said.lowercased().filter(\.isLetter); guard q.count > 3 else { return nil }
  var best: (Person, Int)?
  for p in people {
    let off = p.name.lowercased().split(separator: " ").map { far(q, String($0.filter(\.isLetter))) }.min() ?? 99
    if off * 5 <= q.count * 2, off < best?.1 ?? 99 { best = (p, off) }
  }
  return best?.0
}
/// Only the whole name or the first name, letter for letter: "hi" is a message, not Himanshu, and Ajit is not Amit.
func exactly(_ said: String, _ people: [Person]) -> Pick {
  func plain(_ t: some StringProtocol) -> String { t.split(separator: " ").map { Respect.plain($0) }.joined() }
  if case .one(let own) = pick(said, from: people), own.name.hasSuffix("(You)"), Letter.toSelf(said) { return .one(own) }
  var w = said.split(separator: " ").map(String.init), hits: [Person] = []
  while !w.isEmpty { let q = plain(w.joined(separator: " ")); hits = people.filter { plain($0.name) == q || $0.name.split(separator: " ").first.map { plain($0) } == q }; if hits.isEmpty, w.count > 1, Respect.isTitle(w.last!) { w.removeLast() } else { break } }
  return hits.isEmpty ? .none : pick(w.joined(separator: " "), from: hits)
}
/// Which person was meant? An exact name wins. "Rahul" also finds "Rahul Sharma", and a misheard "Raahul" the closest name, but two
/// candidates are always asked about, never guessed.
enum Pick: Equatable { case one(Person), many([String]), none }
func pick(_ said: String, from people: [Person]) -> Pick {
  func words(_ t: String) -> [String] { t.replacing(#/['’]/#, with: "").split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map { Respect.plain($0) } }
  func squash(_ t: String) -> String { words(t).joined() }
  let q = squash(said); guard q.count > 1 else { return .none }
  if ["myself", "me", "khud", "khudko", "apneaap", "mujhe"].contains(q), let own = people.first(where: { $0.name.hasSuffix("(You)") }) { return .one(own) } // your own chat
  /// The same name twice (a chat and a contact) is one person; the entry with a number wins.
  func settle(_ hits: [Person]) -> Pick {
    let hits = hits.filter { h in h.mark != nil || !hits.contains { $0.name == h.name && $0.mark != nil } }
    let names = hits.reduce(into: [String]()) { if !$0.contains($1.label) { $0.append($1.label) } }
    return names.isEmpty ? .none : names.count == 1 ? .one(hits.first { !$0.handles.isEmpty } ?? hits[0]) : .many(names)
  }
  let exact = people.filter { squash($0.name) == q }; if !exact.isEmpty { return settle(exact) }
  let asked = words(said), part = people.filter { p in let w = words(p.name); return asked.allSatisfy { a in w.contains { $0.hasPrefix(a) } } }; if !part.isEmpty { return settle(part) }
  // "Rahul sir" when he is saved as plain Rahul
  let name = said.split(separator: " ").filter { !Respect.isTitle($0) }.joined(separator: " "); if !name.isEmpty, name.split(separator: " ").count < asked.count { let hit = pick(name, from: people); if hit != .none { return hit } }
  guard q.count > 3 else { return .none } // too short to guess at: "Ma" is not "Mia"
  let near = people.map { p in (p, min(far(q, squash(p.name)), words(p.name).first.map { far(q, $0) } ?? 99)) }.filter { $0.1 <= (q.count > 6 ? 2 : 1) }, best = near.map(\.1).min()
  return settle(near.filter { $0.1 == best }.map(\.0))
}

/// "Rahul ko bolo main late hoon", "tell Rahul on WhatsApp I'm late", "send hi to Rahul": who, what, and through which app.
/// `rest` still begins with the name, because only the list of real people can say whether it is one word or two.
struct Letter: Equatable {
  var rest: String, text: String?, viaMessages: Bool, isQuestion = false
  /// People do not speak in commands: "um, I want to s- send a message to Rahul for me" -> "send a message to Rahul".
  /// message: these words will be sent, so only the ums go. "Can you come tomorrow" stays as you said it.
  static func clean(_ said: String, message: Bool = false) -> String {
    var s = said.trimmingCharacters(in: .whitespacesAndNewlines); while let l = s.last, ".!।, ".contains(l) { s.removeLast() }
    var before = ""
    while s != before {
      before = s
      for (p, w) in [("(?<=^|\\s)(?:u+m+|u+h+|e+r+m*|hm+)[,.]?(?=\\s|$)", " "), ("(?<=^|\\s)\\w{1,4}[-–—]+ ", ""), ("^(?:please|zara|ultron|jarvis|hey|hi (?:ultron|jarvis)|okay|ok|so|and|then|arre|arey|yaar|bhai|now|just|can you|could you|will you|would you|i want you to|i want to|i wanna|i need to|i need you to|i would like to|i'd like to|i have to|let's|mujhe|mereko|ab|abhi|accha|acha)[,.]?\\s+(?=\\S)", ""), ("(?<!^)(?<=message|msg|text|whatsapp|\\bit),?\\s+(?:for me|please|right now|now|yaar|bhai|okay)$", ""), ("^(\\w+(?: it)?) \\1(?=\\s)", "$1"), ("\\s+", " ")] where !message || p.hasPrefix("(?<=") || p == "\\s+" { s = s.replacingOccurrences(of: "(?i)" + p, with: w, options: .regularExpression).trimmingCharacters(in: .whitespaces) }
    }
    return s
  }
  /// Words that stand for a message still to come, never the message itself.
  static func isEmptyTalk(_ t: String) -> Bool { t.range(of: "(?i)^(?:it|this|that|them|something|kuch|yeh|ye|woh|one|for me|please|now|right now|yaar|bhai|okay|a|an|the|ek|my|(?:a|an|the|my|ek|this|that)?\\s*(?:whats ?app )?(?:message|msg|text|whats ?app|reply|note))$", options: .regularExpression) != nil }
  /// "send a WhatsApp message to Kavita": a new message, so never a yes to the one that waits.
  static func isRequest(_ t: String) -> Bool {
    t.replacing(#/(?i)\b(?:on|via|through|in|using) (?:whats ?app|messages)\b|\bwhats ?app (?:pe|par|mein|se)\b/#, with: "").contains(#/(?i)\b(?:send|write|drop|reply|bhej\w*)\b.*\b(?:message|msg|whats ?app|text|sms)\b|\b(?:message|msg|whats ?app) (?:bhej|kar|send|likh)\w*|^\W*(?:please )?(?:message|msg|text|whats ?app)\b/#)
  }
  /// Your own chat only when you say so. "WhatsApp me message bhejo" is Hindi for "on WhatsApp".
  static func toSelf(_ t: String) -> Bool {
    (t.contains(#/(?i)\b(?:bhej|kar|likh|bol)\w*|\bko\b/#) ? t.replacing(#/(?i)\bwhats ?app me\b/#, with: "") : t).contains(#/(?i)\b(?:me|myself|self|khud|apne|mere|my (?:own|notes|chat|number)|mujhe(?!.*\b(?:karna|bhejna|likhna)\b))\b/#)
  }
  /// What a model points at may still begin with a bit of the asking: "on WhatsApp, that hi" -> "hi".
  static func tidy(_ w: String) -> String? { let t = w.replacing(#/(?i)^(?:on|via|in) whats ?app\b[,.: ]*(?:(?:that|saying|ki)\b[,: ]*)?|^(?:that|ki)[,:] /#, with: ""); return t.isEmpty || isEmptyTalk(t) ? nil : t }
  static let pronoun = #/(?i)^(?:him|her|them|usko|use|unko|unhe|us|isko)$/#

  static func read(_ said: String) -> Letter? {
    var s = clean(said)
    let messages = !s.contains(#/(?i)\b(?:on|via|through) whats ?app\b/#) && s.contains(#/(?i)\b(?:on|via|through|in|using) (?:the )?(?:i ?message|messages|sms)\b|\b(?:i ?message|sms|messages) (?:pe|par|mein|se|karke)\b|^(?:i ?message|sms)\b|^(?:send|write|drop|shoot|bhej\w*)\b.*\b(?:i ?message|sms|text message)\b/#) // not "tell Rahul I got your sms"
    for p in ["(?:on|via|through|in|using) (?:whats ?app|i ?message|messages|the messages app|sms)", "(?:whats ?app|i ?message|sms|messages) (?:pe|par|mein|se|karke)", "whats ?app me(?= (?:ek |koi )?(?:message|msg|bhej|likh))"] { s = s.replacingOccurrences(of: "(?i)(?<=\\s|^)\(p)[,.]?(?=\\s|$)", with: " ", options: .regularExpression) }
    s = clean(s).replacingOccurrences(of: "^(?i)(usko|unko|isko) (?!ko )", with: "$1 ko ", options: .regularExpression)
    func groups(_ p: String) -> [String]? {
      guard let m = try! NSRegularExpression(pattern: "(?i)^\(p)$").firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
      return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]).trimmingCharacters(in: CharacterSet(charactersIn: " ,:\"“”")) } ?? "" }
    }
    let noun = "(?:(?:an? |the |ek |my )?(?:message|msg|text|whats ?app|i ?message|sms|text message|reply)(?: message)?)", want = "(?: hai| h| tha| chahta hoon| chahti hoon)?"
    let tell = "(?:bol(?:o|na|do|de|iye| do| de| dena)?|bata(?:o|na|do|de| do| de| dena)?|keh(?:na|do|de| do| de| dena)?|(?:ek )?(?:message|msg|whats ?app|text)(?: kar(?:o|na|do|de| do| de| dena)?| bhej(?:o|na| do| de| dena)?| likh(?:o|na| do| de)?)?|likh(?:o|na| do| de| dena)?)\(want)"
    func made(_ rest: String, _ text: String?, q: Bool = false) -> Letter? { rest.isEmpty || isEmptyTalk(rest) ? nil : Letter(rest: rest, text: text.flatMap { $0.isEmpty || isEmptyTalk($0) ? nil : $0 }, viaMessages: messages, isQuestion: q) }
    let send = "(?:send|write|drop|shoot|bhejo|bhej do)"
    if let g = groups("\(send) \(noun) to (.+)") { return made(g[0], nil) } // the name and the words are split later
    if let g = groups("(?:reply|write|text|message|send|bhejo) (?:back )?to (.+)") { return made(g[0], nil) }
    if let g = groups("\(noun) (?:bhejo|bhej do|bhej de|karo|kar do|send karo) (.+?) ko(?: ki)?(?: (.+))?") ?? groups("\(send) \(noun) (.+?) ko(?: ki)?(?: (.+))?") { return made(g[0], g[1]) }
    if let g = groups("\(send) (.+?) \(noun)(?:,? (?:saying|that says|that|ki|:) ?(.+))?") { return made(g[0], g[1]) }
    if let g = groups("\(send) (.+?) (?:saying|that says) (.+)") { return made(g[0], g[1]) }
    if let g = groups("\(send) (.+) to (.+?)") { return made(g[1], g[0]) }
    if let g = groups("ask (.+)") { return made(g[0], nil, q: true) }
    if let g = groups("(.+?) se (?:pooch|puch|puchh|poochh)(?:o|na|ho|lo| lo| le| lena)?(?: ki| ke)? ?(.*)") { return made(g[0], g[1].isEmpty ? nil : g[1] + (g[1].hasSuffix("?") ? "" : "?")) }
    if let g = groups("(.+?) ko \(tell)(?: ki| ke)?(?: (.+))?") { return made(g[0], g[1]) }
    if let g = groups("(.+?) ko (.+?) (?:bhej(?:o|na| do| de| dena)?|bol(?:o|na| do| de| dena)|likh(?:o| do| de| dena))\(want)") { return made(g[0], g[1]) }
    if let g = groups("(.+?) ko bhej(?:o|na| do| de| dena)?\(want)") { return made(g[0], nil) }
    if let g = groups("(?:tell|message|msg|text|whats ?app|ping|i ?message|sms) (.+)") { return made(g[0], nil) }
    return nil
  }
  /// What is left of an answer to "what should I write?": "tell her that I'm late" -> "I'm late".
  static func words(_ said: String) -> String {
    clean(said, message: true).replacing(#/(?i)^just,\s+/#, with: "").replacingOccurrences(of: "^(?i)(?:(?:okay|ok|so|just|please|haan)[, ]+)?(?:(?:tell|ask|send) (?:him|her|them)|(?:usko|unko|use) (?:bolo|bol do|bata do|batao|likho|kaho)|say|write|likho|likh do|bolo|bol do|(?:the |my )?message (?:is|hai)|that)(?: (?:that|ki))?[,:]? (?=\\S)", with: "", options: .regularExpression)
  }
  /// Splits "Rahul Sharma that I'm late" with the help of the people there are: the longest name that fits wins.
  func split(_ people: [Person]) -> (who: String, text: String?) {
    if text != nil { return (rest, text) }
    let w = rest.split(separator: " ").map(String.init)
    var n = w.count > 1 && ["my", "mere", "meri"].contains(w[0].lowercased()) ? 2 : 1
    for k in stride(from: min(4, w.count), through: 2, by: -1) where people.contains(where: { $0.name.lowercased().split(separator: " ").prefix(k).map(String.init) == w[..<k].map { $0.lowercased() } }) { n = k; break } // word for word: "Rahul I'm" is not a name
    while n < w.count, Respect.isTitle(w[n]) { n += 1 }
    let words = w[n...].joined(separator: " ").replacingOccurrences(of: isQuestion ? "^$" : "^(?i)(?:that|saying|ki|:)\\s+", with: "", options: .regularExpression).trimmingCharacters(in: CharacterSet(charactersIn: " ,:\"“”"))
    if words.range(of: "(?i)^(?:ko|a message|message|msg)$", options: .regularExpression) != nil || Self.isEmptyTalk(words) { return (w[..<n].joined(separator: " "), nil) }
    return (w[..<n].joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,:")), words.isEmpty ? nil : words)
  }
}

struct Latest: Sendable, Equatable {
  var who: String, text: String, time: String, mine: Bool, unread: Int
  /// One row of WhatsApp's list: "message, kab aayega, 1:09 AM, Received from Rahul" or "Your message, haan, 2:02 AM, Sent to Rahul, Read".
  init?(name: String, row: String) {
    guard let m = row.firstMatch(of: #/(?s)^(?:(\d+) unread messages?, )?(Your message|message|Voice message|Your voice message|[^,]{1,40})(?:, (.*?))??, ((?:[^,]*? at )?\d{1,2}:\d{2}(?:\s?[AaPp][Mm])?)(?:,|$)/#) else { return nil }
    who = name; mine = m.2.hasPrefix("Your"); time = String(m.4)
    let kind = String(m.2), body = m.3.map(String.init) ?? ""
    text = kind.lowercased().hasSuffix("voice message") ? "🎤 voice message" : kind.hasSuffix("essage") ? body : [kind, body].filter { !$0.isEmpty }.joined(separator: ", ")
    unread = row.firstMatch(of: #/(\d+) unread/#).flatMap { Int($0.1) } ?? (row.contains("unread") ? 1 : 0)
  }
  init(who: String, text: String, time: String, mine: Bool, unread: Int) { self.who = who; self.text = text; self.time = time; self.mine = mine; self.unread = unread }
}

enum PostTrouble: Error { case noAccess, noApp, noContacts, notFound(String), draft(String), twins(String), wrongChat, notSent(String), stopped }

/// Sends and looks at messages. The brain only sees this, so it can be tested without a real phone book or a real chat.
@MainActor protocol Post: AnyObject {
  /// whatsApp: the message goes there, so say now, not after the yes, when Accessibility is missing.
  func people(whatsApp: Bool) async throws -> [Person]
  func recent() async throws -> [Latest]
  func whatsApp(_ text: String, to person: Person) async throws
  func iMessage(_ text: String, to person: Person) async throws
}

@MainActor final class MacPost: Post {
  private var book: (Date, [Person])?
  var stopped: @MainActor () -> Bool = { false } // you called him again or closed him while he was sending
  var letGo: @MainActor () -> Void = {} // Ultron's own window must give up the keyboard before he types into WhatsApp
  func people(whatsApp: Bool) async throws -> [Person] {
    if whatsApp, !WhatsApp.allowed() { throw PostTrouble.noAccess }
    let rows = whatsApp ? try await WhatsApp.rowsNow() : (try? WhatsApp.rows()) ?? []
    var chats = rows.map { r in Person(name: r.name, mark: rows.filter { $0.name == r.name }.count > 1 ? Latest(name: r.name, row: r.value)?.time ?? "?" : nil) }
    // Your own chat can slip off the list of recent ones: its name is kept on this Mac, and it is then searched for.
    if let own = chats.first(where: { $0.name.hasSuffix("(You)") })?.name { UserDefaults.standard.set(own, forKey: "ownChat") } else if let own = UserDefaults.standard.string(forKey: "ownChat") { chats.append(Person(name: own)) }
    if let book, book.0.timeIntervalSinceNow > -600 { return chats + book.1 }
    let store = CNContactStore(); guard (try? await store.requestAccess(for: .contacts)) == true else { if chats.isEmpty { throw PostTrouble.noContacts }; return chats }
    let all = try await Task.detached { () -> [Person] in
      let keys = [CNContactFormatter.descriptorForRequiredKeys(for: .fullName), CNContactPhoneNumbersKey as CNKeyDescriptor, CNContactEmailAddressesKey as CNKeyDescriptor]; var out: [Person] = []
      try CNContactStore().enumerateContacts(with: CNContactFetchRequest(keysToFetch: keys)) { c, _ in
        if let n = CNContactFormatter.string(from: c, style: .fullName) { out.append(Person(name: n, handles: c.phoneNumbers.map(\.value.stringValue) + c.emailAddresses.map { $0.value as String })) } }
      return out
    }.value
    book = (Date(), all); return chats + all
  }
  /// Names to listen for. Asks for no permission: only what he may already see.
  private(set) var known: [Person] = []
  func names() async -> [String] {
    let chats = await Task.detached { AXIsProcessTrusted() ? ((try? WhatsApp.rows()) ?? []).map(\.name) : [] }.value // half a second, so not where the key is waiting
    let book = CNContactStore.authorizationStatus(for: .contacts) == .authorized ? ((try? await people(whatsApp: false)) ?? []).map(\.name) : []
    known = (chats + book).map { Person(name: $0) }
    // The people you write to first: the ear has room for a few dozen names.
    var seen = Set<String>(); let all = chats + book, first = all.compactMap { $0.split(separator: " ").first.map(String.init) }
    return (all + first).filter { $0.count > 2 && !$0.hasSuffix("(You)") && seen.insert($0).inserted }.prefix(150).map { $0 }
  }
  func recent() async throws -> [Latest] { guard WhatsApp.allowed() else { throw PostTrouble.noAccess }; return try await WhatsApp.rowsNow().compactMap { Latest(name: $0.name, row: $0.value) } }
  func whatsApp(_ text: String, to person: Person) async throws { letGo(); try await WhatsApp.send(text, to: person, stopped: stopped) }
  func iMessage(_ text: String, to p: Person) async throws {
    if let book, book.1.filter({ $0.name == p.name }).count > 1 { throw PostTrouble.twins(p.name) } // two contacts, one name
    guard let to = p.handles.first(where: { !$0.contains("@") }) ?? p.handles.first else { throw PostTrouble.notFound(p.name) }
    let script = "on run argv\ntell application \"Messages\"\ntry\nsend (item 1 of argv) to participant (item 2 of argv) of (first account whose service type = iMessage)\non error\nsend (item 1 of argv) to participant (item 2 of argv) of (first account whose service type = SMS)\nend try\nend tell\nend run"
    let run = Process(); run.executableURL = URL(fileURLWithPath: "/usr/bin/osascript"); run.arguments = ["-e", script, "--", text, to]; run.standardOutput = Pipe(); let err = Pipe(); run.standardError = err
    try run.run(); await Task.detached { run.waitUntilExit() }.value
    if run.terminationStatus != 0 { throw PostTrouble.notSent(String(decoding: err.fileHandleForReading.availableData, as: UTF8.self)) }
  }
}
