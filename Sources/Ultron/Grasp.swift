import Foundation

/// What was meant, when it was not said the way the quick rules expect. First comes what is certain (a name you know, a word that is
/// surely part of the asking); a model is asked only for what is left, and may only point at words you really said.
enum Grasp {
  /// Words of the asking, never of the message.
  private static let asking = Set("send sending sent write drop shoot give tell text message messages msg whatsapp whatsap imessage sms reply forward pass a an the to on in via through using for from me my i i'd i'm want wanna need would like can could you will please pls jarvis ultron hey now quickly quick just and it this that one new some something friend ko ka ki ke se pe par mein me ek mujhe mujhko muje karna karo kar kardo karde do de dena dedo bhejna bhejo bhej bhejdo bhejde bolna bolo bol bata batao batana likhna likho hai hain hoon tha chahta chahti chahiye zara jaldi abhi yaar bhai ok okay so um uh of with app go ahead open up start new chat lets let's".split(separator: " ").map(String.init))
  private static func squash(_ t: some StringProtocol) -> String { t.split(separator: " ").map { Respect.plain($0) }.joined() }

  /// The name of someone you know, wherever it stands in the sentence, and what was said before and after it.
  static func person(in said: String, _ people: [Person]) -> (who: Pick, before: String, after: String)? {
    let words = said.split(separator: " ").map(String.init), keys = people.map { p in (squash(p.name), p.name.split(separator: " ").first.map { squash($0) } ?? "") }
    var best: (score: Int, from: Int, to: Int, who: Pick)?
    for n in stride(from: min(4, words.count), through: 1, by: -1) {
      for i in 0...(words.count - n) {
        var part = words[i..<(i + n)].map { squash($0) }; if part.last?.hasSuffix("s") == true, words[i + n - 1].contains(#/['’]s\W*$/#) { part[part.count - 1].removeLast() } // Rahul's
        let q = part.joined(); guard q.count > 1, !part.allSatisfy(asking.contains) || keys.contains(where: { $0.0 == q }) else { continue }
        let full = keys.contains { $0.0 == q }, first = keys.contains { $0.1 == q }
        // "Rahul", "Rahool": near enough to one name, and long enough for that to mean something.
        let near = !full && !first && q.count >= 5 && !part.contains(where: asking.contains) && keys.contains { k in [k.0, k.1].contains { $0.count >= 5 && $0.first == q.first && far($0, q) <= (q.count >= 8 ? 2 : 1) } }
        let score = full ? 1000 + q.count : first ? 500 + q.count : near ? 100 + q.count : 0
        guard score > (best?.score ?? 0) else { continue }
        let hits = full ? people.filter { squash($0.name) == q } : first ? people.enumerated().filter { keys[$0.offset].1 == q }.map(\.element) : people.enumerated().filter { let k = keys[$0.offset]; return [k.0, k.1].contains { $0.count >= 5 && $0.first == q.first && far($0, q) <= (q.count >= 8 ? 2 : 1) } }.map(\.element)
        best = (score, i, i + n, pick(hits.count == 1 ? hits[0].name : first && !full ? part.joined(separator: " ") : hits[0].name, from: hits))
      }
    }
    return best.map { b in var to = b.to; while to < words.count, Respect.isTitle(words[to]) { to += 1 }; return (b.who, words[..<b.from].joined(separator: " "), words[to...].joined(separator: " ")) }
  }

  /// true when nothing but the asking is left: "Rahul message on WhatsApp" has no message in it yet.
  static func onlyAsking(_ t: String) -> Bool { t.split(whereSeparator: { !$0.isLetter && !$0.isNumber && $0 != "'" }).allSatisfy { asking.contains($0.lowercased()) } }

  /// A copy of `part` as you really said it, or nil: a model may point at your words, never bring its own.
  static func verbatim(_ part: String, in said: String) -> String? {
    let p = part.trimmingCharacters(in: CharacterSet(charactersIn: " .,\"“”:|").union(.newlines))
    guard !p.isEmpty, !onlyAsking(p), let r = said.range(of: p, options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }
    let small = said[..<r.lowerBound].firstMatch(of: #/(?i)\b(?:the|a|an|my|your|our) $/#).map { String($0.0) } ?? "" // models like to drop these
    return small + String(said[r]) + (said[r.upperBound...].hasPrefix("?") ? "?" : "")
  }
  /// A word or two left over after the message is still the message, unless it is part of the asking ("... bhej do", "please").
  static func toTheEnd(_ words: String, in said: String) -> String {
    guard let r = said.range(of: words) else { return words }
    let rest = said[r.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: " .?!,")), left = rest.split(separator: " ")
    return left.isEmpty || left.count > 2 || left.contains { onlyAsking(String($0)) } || rest.contains(#/(?i)\b(?:ko|on|pe|to)\b/#) ? words : words + " " + rest
  }
  /// Without the model: the side of the name with more in it, less the asking around it.
  static func words(before: String, after: String) -> String? {
    func bare(_ t: String) -> String { var w = t.split(separator: " ").map(String.init); while let f = w.first, onlyAsking(f) { w.removeFirst() }; return w.joined(separator: " ").trimmingCharacters(in: CharacterSet(charactersIn: " ,:\"“”.")) }
    let a = bare(after), b = bare(before), best = a.count >= b.count ? a : b
    return best.isEmpty ? nil : best
  }

  enum Meaning: Equatable { case message(who: String, words: String?), order(Order), lookUp, sum(String), job(String), hub(HubAsk, String?), shield(String?), talk, unclear }
  /// With the day in it, or "the last IPL" means nothing.
  static var rules: String { """
    You turn what the user says to their Mac assistant into one line: action | name or thing | words. English, Hindi or Hinglish; the start may be cut off and words may be misheard.
    Actions:
    message | person | the words to send, exactly as said, without the request around them (empty if not said yet; "myself" when it is to the user)
    open | app, website or folder.  close | app.  find_file | file name.  play_song | song or artist.  youtube_search | words.  web_search | words
    volume_up, volume_down, volume_set | number, mute, unmute, brightness_up, brightness_down, brightness_set | number
    dark_on, dark_off, wifi_on, wifi_off, bluetooth_on, bluetooth_off, pause, resume, next_song, previous_song
    screenshot, lock, sleep, restart, shutdown, battery, time, date, weather | city, news | topic
    steps | app | what to do inside that app, with all the user's words, when it takes clicking or typing there (write a note in Notes, search in Finder, new tab)
    look_up | a short English web search that stands on its own: any question about facts of the world (people, sport, prices, records, dates, films, places, who, when, how many), and "search it", "check online"
    calculate | the sum, using only numbers and + - * / ( )
    note: they ask to write something down or remember it.  remind: they want a reminder, or something put in the calendar.  agenda: they ask what reminders, meetings or plans they have.
    change: a reminder or note is done, or should be deleted.  recall: they ask what they told you before, or a fact of their own life.  inbox: they ask for new messages, or what someone wrote to them.
    github | repository, or empty | overview, issues, pulls, activity, commits, builds or stars: they ask how their own GitHub, code project or repository is doing
    security | project, or mac, or empty: they want their own code or Mac checked for leaked keys, holes or other dangers
    talk: everything else. Feelings, stories, opinions, advice, jokes, how things work, the user's own life, or something that already happened are talk.
    Copy names, things and words exactly, except in look_up. Never answer the user.
    Today is \(Date().formatted(.dateTime.day().month(.wide).year().locale(Locale(identifier: "en_GB")))). In look_up, turn "last", "this year", "next" into the year.
    """ }
  static let examples: [(String, String)] = [
    ("Neha ko bol de main nikal gaya hoon", "message | Neha | main nikal gaya hoon"), ("neha message", "message | Neha |"), ("Tell Dad thanks for the money", "message | Dad | thanks for the money"), ("Neha ne mujhe kal message kiya", "talk"), ("mere liye ek message bhej, dawai leni hai", "message | myself | dawai leni hai"),
    ("I can barely hear this", "volume_up"), ("dim it a bit", "brightness_down"), ("Telegram khol", "open | Telegram"), ("Telegram hata", "close | Telegram"), ("Badshah ka kuch chala", "play_song | Badshah"), ("this song is boring, next", "next_song"), ("Pune mein thand hai kya", "weather | Pune"),
    ("aaj bahut thak gaya", "talk"), ("why is the sky blue", "talk"), ("let my sister know dinner is ready", "message | sister | dinner is ready"), ("text Neha back sure, see you", "message | Neha | sure, see you"), ("kitna charge hai", "battery"), ("Notes mein ek note bana, doodh lana hai", "steps | Notes | ek note bana, doodh lana hai"), ("open a new tab in Chrome and go to github.com", "steps | Chrome | open a new tab and go to github.com"),
    ("how tall is Virat", "look_up | Virat Kohli height"), ("petrol kitne ka hai aaj", "look_up | petrol price today India"), ("search online who won the 2011 world cup and tell me", "look_up | 2011 cricket world cup winner"), ("Taj Mahal kab bana tha", "look_up | Taj Mahal year built"),
    ("what's 15 percent of 640", "calculate | 640*15/100"), ("kal subah 8 baje dawai yaad dilana", "remind"), ("aaj mera kya plan hai", "agenda"), ("mera passport number kya tha", "recall"), ("what did I say about Neha", "recall"), ("likh le ki gas wale ka number 40 hai", "note"), ("Neha ka koi message aaya", "inbox"), ("paani wala reminder ho gaya", "change"), ("Neha said she'd call me", "talk"),
    ("tell me about the Ashoka pillar", "look_up | Ashoka pillar"), ("Mughal samrajya ke baare mein bata", "look_up | Mughal empire"), ("tell me about yourself", "talk"), ("has anyone reported a bug in my weather-app project", "github | weather-app | issues"), ("maine aaj kitna code push kiya", "github | | activity"), ("did my build pass", "github | | builds"), ("did I leave a password in my weather-app code", "security | weather-app"), ("koi mera laptop hack kar sakta hai kya", "security | mac"), ("wow nice", "talk"), ("volume thoda aur badha", "volume_up")]
  /// The new sentence with what was said just before it.
  static func inContext(_ said: String, _ past: [Turn]) -> String { past.suffix(2).map { "[user: \($0.you.prefix(160))] [you: \($0.jarvis.prefix(120))] " }.joined() + said }

  /// "kisne Inception banayi thi?", "who won the match": about the world, not about you or him. Such things are read up, never told from the head.
  /// How to do something is a friend's advice, not a fact to look up.
  static func advice(_ t: String) -> Bool { t.contains(#/(?i)\b(?:(?:good|best|better) way|how (?:do|can|should) (?:i|one|we)|tips|advice|prepare for|kaise (?:karu|karoon|karun))\b/#) }
  static func asksFact(_ t: String) -> Bool {
    if advice(t) { return false }
    let low = t.lowercased(), n = low.split(separator: " ").count
    let topical = low.contains(#/\b(?:match|price|rate|score|result|election|ipl|world cup|release|holiday)\b/#) && low.contains(#/\bkya\??$|\?$|^(?:is|are|was|did|does|has|will)\b/#) // "aaj India ka match hai kya"
    return n > 2 && n < 20 && (topical || low.contains(#/\b(?:who|when|where|which|how (?:many|much|old|tall|high|far|long|big)|what (?:is|was|are|were)|what's|kisne|kab|kahan|kaun|kitn[aei]|kis (?:saal|year|desh|state))\b/#)) && !low.contains(#/\b(?:i|i'm|my|me|mine|we|our|you|your|tu|tum|tera|tere|teri|tujhe|mera|mere|meri|mujhe|maine|main|hum|hamara|apna|apne|yaar|love|life|meaning|joke|should|think|feel|this|that|it)\b/#)
  }
  /// Worth working out rather than chatting about: a sum, a puzzle, a time to leave, something to explain.
  static func needsThought(_ t: String) -> Bool {
    let low = t.lowercased(), n = low.split(separator: " ").count
    let asks = low.contains(#/\?|\b(?:how|what|when|which|who|why|kitn[aei]|kab|kya|kaun|kyu|kyun|kyon|kaise|should|samjha\w*|explain|solve|calculate)\b/#)
    let hard = low.contains(#/\d|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|half|ek|do|teen|char|paanch|fark|difference|explain|samjha\w*|samajh|why does|why is|how does|how do|kyu hota|kyun hota|kaise kaam|complexity|formula|algorithm|array|stack|queue|linked list|tree|taller|heavier|older|faster|bigger|shortest|tallest|belong|next)\b/#)
    return n > 4 && asks && hard && !advice(t)
  }
  /// "in Preview zoom in", "Calendar mein aaj pe jao": an app he has, and something to do in it.
  static func inApp(_ t: String, _ apps: [String]) -> Order? {
    let low = t.lowercased()
    guard let app = apps.sorted(by: { $0.count > $1.count }).first(where: { low.hasPrefix("in \($0.lowercased()) ") || low.hasPrefix("\($0.lowercased()) mein ") || low.hasPrefix("\($0.lowercased()) me ") }) else { return nil }
    let rest = low.replacing(#/^in /#, with: "").dropFirst(app.count).trimmingCharacters(in: .whitespaces).replacing(#/^(?:mein|me) /#, with: "")
    return rest.isEmpty || low.contains(#/\b(?:problem|issue|kya hai|kyu|kyun|why)\b/#) ? nil : .steps(app: app, goal: t)
  }
  /// Reads the model's line. What is not a known action, or names something you did not say, is unclear and does nothing.
  static func read(_ line: String, of said: String) -> Meaning {
    let f = (line.split(separator: "\n").first ?? "").split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    guard let act = f.first?.lowercased() else { return .unclear }
    let thing = f.count > 1 ? f[1] : "", real = verbatim(thing, in: said) ?? (thing.isEmpty || said.range(of: thing, options: .caseInsensitive) == nil ? nil : thing), level = Int(thing.filter(\.isNumber)).map { min($0, 100) }.flatMap { said.contains(#/\d/#) ? $0 : nil }
    func on(_ o: (String) -> Order) -> Meaning { real.map { .order(o($0.replacing(#/(?i)^(?:the|my|a|an) /#, with: ""))) } ?? .unclear }
    // What would interrupt you must have been named, not guessed from a mood.
    let must: [String: Regex<Substring>] = ["sleep": #/(?i)\b(?:sleep|sula|sulao|sula do|so ja\w*)\b/#, "lock": #/(?i)\b(?:lock|locked)\b/#, "restart": #/(?i)\b(?:restart|reboot)\b/#, "shutdown": #/(?i)\b(?:mac|macbook|laptop|computer|system|pc|shut ?down)\b/#, "wifi_off": #/(?i)\bwi-?fi|internet|net\b/#, "bluetooth_off": #/(?i)\bbluetooth\b/#]
    if let named = must[act], !said.contains(named) { return .talk }
    switch act {
    case "talk": return asksFact(said) ? .lookUp : .talk
    case "look_up": return .lookUp
    // "Rahul ne mujhe message kiya tha" tells, it does not ask.
    case "inbox" where !said.contains(#/(?i)\?|\b(?:any|new|koi|naya|naye|kya|what|did|read|check|show|unread|padh\w*|dikha\w*|suna\w*|aaya|aayi|aaye)\b/#): return .talk
    case "note", "remind", "agenda", "change", "recall", "inbox": return .job(act)
    case "calculate": return .sum(thing)
    case "security": return .shield(real)
    case "github": return .hub(HubAsk(rawValue: f.count > 2 ? f[2].lowercased() : "") ?? .overview, real)
    case "steps": return .order(.steps(app: real, goal: said))
    case "message": return .message(who: thing, words: f.count > 2 ? verbatim(f[2...].joined(separator: "|"), in: said).map { toTheEnd($0, in: said) } : nil)
    case "open": return on { .open($0) }
    case "close": return on { .quit($0) }
    case "find_file": return on { .find($0) }
    case "play_song": return on { .play($0) }
    case "web_search": return .lookUp // he reads and answers, unless you want the page
    case "youtube_search": return on { .search($0, youTube: true) }
    case "volume_set": return level.map { .order(.volume(.to($0))) } ?? .unclear
    case "brightness_set": return level.map { .order(.brightness(.to($0))) } ?? .unclear
    case "weather": return .order(.weather(real, tomorrow: said.lowercased().contains(#/\b(tomorrow|kal)\b/#)))
    case "news": return .order(.news(real))
    default: return plain[act].map { .order($0) } ?? .unclear
    }
  }
  private static let plain: [String: Order] = ["volume_up": .volume(.by(15)), "volume_down": .volume(.by(-15)), "mute": .mute(true), "unmute": .mute(false), "brightness_up": .brightness(.by(15)), "brightness_down": .brightness(.by(-15)), "dark_on": .dark(true), "dark_off": .dark(false), "wifi_on": .wifi(true), "wifi_off": .wifi(false), "bluetooth_on": .bluetooth(true), "bluetooth_off": .bluetooth(false),
    "pause": .media(.pause), "resume": .media(.play), "next_song": .media(.next), "previous_song": .media(.previous), "screenshot": .screenshot, "lock": .lock, "sleep": .sleep, "restart": .restart, "shutdown": .shutDown, "battery": .battery, "time": .time, "date": .date]
}
