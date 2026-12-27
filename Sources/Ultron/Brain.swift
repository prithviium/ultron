import Foundation

enum Lang: String { case hinglish, english }

/// Hindi or English? Decided in code from the words, so the answer always comes back in the language you used.
func language(of text: String) -> Lang {
  if text.unicodeScalars.contains(where: { (0x900...0x97F).contains($0.value) }) { return .hinglish }
  if text.lowercased().contains(#/\b(?:kar|khol|laga|chala|baja|bata|bhej|hata|suna|dikha|badha) (?:do|de|dena)\b/#) { return .hinglish }
  let words = text.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init), hindi = words.filter(hindiWords.contains).count
  return hindi >= 2 || (hindi == 1 && words.count <= 3) ? .hinglish : .english
}
private let hindiWords = Set("hata hatao mita mitao doon aaj aana aap aapka aaya abhi accha acha achha arey arre aur bahut bajao baje bana banao bata batao bhai bhi bohot bol bola bolo chai chal chalo daanta dena der dikhao dil dilana diya dost ek fir gaya gaye gayi ghar gussa haan hai hain ho hoga hoo hoon hu hua hui hum humein hun jaana jaldi jana jhagda ka kaam kab kaha kahan kaisa kaise kaisi kal kar karna karo karu karun kaun ke kha khana khol kholo ki kitna kitne kiya ko kuch kya kyu kyun lag laga lagta lekin lena liya maa mai main mat mei mein mera mere meri mujhe mujhko mummy na nahi nahin ne neend papa pata pe phir raat raha rahe rahi rakhna saamne sab sabke sabko samajh shaam shukriya subah sun suna sunao tera tere teri tha thak theek thi thik thoda toh tu tujhe tum tumhara tumhe wala wali ya yaad yaar zyada".split(separator: " ").map(String.init))

/// One thing that can hold a conversation. The app keeps the last few turns and hands them over.
protocol Talker: Sendable {
  /// facts: lines the answer must come from. mind: the time and what he knows about you, to use or not.
  func reply(to text: String, in lang: Lang, past: [Turn], facts: [String], mind: String) async throws -> String
  /// A question in any words, as plain English, and what to search for.
  func plan(_ question: String) async -> (question: String, search: String)
  func recollect(_ question: String, in lang: Lang) async throws -> String?
  /// Something to work out, not to look up; nil when he comes to no answer.
  func solve(_ question: String, past: [Turn], today: String, in lang: Lang) async throws -> String?
  /// The last sentence with "it" and "he" filled in from the talk before.
  func standalone(_ said: String, after past: [Turn]) async -> String
  func learn(from said: String, before: [Turn], today: String) async -> [String]
  /// The answer to a question from pages just read; nil when it is not there.
  func tell(_ question: String, from pages: [String], today: String, in lang: Lang) async throws -> String?
  /// The same Hinglish words in Hindi script, for the voice.
  func hindi(_ roman: String) async -> String
  /// "if he's coming" -> "Are you coming?": what to write when you ask him to ask someone.
  func question(_ about: String) async -> String
  /// What was meant, as one line for Grasp.read.
  func grasp(_ said: String) async -> String
  /// The moves towards a goal inside an app, for Steps.plan; and which of some names is meant.
  func moves(_ goal: String, app: String) async -> String
  func choose(_ what: String, of names: [String]) async -> Int?
}
/// meant: your words with "it" and "he" filled in, when that made a difference; what comes next leans on that.
struct Turn: Sendable, Codable { var you: String, jarvis: String, at = Date(), meant: String? = nil, shared: Bool? = nil } // shared: chat or a search, so it may go to the cloud as history

/// What he shows and what he says can differ: a list is read in full on screen, a title is spoken in Hindi script.
struct Reply: Sendable { var shown: String, spoken: String, lang: Lang, asking = false, yesNo = false
  /// What he keeps of it in mind instead of the words, when others wrote them (an issue's title) or they are nobody's business.
  var kept: String? = nil }
extension Reply {
  /// With no box to read, what he asks you to choose from (or to forget) has to be heard too.
  var full: String {
    guard spoken.contains(#/^(?:Which one|कौनसा|Should I forget|यह भूल)/#) else { return spoken }
    return ([spoken] + shown.split(separator: "\n").dropFirst().map(String.init)).joined(separator: " , ")
  }
}

@MainActor final class Brain {
  let talker: Talker, book: Notebook, planner: Planner, post: Post, hands: Hands, eyes: Eyes, octo: Octo?, sentry: Sentry?, now: () -> Date
  let memory: Mind
  private var past: [Turn] { memory.fresh(now()) }
  /// A question he asked. The next thing you say answers it, or drops it.
  private enum Open { case yes(() async throws -> (String, String)), time(String, Bool), title(Date, Bool), note, reminder, letter(Draft), send(Person, String, Bool), which([URL]), city(Bool), thing([Thing]), topic, hub(HubAsk?, String?, Lang) }
  /// A message being put together over several turns. options: people he just offered.
  struct Draft { var person: Person?, text: String?, via = false, options: [Person] = [] }
  var names: [Person] = [] // the people he knows, kept from the last look
  private var lastPerson: Person? // "tell her I'm late"
  private var open: (Open, Date)?
  /// Counts what was asked of him. An answer you interrupted may not leave a question behind: a later "yes" would agree to something you never saw.
  private var round = 0
  @TaskLocal private static var mine: Int?
  /// You called him again, or closed him. Closed, he forgets what he was asking.
  func interrupt(closing: Bool = false) { round += 1; halted = true; if closing { open = nil } }
  private var dropped: Person? // whose message was given up for something else: he says so
  /// You are dictating a message, and people stop to think while they do.
  var wantsWords: Bool { if case .letter(let d)? = open?.0 { d.person != nil } else { false } }
  var city: String? = UserDefaults.standard.string(forKey: "city") { didSet { UserDefaults.standard.set(city, forKey: "city") } } // yours, for the weather

  init(talker: Talker, book: Notebook = Notebook(), planner: Planner, post: Post, hands: Hands, eyes: Eyes, octo: Octo? = nil, sentry: Sentry? = nil, memory: Mind? = nil, now: @escaping () -> Date = Date.init) { self.eyes = eyes; self.octo = octo; self.sentry = sentry; self.memory = memory ?? Mind(); self.hands = hands; self.post = post; self.talker = talker; self.book = book; self.planner = planner; self.now = now }

  /// What the words alone settle, before the model is asked.
  static func quick(_ text: String) -> String? {
    let c = Letter.clean(text)
    if c.firstMatch(of: #/(?i)^(?!mujh|sab|us\b|un\b|in|is|ham|hum|kis)[\w'’]+( [\w'’]+)? ko (ek )?(whatsapp |message |pe )*(bol|bata|keh|message|msg|likh)(?!a\b|i\b)/#) != nil { return "message" } // "Rahul ko bolo ..."
    // "tell Rahul ...", "ask Maa ...", "send hi to Priya", but not "tell me a joke" or "ask me anything".
    if c.firstMatch(of: #/(?i)^(?:(?:tell|ask|message|msg|text|whats ?app|ping) (?!me\b|us\b|you\b|it\b|a\b|an\b|the\b|my\b|your|some|any|every|more\b|what|why|how|which|when|where|who|that\b|about\b|if\b|to\b|is\b|pe\b|par\b|kholo|khol\b|band\b|open\b|aaya|kar)\w+|(?:message|msg|text|whats ?app) (?:me|myself)\b|(?:send|write|drop) .+ to (?!me\b|do\b)\w+|(?:tell|ask) my \w+ )/#) != nil { return "message" }
    if c.firstMatch(of: #/(?i)^(?:send|write|drop|bhejo?|reply)\b.*\b(?:message|msg|whats ?app|text|to)\b|^(?:ek )?(?:message|msg|whats ?app) (?:bhej|kar|send|likh)|^(?:usko|unko) (?:bolo|bol do|bata do|message|msg|whats ?app)|^[\w'’]+( [\w'’]+)? ko .*\bbhej(o|na| do| de| dena)\b/#) != nil { return "message" }
    if text.firstMatch(of: #/(?i)^(please )?(note down\b|note kar|yaad rakh|likh (lo|le|na)\b|likhna |remember (that|my)\b)/#) != nil { return "note" }
    if text.firstMatch(of: #/(?i)^(please )?remind me\b|\byaad dila|^(?:please )?(?:add|put|schedule|create)\b.*\bcalendar\b|\bcalendar (?:mein|me|main|pe) (?:daal|add|rakh|likh)/#) != nil { return "remind" }
    if text.firstMatch(of: #/(?i)\b(reminder|note)\b.*\b(done|finished|complete|delete|remove|cancel|erase|ho gaya|ho gayi|kar diya|kar liya|hata|hatao|mita|mitao)\b|\b(delete|remove|cancel|mark|erase|forget|hata|mita)\b.*\b(reminder|note)\b/#) != nil { return "change" }
    if text.firstMatch(of: #/(?i)\b(any|new|unread|koi|naya|naye|kisi ka)\b.*\b(messages?|msgs?|whats ?apps?)\b|\b(messages?|msgs?)\b.*\b(aaya|aaye|aayi|padho|padh|sunao)\b|\bread\b.*\bmessages?\b|\blast message (from|of)\b|^(?!main)\w+( \w+)? ne kya (bola|likha|bheja|kaha)\b|^what did (?!i\b|you\b|we\b)\w+( \w+)? (say|write|send|text|reply)\b/#) != nil { return "inbox" }
    if text.firstMatch(of: #/(?i)^(what|which|show|list|read|mere|kya)\b.*\b(reminders|plans|meetings|events|my calendar)\b/#) != nil { return "agenda" }
    if text.firstMatch(of: #/(?i)^(?:please )?(?:forget (?!it$|it\.$|to\b)|(?:sab(?: kuch)? |yeh |woh )?(?:bhool|bhul) ja\w*(?: (?:ki|sab|jo|yeh|woh)\b.*)?$|(?:delete|clear|erase) your memory)/#) != nil { return "forget" }
    if text.firstMatch(of: #/(?i)\bwhat (?:do|all do) you (?:know|remember) about (?:me|my)\b|\bmere (?:baare|bare) mein\b.*\b(?:pata|yaad|jaant\w*)\b|\bwhat did (?:we|i) (?:talk|tell|say)\b|\b(?:humne|maine) (?:\w+ ){0,2}kya (?:bataya|bola|kaha|baat)\b|\bdo you remember\b|^(?:do|did|am|where do|what do|who do) i (?!need|have|look|really|even|sound|seem|go now)\w+ \w+|^what(?:'s| is) my (?!problem|fault)\w+|^(?:mera|meri|mere) (?:\w+ ){1,3}(?:kya|kaun|kab|kahan) (?:hai|hain|tha|thi)$|\byaad hai (?:na|kya)\b/#) != nil { return "recall" }
    if text.firstMatch(of: #/(?i)^\W*(?:please |can you )?(?:search|search for|search something|search for something|kuch search kar(?:o|na hai)?|search kar(?:o|na hai)?)(?: (?:for me|please|karo))?\W*$/#) != nil { return "ask what" }
    if Order.readAll(text) != nil { return "mac" }
    return nil
  }

  func answer(_ text: String) async -> Reply {
    let lang = language(of: text); var r: Reply; round += 1; dropped = nil; sharable = false; let before = open
    do { r = try await Self.$mine.withValue(round) { try await handle(text, lang) } } catch {
      print("brain: \(error)"); r = sorry(error, lang)
      switch error as? PostTrouble { case nil, .notSent, .stopped: break; default: if open == nil, dropped == nil { switch before?.0 { // WhatsApp could not be read: what you had so far is kept, and shown again
        case .send(let p, let words, let via): let q = await check(p, words, via, lang); r.shown += "\n" + q.shown; r.spoken += " " + q.spoken; r.asking = true; r.yesNo = true
        case .letter: open = before; r.asking = true
        default: break } } }
    }
    if let p = dropped { let en = lang == .english; r.shown = (en ? "Not sent to \(p.name).\n" : "\(p.name) ko nahi bheja.\n") + r.shown; r.spoken = (en ? "I didn't send \(p.name)'s message. " : "\(p.name) वाला message नहीं भेजा। ") + r.spoken }
    memory.heard(Turn(you: text, jarvis: r.kept ?? r.spoken, at: now(), meant: meaning == text ? nil : meaning, shared: sharable && !Cloud.stays(text) ? true : nil))
    return r
  }
  private var today: String { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEEE d MMMM yyyy"; return f.string(from: now()) }
  /// What a friend has in mind while talking: the hour, and what he knows about you.
  private func mind(_ text: String) -> String {
    let h = Calendar.current.component(.hour, from: now()), part = h < 4 ? "deep night" : h < 7 ? "early morning" : h < 12 ? "morning" : h < 17 ? "afternoon" : h < 21 ? "evening" : "night", known = memory.about(text).map(Notebook.plain)
    return "It is \(today), \(now().formatted(.dateTime.hour().minute().locale(Locale(identifier: "en_GB")))), \(part)." + (known.isEmpty ? "" : " You remember: " + known.joined(separator: "; "))
  }
  /// After he has answered, so it never keeps you waiting. Secrets are not for remembering.
  func reflect(on text: String) async {
    guard worthIt, text.split(separator: " ").count > 2, text.firstMatch(of: #/(?i)\b(password|passcode|otp|pin|cvv|card number|aadhaar|upi)\b/#) == nil else { return }
    let new = await talker.learn(from: text, before: Array(past.dropLast().suffix(1)), today: today); if !new.isEmpty { memory.learn(new, on: now()) }
  }
  private var worthIt = false // only when you were telling him something
  private var sharable = false
  private var meaning = "", lookedUp = false
  var looking: (Lang) -> Void = { _ in } // tells the window that this takes a few seconds

  /// "forget what I said about the exam", "sab bhool ja"
  private func forget(_ text: String, _ lang: Lang) -> Reply {
    if text.contains(#/(?i)\b(everything|all|sab|sab kuch|sabkuch|memory)\b/#) {
      return ask(.yes { [memory] in memory.forgetAll(); return ("Done. I've forgotten our talks and everything about you. Your notes are still there.", "ठीक है, हमारी बातें और तेरे बारे में सब भूल गया। Notes अभी भी हैं।") }, { var r = say(lang, "Forget everything I know about you, and all our talks?", "तेरे बारे में सब कुछ और हमारी सारी बातें भूल जाऊँ?", asking: true); r.yesNo = true; return r }())
    }
    let hit = Notebook.matching(text, in: memory.facts)
    guard !hit.isEmpty else { return say(lang, "I don't have anything like that in mind.", "ऐसा कुछ मुझे याद ही नहीं है।") }
    return ask(.yes { [memory] in memory.forget(hit); return ("Forgotten.", "भूल गया।") }, Reply(shown: (lang == .english ? "Forget this?\n" : "Yeh bhool jaoon?\n") + hit.prefix(4).map(Notebook.plain).joined(separator: "\n"), spoken: lang == .english ? "Should I forget this?" : "यह भूल जाऊँ?", lang: lang, asking: true, yesNo: true))
  }

  private func say(_ lang: Lang, _ en: String, _ hi: String, asking: Bool = false) -> Reply { let t = lang == .english ? en : hi; return Reply(shown: roman(t), spoken: t, lang: lang, asking: asking) }
  private func ask(_ q: Open, _ r: Reply) -> Reply { if Self.mine ?? round == round { open = (q, now()) }; return r }

  private func handle(_ text: String, _ lang: Lang) async throws -> Reply {
    let waiting = open.flatMap { now().timeIntervalSince($0.1) < 120 ? $0.0 : nil }
    if waiting == nil, case .send(let p, let words, let via)? = open?.0, Self.isYes(text) { return await check(p, words, via, lang) } // too long ago to be sure: asked again
    open = nil; if past.isEmpty { lastPerson = nil } // "her" is someone from this talk
    let link = lastLink; lastLink = nil
    it = subject; subject = nil
    if let waiting {
      if case .hub = waiting, Self.isNo(text) { gitHubAllowed = false; return say(lang, "Okay, I'll stay out of it. Say \"connect GitHub\" if you change your mind.", "ठीक है, नहीं देखूँगा। मन बदले तो बोल, GitHub connect करो।") }
      if Self.isNo(text) { return say(lang, "Okay, leaving it.", "ठीक है, रहने देते हैं।") }
      switch waiting {
      case .yes(let act): if Self.isYes(text) { let (en, hi) = try await act(); return say(language(of: past.last?.you ?? text), en, hi) }
      case .time(let title, let event): if let d = When.find(in: text, now: now()).date { return try await plan(title, d, event, lang) }
      case .title(let d, let event): return try await plan(strip(text, "remind"), d, event, lang)
      case .note: return try await write(text, lang)
      case .reminder: return try await remind(text, lang)
      case .which(let urls):
        let count = Self.ordinal(text, urls.count)
        if let u = count.flatMap({ urls.indices.contains($0) ? urls[$0] : nil }) ?? urls.first(where: { if case .one(let p) = pick(text, from: urls.map { Person(name: $0.deletingPathExtension().lastPathComponent) }) { $0.deletingPathExtension().lastPathComponent == p.name } else { false } }) ?? (Self.isYes(text) && urls.count == 1 ? urls[0] : nil) { return try await show(u, lang) }
      case .hub(let what, let repo, let l): if Self.isYes(text) { gitHubAllowed = true; return try await gitHub(what, repo, l) }
      case .topic: return Self.quick(text) == "mac" ? try await act(Order.readAll(text)!, lang) : try await lookUp(Letter.clean(text), lang)
      case .thing(let some):
        if let n = Self.ordinal(text, some.count) { return try await click(some[n], lang) }
        if case .one(let t) = Steps.find(text, in: some) { return try await click(t, lang) }
      case .city(let tomorrow): if Self.quick(text) == nil, text.split(separator: " ").count <= 4 { return try await weather(text.replacing(#/(?i)^(?:in|at|i live in|main)\s+|\s+(?:mein|me|main|ka|ki|hai|hoon|rehta|rehti)\b.*$|[.!?]/#, with: ""), tomorrow, lang) }
      case .letter(let d): if let r = try await fill(d, text, lang) { return r }; if d.text != nil { dropped = d.person ?? d.options.first }
      case .send(let p, let words, let via): if let r = try await confirm(p, words, via, text, lang) { return r }; dropped = p
      }
    }
    if let r = try await followUp(text, lang) { return r }
    // A yes to nothing. Left to the model, he would say "Okay, sent."
    if waiting == nil, Self.isSend(text), text.contains(#/(?i)\b(?:send|bhej\w*)\b/#) || past.last.map({ !$0.jarvis.contains("?") }) ?? true { return text.contains(#/(?i)^\W*(?:ok|okay|theek hai)\W*$/#) ? say(lang, "Cool.", "ठीक है।") : say(lang, "Nothing is waiting for a yes.", "अभी कुछ बाकी नहीं है जिसे हाँ चाहिए।") }
    if let link, now().timeIntervalSince(link.1) < 180, let m = text.wholeMatch(of: #/(?i)\W*(?:open|show|show me|kholo|khol do|dikhao)(?: (?:it|that|this|them|me|isko|ise|usko|the (?:issue|repo|pull request|commit|page)|on (?:the )?(?:site|github)|github))*(?: (?:in|on) (\w+))?\W*|\W*(?:isko|ise|usko|yeh) (?:kholo|khol do|dikhao|open karo)\W*/#) {
      let apps = hands.apps(); var with: URL?; if let b = m.1, case .one(let p) = pick(Order.nicknames[b.lowercased()] ?? String(b), from: apps.keys.sorted().map { Person(name: $0) }) { with = apps[p.name] }
      try await hands.open(URL(string: link.0)!, with: with); return say(lang, "It's open.", "खोल दिया।")
    }
    if text.contains(#/(?i)\b(?:connect|link|sign in to|login to|log in to)\b.*\bgit ?hub\b|\bgit ?hub\b.*\b(?:connect|jod|jodo|login)\b/#), !text.contains(#/(?i)\bdis/#) { return offerGitHub(nil, nil, lang) }
    if text.contains(#/(?i)\b(?:disconnect|forget|stop (?:checking|looking at))\b.*\bgit ?hub\b/#) { gitHubAllowed = false; hub = nil; repoNames = []; return say(lang, "Done, I won't look at your GitHub any more.", "ठीक है, अब तेरा GitHub नहीं देखूँगा।") }
    if octo != nil, !["message", "note", "remind", "change"].contains(Self.quick(text) ?? "") {
      if let g = HubAsk.read(text, repoNames) { return try await gitHub(g.what, g.repo, lang) }
      if let w = lastHub, let m = text.wholeMatch(of: #/(?i)\W*(?:and|aur|what about|how about) (?:the |on |in )?([\w.\/ -]{2,40}?)(?: (?:ka|ki|ke|repo|repository))*\W*/#), case .one(let p) = pick(String(m.1), from: repoNames.map { Person(name: $0) }) { return try await gitHub(w, p.name, lang) }
    }
    if sentry != nil, !["message", "note", "remind", "change"].contains(Self.quick(text) ?? ""), let g = GuardAsk.read(text, Array(dirs.keys)) { return try await guardWork(g, lang) }
    lastHub = nil
    let talker = talker, before = past, quick = Self.quick(text), wasLookUp = lookedUp; worthIt = false; lookedUp = false; meaning = text
    if quick == "mac" { return try await act(Order.readAll(text)!, lang) }
    var want = quick ?? "chat", meant: Grasp.Meaning?, whole = text
    if quick == nil {
      let said = Letter.clean(text), mine = text.contains(#/(?i)\b(?:i|i'm|my|mine|mera|meri|mere|main|mujhe|maine)\b/#)
      let leans = !before.isEmpty && (text.split(separator: " ").count <= 7 || text.contains(#/(?i)\b(it|its|he|she|his|her|him|they|them|their|that|this|there|same|again|uska|uski|uske|usne|usko|iska|iski|unka|unki|wahan|woh|wo|yeh|phir se|search|online)\b/#)) && (!mine || text.contains(#/(?i)\b(?:he|she|him|her|it|that|uska|uski|usne|usko|search)\b/#))
      // A plain question about the world needs no thinking over: straight to the search.
      if Grasp.asksFact(said), !text.contains(#/(?i)\d.*(?:%|percent|plus|minus|times|divided|into|[+*\/x])/#), !leans || !text.contains(#/(?i)\b(?:it|its|he|she|his|her|him|they|them|their|that|this|there|same|uska|uski|uske|usne|usko|iska|iski|unka|unki|wahan|woh|wo|yeh)\b/#) && said.split(separator: " ").count > 4 { return try await lookUp(said, lang) }
      whole = leans ? Letter.clean(await talker.standalone(Letter.clean(text, message: true), after: before)) : said // with its "and": "and Messi?"
      // "and Messi?" after a question about the world is that question again, about Messi.
      if wasLookUp, let last = before.last, let m = whole.wholeMatch(of: #/(?i)(?:what about|how about|and|aur) (.{2,40}?)\??/#) { whole = "\(last.meant ?? last.you) (the same question, but about \(m.1))"; meaning = whole; return try await lookUp(whole, lang) }
      if whole != said { print("meant: \(whole)"); meaning = whole }
      var m = Grasp.read(await talker.grasp(whole), of: whole)
      let vague = if case .order(.open) = m { true } else { m == .unclear || m == .talk || m == .job("agenda") }
      if vague, let o = Grasp.inApp(whole, Array(hands.apps().keys)) { m = .order(o) }
      meant = if case .message = m, whole != said { nil } else { m }
      switch m {
      case .message: want = "message"
      case .order(let o):
        let named = text.contains(#/(?i)\b(message|msg|whats ?app)\b/#) && Grasp.person(in: text, names) != nil // "to Rahul on WhatsApp" opens nothing
        if named { want = "message"; meant = nil } else { return try await act([o], lang) }
      // Your own notes come first when one is about it ("mera rent kitna hai"); the rest of the world is looked up.
      case .lookUp: if Grasp.advice(whole) { break }; if mine, !Notebook.matching(text, in: book.notes + memory.facts).isEmpty { want = "recall" } else { return try await lookUp(whole, lang) }
      case .sum(let sum): if let n = Web.sum(sum) { return say(lang, "That's \(n).", "\(n) होता है।") }
      case .hub(let what, let repo): if octo != nil { return try await gitHub(what, repo, lang) }; want = "chat"
      case .shield(let what): if sentry != nil { let named = what.flatMap { w in dirs.keys.first { $0.lowercased() == w.lowercased() } }; return try await guardWork(named.map { .project($0) } ?? (whole.lowercased().contains(#/\b(?:mac|macbook|laptop|computer)\b/#) ? .mac : .all), lang) }; want = "chat"
      case .job(let kind): if kind == "recall", !mine, Grasp.asksFact(whole) { return try await lookUp(whole, lang) }; want = kind
      case .talk: break
      case .unclear: if Grasp.asksFact(whole) { return try await lookUp(whole, lang) }
      }
    }
    // "Mera rent kitna hai?" sounds like chat; it is a question for the notebook when a note is about it.
    if want == "chat", text.contains("?") || text.lowercased().contains(#/\b(kya|kitn[aei]|kab|kahan|kaun|kis|what|when|where|who|which|how much|how many)\b/#), !Notebook.matching(text, in: book.notes).isEmpty { want = "recall" }
    switch want {
    case "forget": return forget(text, lang)
    case "ask what": return ask(.topic, say(lang, "Sure, search for what?", "ठीक है, क्या ढूँढूँ?", asking: true))
    case "chat" where Grasp.needsThought(whole):
      worthIt = true; sharable = true; if let t = try await talker.solve(whole, past: before, today: today + ", " + now().formatted(.dateTime.hour().minute().locale(Locale(identifier: "en_GB"))), in: lang) { return Reply(shown: roman(t), spoken: t, lang: lang) }; fallthrough
    case "chat": worthIt = true; let known = mind(text); sharable = !Cloud.stays(known); let t = try await talker.reply(to: text, in: lang, past: before, facts: [], mind: known); return Reply(shown: roman(t), spoken: t, lang: lang)
    case "note":
      let what = strip(text, "note")
      return what.isEmpty ? ask(.note, say(lang, "Sure, what should I write down?", "हाँ बोल, क्या लिखूँ?", asking: true)) : try await write(what, lang)
    case "recall":
      let all = book.notes, close = Notebook.matching(text, in: all)
      // shortcut: the notes that match, plus the newest 30; when there are hundreds, search them properly.
      let facts = (close + all.suffix(30).filter { !close.contains($0) } + memory.about(text)).map(Notebook.plain) + memory.talks(text, now())
      if facts.isEmpty { return say(lang, "Nothing yet, honestly. Tell me a bit about yourself?", "सच बोलूँ तो अभी कुछ नहीं पता। थोड़ा अपने बारे में बता?") } // never make something up about you
      let t = try await talker.reply(to: text, in: lang, past: before, facts: facts, mind: ""); return Reply(shown: roman(t), spoken: t, lang: lang)
    case "remind": return try await remind(text, lang)
    case "agenda": return try await agenda(text, lang)
    case "change": return try await change(text, lang)
    case "message": return try await message(text, meant, lang)
    case "inbox": return try await inbox(text, lang)
    default: return say(lang, "I didn't get that. Say it another way?", "समझा नहीं। और तरह से बोल?")
    }
  }

  private func remind(_ text: String, _ lang: Lang) async throws -> Reply {
    let w = When.find(in: text, now: now()), title = strip(w.rest, "remind"), low = text.lowercased()
    let event = low.contains("calendar") || (low.contains(#/\b(meeting|appointment|event)\b/#) && !low.contains(#/remind|yaad/#))
    if title.isEmpty {
      guard let d = w.date else { return ask(.reminder, say(lang, "Remind you of what, and when?", "क्या याद दिलाऊँ, और कब?", asking: true)) }
      return ask(.title(d, event), say(lang, "What should I remind you about?", "क्या याद दिलाऊँ?", asking: true))
    }
    guard let d = w.date else { return ask(.time(title, event), say(lang, "Sure. When?", "ठीक है। कब?", asking: true)) }
    return try await plan(title, d, event, lang)
  }

  private func write(_ what: String, _ lang: Lang) async throws -> Reply {
    try book.add(what, now: now())
    return lang == .english ? Reply(shown: "Got it, written down: \(what)", spoken: "Got it, written down.", lang: lang) : Reply(shown: "Likh liya: \(what)", spoken: "लिख लिया।", lang: lang)
  }

  private func plan(_ title: String, _ d: Date, _ event: Bool, _ lang: Lang) async throws -> Reply {
    if event { try await planner.addEvent(title, at: d) } else { try await planner.remind(title, at: d) }
    let when = When.say(d, lang, now: now())
    if lang == .english { return Reply(shown: event ? "In your calendar \(when): \(title)" : "I'll remind you \(when): \(title)", spoken: event ? "Done, it's in your calendar \(when)." : "Sure, I'll remind you \(when).", lang: lang) }
    let t = event ? "Calendar में डाल दिया, \(when)" : "ठीक है, \(when) याद दिला दूँगा"
    return Reply(shown: roman(t) + ": \(title)", spoken: t + "।", lang: lang)
  }

  private func agenda(_ text: String, _ lang: Lang) async throws -> Reply {
    let cal = Calendar.current, today = cal.startOfDay(for: now()), low = text.lowercased(), asked = When.find(in: text, now: now()).date.map(cal.startOfDay)
    let from = asked.flatMap { $0 > today ? $0 : nil } ?? .distantPast, days = low.contains(#/week|hafte|hafta/#) ? 7 : low.contains(#/today|aaj/#) ? 1 : 2
    let until = asked.flatMap { $0 > today ? cal.date(byAdding: .day, value: 1, to: $0) : nil } ?? cal.date(byAdding: .day, value: days, to: today)!
    let all = try await planner.plans(until: until, events: true).filter { p in p.date.map { $0 >= from } ?? (from == .distantPast) }
    guard !all.isEmpty else { return say(lang, "Nothing there, you're free.", "कुछ नहीं है, तू free है।") }
    let lines = all.prefix(12).map { p in (p.date.map { When.say($0, lang, now: now()) + ": " } ?? "") }
    let shown = zip(lines, all).map { roman($0) + $1.title }.joined(separator: "\n") + (all.count > 12 ? "\n+ \(all.count - 12)" : "")
    var spoken: [String] = []
    for (when, p) in zip(lines, all).prefix(4) { spoken.append(when.replacingOccurrences(of: ":  ", with: ", ").replacingOccurrences(of: ": ", with: ", ") + (await title(p.title, lang))) }
    if all.count > 4 { spoken.append(lang == .english ? "And \(all.count - 4) more on the screen" : "और \(all.count - 4) screen पर हैं") }
    return Reply(shown: shown, spoken: spoken.joined(separator: ". ") + ".", lang: lang)
  }

  /// Titles are saved the way you said them; Hinglish ones are put in Hindi script to be read aloud.
  func title(_ t: String, _ lang: Lang) async -> String { lang == .hinglish || language(of: t) == .hinglish ? await talker.hindi(t) : t }

  private func change(_ text: String, _ lang: Lang) async throws -> Reply {
    let delete = text.lowercased().contains(#/delete|remove|cancel|erase|forget|clear|hata|mita|nikaal/#), notesOnly = text.lowercased().contains(#/\bnotes?\b/#)
    let plans = notesOnly ? [] : try await planner.plans(until: .distantFuture, events: false), hit = Notebook.matching(text, in: plans.map(\.title)), found = plans.filter { hit.contains($0.title) }
    let notes = found.isEmpty && delete ? Notebook.matching(text, in: book.notes) : []
    if Set(found.map(\.title)).count > 1 || notes.count > 1 {
      let names = (found.map(\.title) + notes.map(Notebook.plain)).prefix(5).joined(separator: "\n")
      return Reply(shown: (lang == .english ? "Which one?\n" : "Kaunsa wala?\n") + names, spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang)
    }
    if let p = found.first {
      if !delete { try await planner.finish(p.id); return Reply(shown: (lang == .english ? "Done, ticked off: " : "Ho gaya, tick kar diya: ") + p.title, spoken: lang == .english ? "Nice, ticked off." : "बढ़िया, tick कर दिया।", lang: lang) }
      return ask(.yes { [planner] in try await planner.delete(p.id); return ("Deleted.", "हटा दिया।") },
        Reply(shown: lang == .english ? "Delete the reminder \"\(p.title)\"?" : "Reminder \"\(p.title)\" hata doon?", spoken: lang == .english ? "Delete that reminder?" : "यह reminder हटा दूँ?", lang: lang, asking: true, yesNo: true))
    }
    if let n = notes.first {
      return ask(.yes { [book] in try book.remove(n); return ("Deleted.", "हटा दिया।") },
        Reply(shown: lang == .english ? "Delete the note \"\(Notebook.plain(n))\"?" : "Note \"\(Notebook.plain(n))\" hata doon?", spoken: lang == .english ? "Delete this note?" : "यह note हटा दूँ?", lang: lang, asking: true, yesNo: true))
    }
    return say(lang, "I couldn't find that one.", "वो मुझे मिला नहीं।")
  }

  /// "the second one", "pehla wala" -> which of the names he just offered.
  static func ordinal(_ text: String, _ count: Int) -> Int? {
    let all = text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).compactMap { w in ["1": 0, "first": 0, "pehla": 0, "pehli": 0, "pehle": 0, "one": 0, "ek": 0, "upar": 0, "2": 1, "second": 1, "two": 1, "doosra": 1, "doosri": 1, "dusra": 1, "dusri": 1, "3": 2, "third": 2, "three": 2, "teesra": 2, "teesri": 2, "teen": 2, "4": 3, "fourth": 3, "four": 3, "chautha": 3, "chauthi": 3, "5": 4, "fifth": 4, "five": 4, "last": count - 1][String(w)].map { (w, $0) } }, n = (all.first { !["one", "ek"].contains($0.0) } ?? all.first)?.1 // "the fourth one"
    return n.flatMap { (0..<count).contains($0) ? $0 : nil }
  }

  private func person(_ who: String, _ people: [Person]) -> Pick { who.wholeMatch(of: Letter.pronoun) != nil ? lastPerson.map { .one($0) } ?? .none : pick(who, from: people) }

  /// Any sentence that asks for a message. Who: a name you know, anywhere in it. What: the model points at your words. The quick rules help when either is silent.
  private func message(_ text: String, _ meant: Grasp.Meaning?, _ lang: Lang) async throws -> Reply {
    let said = Letter.clean(text), l = Letter.read(text), via = l?.viaMessages ?? false, people = try await post.people(whatsApp: !via)
    if let l, l.isQuestion || said.contains(#/(?i) se (?:pooch|puch)/#), person(l.split(people).who, people) != .none { return try await write(letter: l, lang) } // "ask Rahul if he's coming"
    // "mujhe message bhejo ki doodh lana hai"
    if let w = text.firstMatch(of: #/(?i)^\W*(?:\w+,? )?(?:mujhe|mujhko|khud ko) (?:ek )?(?:whats ?app (?:pe |par )?)?(?:message |msg )?(?:bhej|kar|likh)(?:o|na|do|de)?(?: do| de| dena)?(?: ki)? (.+)$/#)?.1, text.contains(#/(?i)\b(?:message|msg|whats ?app)\b/#), !text.contains(#/(?i)\b(?:karna|bhejna|likhna)\b/#), case .one(let own) = pick("myself", from: people) { return await go(own, String(w), via, lang) }
    let m: Grasp.Meaning = if let meant { meant } else { Grasp.read(await talker.grasp(said), of: said) }, hit = Grasp.person(in: said, people)
    var who = hit?.who ?? .none, words: String?
    if case .message(let name, let w) = m {
      words = w.flatMap { $0.split(separator: " ").allSatisfy { Respect.isTitle($0) } ? nil : Letter.tidy($0) } // "ma'am" alone is how you speak of her, not what you want to say
      if who == .none { who = name.lowercased() == "myself" ? Letter.toSelf(text) ? pick("myself", from: people) : .none : person(name, people) }
    } else if let l, person(l.split(people).who, people) != .none { return try await write(letter: l, lang) } else if let hit { words = Grasp.words(before: hit.before, after: hit.after) }
    if words == nil, case .one(let p) = who, p.name.hasSuffix("(You)"), let m = said.firstMatch(of: #/(?i)\b(?:myself|me) to (.+)$/#) { words = String(m.1) } // "a message to myself to buy milk"
    switch who {
    case .one(let p): return await go(p, words, via, lang)
    case .many(let n): return offer(n.compactMap { x in people.first { $0.label == x } }, words, via, lang)
    case .none:
      if let l { return try await write(letter: l, lang) }
      if case .message(let name, _) = m, !name.isEmpty, name.lowercased() != "myself" { return try await address(name, words, via, lang) }
      return ask(.letter(Draft(text: words, via: via)), say(lang, "Sure. Who should I send it to?", "ठीक है। किसको भेजूँ?", asking: true))
    }
  }
  /// Surely for the Mac, even while a message is being written: a switch, or an app you have. "Open the door" is something to tell Rahul.
  private func isOrder(_ text: String) -> Bool {
    Order.readAll(text)?.allSatisfy { o in
      switch o { case .volume, .mute, .brightness, .dark, .wifi, .bluetooth, .media, .screenshot, .lock: true; case .open(let a): hands.apps().keys.contains { $0.lowercased() == a.lowercased() }; default: false }
    } ?? false
  }
  /// He has just shown a message and asked whether to send it. nil: it was about something else.
  private func confirm(_ p: Person, _ words: String, _ via: Bool, _ text: String, _ lang: Lang) async throws -> Reply? {
    let c = Letter.clean(text), few = c.split(separator: " ").count <= 4
    if Self.isSend(text) { return try await send(p, words, via, text, lang) }
    if few, c.contains(#/(?i)\b(?:delete|hata)\b|हटा/#) || c.contains(#/(?i)^(?:no|nahi|nahin|don'?t|do not|mat)\b.*\b(?:send|bhej\w*)\b(?: (?:it|that|yet|now|abhi))*$|^abhi (?:nahi|mat)\b/#) { return say(lang, "Okay, leaving it.", "ठीक है, रहने देते हैं।") }
    // "haan?", "what?", "ruko": you did not get it, or are thinking. Asked again, nothing lost.
    if text.contains("?") && Self.isSend(text.replacing("?", with: "")) || c.contains(#/(?i)^(?:what|kya|pardon|sorry|huh|repeat|(?:say|read) (?:it|that) again|phir se(?: bol\w*)?|dobara bol\w*|what did you say|kya bol[ae]|wait|ruk\w*|hold on|ek (?:minute|second)|one (?:minute|second))\W*$/#) { return await check(p, words, via, lang) }
    let rest = c.replacing(#/(?i)^(?:no|nope|nahi|nahin|na|not (?:him|her))[, ]+/#, with: ""), l = Letter.read(rest), new = Letter.isRequest(rest), people = try await post.people(whatsApp: !via), who = l?.split(people), to = who.map { person($0.who, people) } ?? .none
    if !new {
      // "yes, send it to Rahul"; "no, send it to Maa", "nahi, Maa ko": the same words, someone else.
      if let who, who.text == nil, rest.contains(#/(?i)^(?:(?:yes|yeah|haan|ok|okay)[, ]+)?(?:send|bhej)/#) { return rest == c && (who.who.wholeMatch(of: Letter.pronoun) != nil ? to : exactly(who.who, people)) == .one(p) && (via || l?.viaMessages == false) ? try await send(p, words, via, text, lang) : try await address(who.who, words, via || l?.viaMessages == true, lang) }
      let other = rest.replacing(#/(?i)^(?:to|for) | ko$/#, with: ""); if other.split(separator: " ").count <= 3, case .one = exactly(other, people) { return try await address(other, words, via, lang) }
    }
    if let m = text.firstMatch(of: #/(?i)^\W*(?:(?:and |also )?add|aur (?:bhi )?(?:bolo|bol do|likho|likh do))\s+(?:that |ki )?(.+)$/#) { return await check(p, words + " " + m.1, via, lang) }
    // "nahi, bolo kal aaunga" / "no, say I'll come tomorrow": the same person, new words.
    if let m = text.firstMatch(of: #/(?i)^(?:no|nope|nahi|nahin|na|wait|change it|actually)?[, ]*(?:instead )?(?:say|write|make it|change it to|bolo|bol|likho|likh)\s+(?:that |ki )?(.+)$/#), !m.1.contains(#/(?i)^(?:an? |the |my |ek )?(?:whats ?app |text )?(?:message|msg|text|note|reply)\b/#) { return await check(p, String(m.1), via, lang) }
    if let l, to == .one(p) { if who?.text == nil { dropped = p }; return try await write(letter: l, lang) } // "tell her I'm late", "send a WhatsApp message to Kavita": begun anew
    if new || isOrder(text) || ["message", "remind", "note", "change", "inbox", "agenda"].contains(Self.quick(text) ?? "") || HubAsk.read(text, repoNames) != nil || GuardAsk.read(text, Array(dirs.keys)) != nil { return nil }
    // Half a yes, or something about sending: never taken for the message, never for a yes.
    if c.contains(#/(?i)^(?:yes|yeah|yep|haan|han|sure)\b|\b(?:send|bhej\w*)\b/#) || text.contains(#/(?i)^\W*(?:ok|okay)\b/#) { return await check(p, words, via, lang) }
    var r = await check(p, Letter.words(text), via, lang); r.shown = (lang == .english ? "Changed it. " : "Badal diya. ") + r.shown; return r
  }
  private func send(_ p: Person, _ words: String, _ via: Bool, _ text: String, _ lang: Lang) async throws -> Reply {
    guard Self.mine ?? round == round else { throw PostTrouble.stopped }
    halted = false
    do { if via { try await post.iMessage(words, to: p) } else { try await post.whatsApp(words, to: p) } } catch let e as PostTrouble {
      switch e { case .notSent, .stopped: throw e; default: break } // it may have gone out: never tried again by himself
      var r = sorry(e, lang); r.shown += lang == .english ? "\nSay \"send it\" to try again." : "\nPhir se bhejna ho to bol \"bhej do\"."; r.asking = true; r.yesNo = true
      return ask(.send(p, words, via), r)
    }
    lastPerson = p
    let l = language(of: past.last { language(of: $0.you) == .hinglish }?.you ?? text) == .hinglish && lang == .hinglish ? Lang.hinglish : lang
    return Reply(shown: l == .english ? "Sent to \(p.name)." : "Bhej diya \(p.name) ko.", spoken: l == .english ? "Sent." : "भेज दिया।", lang: l)
  }
  private func offer(_ some: [Person], _ words: String?, _ via: Bool, _ lang: Lang) -> Reply {
    let few = Array(some.prefix(5))
    return ask(.letter(Draft(text: words, via: via, options: few)), Reply(shown: (lang == .english ? "Which one?\n" : "Kaunsa?\n") + few.enumerated().map { "\($0.offset + 1). \($0.element.label)" }.joined(separator: "\n"), spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang, asking: true))
  }

  private func write(letter l: Letter, _ lang: Lang) async throws -> Reply {
    let (who, words) = l.split(try await post.people(whatsApp: !l.viaMessages))
    return try await address(who, l.isQuestion && words != nil && lang == .english ? await talker.question(words!) : words, l.viaMessages, lang)
  }

  /// The next thing you say while a message is being put together. He keeps what he already knows and asks only for what is missing.
  private func fill(_ d: Draft, _ text: String, _ lang: Lang) async throws -> Reply? {
    if isOrder(text) { return nil }
    let c = Letter.clean(text), via = d.via || Letter.read(c)?.viaMessages == true, people = try await post.people(whatsApp: !via)
    if !d.options.isEmpty {
      if let p = d.options.first(where: { o in o.mark.map { text.lowercased().contains($0.lowercased()) } ?? false }) { return await go(p, d.text, via, lang) }
      if c.contains(#/(?i)\b(?:other|neither|none|koi nahi)\b/#) { return d.options.count > 1 ? offer(d.options, d.text, via, lang) : ask(.letter(Draft(text: d.text, via: via)), say(lang, "Who should I send it to?", "किसको भेजूँ?", asking: true)) }
      if let n = Self.ordinal(c, d.options.count) { return await go(d.options[n], d.text, via, lang) }
      if d.options.count == 1, Self.isYes(text) { return await go(d.options[0], d.text, via, lang) }
      if case .one(let p) = pick(c, from: d.options) { return await go(p, d.text, via, lang) }
      // "yes, and tell her I'm late": yes to the person, the rest is the message.
      if let m = text.firstMatch(of: #/(?i)^\W*(?:yes|yeah|yep|yup|haan|han|ok|okay|sure|right)\b[,. ]*(?:(?:and|aur)\b[, ]*)?(.*)$/#) {
        guard d.options.count == 1 else { return offer(d.options, d.text, via, lang) }
        let p = d.options[0], left = String(m.1), l = Letter.read(left), other = l.map { person($0.split(people).who, people) } ?? .none
        if let l, other != .none, other != .one(p) { return try await address(l.split(people).who, l.split(people).text ?? d.text, via, lang) }
        let w = l.flatMap { other == .one(p) || $0.split(people).who.wholeMatch(of: Letter.pronoun) != nil ? $0.split(people).text ?? "" : nil } ?? Letter.words(left), empty = w.isEmpty || Self.isSend(w) || person(w, people) == .one(p)
        return await go(p, empty || d.text != nil && w == Letter.clean(left, message: true) ? d.text : w, via, lang)
      }
    }
    if let l = Letter.read(c) {
      let (who, words) = l.split(people), hit = person(who, people)
      // Naming someone he knows is about the address. Otherwise, once he knows who, it is simply your message ("ask the doctor first").
      if d.person == nil || hit != .none || Letter.isRequest(c) && who.wholeMatch(of: Letter.pronoun) == nil { return try await address(who, (l.isQuestion && words != nil && lang == .english ? await talker.question(words!) : words) ?? d.text, via, lang) }
      if who.wholeMatch(of: Letter.pronoun) != nil { return words == nil ? await go(d.person!, d.text, via, lang) : await go(d.person!, l.isQuestion && lang == .english ? await talker.question(words!) : words, via, lang) }
    }
    let name = c.replacing(#/(?i)^(?:(?:send|bhejo) (?:it |this )?)?(?:to|for|it'?s|its|i said|i mean|i meant|main bola|mera matlab) | (?:ko|ko bhejo|ko bhej do|ko bhejna hai)$/#, with: "").replacing(#/(?i)^(?:to|for) | (?:ko|please|yaar|bhai|okay)$/#, with: "")
    if let p = d.person {
      if let m = c.firstMatch(of: #/(?i)^(?:no|nope|nahi|nahin|na|not (?:him|her|them))[, ]+(?:(?:send|bhejo) (?:it |this )?)?(?:(?:to|for) )?(.+?)(?: ko(?: bhej\w*(?: do)?)?)?$/#), case .one(let q) = exactly(String(m.1), people) { return await go(q, d.text, via, lang) } // "nahi, Maa ko"
      if exactly(name, people) == .one(p) && !name.split(separator: " ").allSatisfy({ Respect.isTitle($0) }) || name.isEmpty || c.contains(#/(?i)^(?:(?:on|in) )?(?:whats ?app|i ?message)(?: (?:pe|par))?$|^(?:wait|ruk\w*|ek (?:minute|second)|one (?:minute|second))(?: (?:a |ek )?(?:minute|second|sec|zara|na|yaar|please))?$|^(?:i'?ll tell you|let me tell you|batata hoon|batati hoon|bolta hoon|bolti hoon)\b.{0,25}$/#) { return await go(p, d.text, via, lang) }
      return await go(p, Letter.words(text), via, lang)
    }
    // Who? The whole answer, or a name somewhere inside it.
    if person(name, people) == .none, let hit = Grasp.person(in: c, people) {
      if case .one(let p) = hit.who { let words = d.text ?? Grasp.words(before: hit.before, after: hit.after); return await go(p, words, via, lang) }
      if case .many(let n) = hit.who { return offer(n.compactMap { x in people.first { $0.label == x } }, d.text, via, lang) }
    }
    return try await address(name, d.text, via, lang)
  }

  private func address(_ who: String, _ words: String?, _ via: Bool, _ lang: Lang) async throws -> Reply {
    let people = try await post.people(whatsApp: !via)
    switch person(who, people) {
    case .none:
      if who.wholeMatch(of: Letter.pronoun) != nil { return ask(.letter(Draft(text: words, via: via)), say(lang, "Who do you mean?", "किसको?", asking: true)) }
      if Grasp.onlyAsking(who) { return ask(.letter(Draft(text: words, via: via)), say(lang, "Sure. Who should I send it to?", "ठीक है। किसको भेजूँ?", asking: true)) } // "send a WhatsApp message": that is no name
      if let p = guess(who, from: people) { return ask(.letter(Draft(text: words, via: via, options: [p])), Reply(shown: lang == .english ? "Did you mean \(p.label)?" : "\(p.label) ko?", spoken: lang == .english ? "Did you mean \(p.name)?" : "\(p.name) को?", lang: lang, asking: true, yesNo: true)) }
      return ask(.letter(Draft(text: words, via: via)), Reply(shown: lang == .english ? "I can't find \"\(who)\" in your chats or contacts. Who should I send it to?" : "\"\(who)\" naam nahi mila. Kisko bhejoon?", spoken: lang == .english ? "I can't find that name. Who should I send it to?" : "यह नाम नहीं मिला। किसको भेजूँ?", lang: lang, asking: true)) // and he keeps your words
    case .many(let names):
      return offer(names.compactMap { n in people.first { $0.label == n } }, words, via, lang)
    case .one(let p):
      if via && p.handles.isEmpty { throw PostTrouble.notFound(p.name) }
      return await go(p, words, via, lang)
    }
  }
  /// He knows who. Ask for the words, or, with both, whether to send.
  private func go(_ p: Person, _ words: String?, _ via: Bool, _ lang: Lang) async -> Reply {
    lastPerson = p
    if let words, !words.isEmpty { return await check(p, words, via, lang) }
    let own = p.name.hasSuffix("(You)")
    return ask(.letter(Draft(person: p, via: via)), Reply(shown: lang == .english ? "What should I write to \(own ? "you" : p.name)?" : own ? "Kya likhoon?" : "\(p.name) ko kya likhoon?", spoken: lang == .english ? "What should I write?" : "क्या लिखूँ?", lang: lang, asking: true))
  }
  /// Nothing leaves without this question: the exact person, the exact words.
  private func check(_ p: Person, _ words: String, _ via: Bool, _ lang: Lang) async -> Reply {
    let words = words.replacing(#/\s+/#, with: " ").trimmingCharacters(in: .whitespaces), app = via ? " (iMessage)" : ""
    return ask(.send(p, words, via), Reply(shown: lang == .english ? "Send to \(p.label)\(app)?\n\"\(words)\"" : "\(p.label) ko bhej doon\(app)?\n\"\(words)\"", spoken: lang == .english ? "Send to \(p.name)\(p.mark.map { ", the \($0) chat" } ?? "")\(via ? " on iMessage" : ""): \(words)?" : "\(p.name)\(via ? " को iMessage पर" : " को") भेज दूँ: \(await title(words, lang))?", lang: lang, asking: true, yesNo: true))
  }

  /// From WhatsApp's chat list only: it opens no chat, so nobody sees blue ticks.
  private func inbox(_ text: String, _ lang: Lang) async throws -> Reply {
    let all = try await post.recent()
    func line(_ l: Latest) -> String { "\(l.who): \(l.text)" + (l.unread > 1 ? " (+\(l.unread - 1))" : "") }
    let named = text.firstMatch(of: #/(?i)^(\w+(?: \w+)?) ne kya/#)?.1 ?? text.firstMatch(of: #/(?i)^what did (\w+(?: \w+)?) (?:say|write|send|text|reply)/#)?.1 ?? text.firstMatch(of: #/(?i)messages? (?:from|of) (\w+(?: \w+)?)/#)?.1 ?? text.firstMatch(of: #/(?i)^(\w+(?: \w+)?) k[aei] (?:last |naya )?message/#)?.1
    if let named, !["kisi", "koi", "any", "anyone"].contains(named.lowercased()) {
      switch pick(String(named), from: all.map { Person(name: $0.who) }) {
      case .none: return say(lang, "I only see your latest chats, and they're not among them.", "मुझे सिर्फ़ ऊपर की chats दिखती हैं, उनमें वो नहीं है।")
      case .many(let n): return Reply(shown: (lang == .english ? "Which one?\n" : "Kaunsa?\n") + n.joined(separator: "\n"), spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang)
      case .one(let p):
        let l = all.first { $0.who == p.name }!
        if l.mine { return Reply(shown: (lang == .english ? "No reply yet. Your last one, \(l.time):\n" : "Abhi jawab nahi aaya. Tera last, \(l.time):\n") + l.text, spoken: lang == .english ? "No reply yet, the last message is yours." : "अभी जवाब नहीं आया, last message तेरा है।", lang: lang) }
        return Reply(shown: line(l) + "\n" + l.time, spoken: "\(p.name): " + (await title(l.text, lang)), lang: lang)
      }
    }
    let new = all.filter { $0.unread > 0 }
    guard !new.isEmpty else { return say(lang, "Nothing new on WhatsApp.", "WhatsApp पर कुछ नया नहीं है।") }
    var spoken: [String] = []; for l in new.prefix(3) { spoken.append("\(l.who): " + (await title(l.text, lang))) }
    if new.count > 3 { spoken.append(lang == .english ? "and \(new.count - 3) more" : "और \(new.count - 3)") }
    return Reply(shown: new.map(line).joined(separator: "\n"), spoken: spoken.joined(separator: ". "), lang: lang)
  }

  /// For tests: which order this would be, without doing it.
  func order(_ text: String) async -> Order? { if let q = Order.readAll(text) { return q.first }; if case .order(let o) = Grasp.read(await talker.grasp(Letter.clean(text)), of: Letter.clean(text)) { return o }; return nil }

  // MARK: GitHub

  var gitHubAllowed: Bool? { didSet { remember(gitHubAllowed) } } // your answer to his question; nil: not asked yet
  var remember: (Bool?) -> Void = { _ in }
  private(set) var repoNames: [String] = []
  private var hub: (Hub, Date)?, lastHub: HubAsk?, lastLink: (String, Date)?
  /// Something he says later on his own: that the sign-in worked.
  var later: (Reply) -> Void = { _ in }

  func offerGitHub(_ what: HubAsk?, _ repo: String?, _ lang: Lang) -> Reply {
    open = (.hub(what, repo, lang), now().addingTimeInterval(86400)) // this one may wait
    var r = say(lang, "Can I look at your GitHub? I only read, never change.", "तेरा GitHub देख लूँ? सिर्फ़ पढ़ूँगा, कुछ बदलूँगा नहीं।", asking: true); r.yesNo = true; return r
  }
  private func look() async throws -> Hub {
    if let hub, now().timeIntervalSince(hub.1) < 60 { return hub.0 }
    let h = try await octo!.everything(); hub = (h, now()); repoNames = h.viewer.repositories.nodes.map(\.name); return h
  }
  /// Their names, so that he hears them right.
  func learnRepos() async { if gitHubAllowed == true, await octo?.signedIn() == true { _ = try? await look() } }

  private func gitHub(_ what: HubAsk?, _ repo: String?, _ lang: Lang) async throws -> Reply {
    guard let octo else { throw Cannot(en: "GitHub isn't there.", hi: "GitHub नहीं है।") }
    guard gitHubAllowed == true else { return offerGitHub(what, repo, lang) }
    switch await octo.signedIn() {
    case nil: throw Cannot(en: "GitHub's tool isn't on this Mac. Run setup.sh in Ultron's folder once.", hi: "GitHub का tool इस Mac पर नहीं है। Ultron के folder में setup.sh एक बार चला दे।")
    case false?: return await signIn(lang)
    default: break
    }
    guard let what else { let h = try await look(); return say(lang, "Connected as \(h.viewer.login). Ask me what's new on your GitHub.", "\(h.viewer.login) से जुड़ गया। अब पूछ, GitHub पर क्या चल रहा है।") }
    looking(lang); let all = try await look(), told: Hub.Told
    if let repo {
      let full: String
      if repo.contains("/") { full = repo } else {
        switch pick(repo, from: repoNames.map { Person(name: $0) }) {
        case .one(let p): full = all.viewer.repositories.nodes.first { $0.name == p.name }!.nameWithOwner
        case .many(let n): return Reply(shown: (lang == .english ? "Which one? Say its name:\n" : "Kaunsa? Naam bol:\n") + n.prefix(5).joined(separator: "\n"), spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang, kept: "(asked which repository)")
        case .none: return Reply(shown: lang == .english ? "You have no repository called \"\(repo)\"." : "\"\(repo)\" naam ki repository nahi mili.", spoken: lang == .english ? "I can't find that repository." : "वो repository नहीं मिली।", lang: lang)
        }
      }
      told = Hub.tell(try await octo.repo(full), what, lang, now: now())
    } else { told = all.tell(what, lang, now: now()) }
    lastHub = what; lastLink = (told.link, now())
    return Reply(shown: told.shown, spoken: told.spoken, lang: lang, kept: "(told them about their GitHub: \(what.rawValue)\(repo.map { " of " + $0 } ?? ""))")
  }
  /// GitHub's own sign-in: a short code, typed by you on GitHub's own page.
  private func signIn(_ lang: Lang) async -> Reply {
    let code: String? = await withCheckedContinuation { c in
      var told = false; func once(_ s: String?) { if !told { told = true; c.resume(returning: s) } }
      Task { let ok = await octo!.signIn { once($0) }; once(nil); if ok { await learnRepos(); later(say(lang, "GitHub is connected. Ask me what's new there.", "GitHub जुड़ गया। अब पूछ, वहाँ क्या चल रहा है।")) } }
    }
    guard let code else { return say(lang, "The sign-in didn't start. Check the internet and say \"connect GitHub\".", "Sign in शुरू नहीं हुआ। Internet देख ले और बोल, GitHub connect करो।") }
    try? await hands.open(URL(string: "https://github.com/login/device")!)
    return Reply(shown: lang == .english ? "\(code)\nIt's copied. Paste it on the page I opened, then approve." : "\(code)\nCopy ho gaya. Jo page khola hai wahan paste kar, phir approve kar.", spoken: lang == .english ? "I copied the code. Paste it on the page I opened, then approve it." : "Code copy कर दिया है। जो page खोला है, वहाँ paste करके approve कर।", lang: lang, asking: true, kept: "(started the GitHub sign-in)")
  }

  // MARK: Security

  private var dirs: [String: URL] = [:], risks: (list: [Risk], at: Int, when: Date)?
  /// Guard mode: a look every day, and a word only about what is new.
  var watching = false { didSet { keepWatch(watching, seen) } }
  var seen = Set<String>()
  var keepWatch: (Bool, Set<String>) -> Void = { _, _ in }
  var busy: (String) -> Void = { _ in } // a line for the window while he works
  func learnProjects() async { if let sentry { dirs = await sentry.projects() } }

  /// Four projects at a time, so that the Mac stays usable.
  private func sweep(_ some: [String: URL]) async -> (risks: [Risk], broken: [String]) {
    let sentry = sentry!, all = some.sorted { $0.key < $1.key }; var out: [Risk] = [], broken: [String] = [], n = 0
    for from in stride(from: 0, to: all.count, by: 4) {
      if halted { break }
      await withTaskGroup(of: (String, [Risk], String?).self) { g in
        for (name, dir) in all[from..<min(from + 4, all.count)] { g.addTask { let r = await sentry.check(name, dir); return (name, r.risks, r.broken) } }
        for await (name, r, b) in g { out += r; if let b { broken.append("\(name): \(b)") }; n += 1; busy("\(n)/\(all.count) \(name)") }
      }
    }
    return (out.sorted { $0.level > $1.level }, broken)
  }
  private func line(_ r: Risk, _ en: Bool, project: Bool) -> String { (project ? r.project + ": " : "") + (en ? r.what.en : r.what.hi) }

  private func guardWork(_ ask: GuardAsk, _ lang: Lang) async throws -> Reply {
    let en = lang == .english, sentry = sentry!; halted = false
    func so(_ e: String, _ h: String, _ list: [String] = []) -> Reply { let t = en ? e : h; return Reply(shown: roman(([t] + list.map { "· " + $0 }).joined(separator: "\n")), spoken: t, lang: lang, kept: "(told them what the security check found)") }
    if case .watch(let on) = ask {
      watching = on; if on { Task { await patrol(lang, first: true) } }
      return on ? so("Guard mode is on. I'll look once a day and speak up only about something new.", "Guard mode on है। रोज़ एक बार देखूँगा, और कुछ नया मिला तभी बोलूँगा।") : so("Guard mode is off.", "Guard mode बंद।")
    }
    if dirs.isEmpty { busy(en ? "Finding your projects…" : "Projects dhoond raha hoon…"); await learnProjects() }
    var found: [Risk] = [], broken: [String] = [], where_ = (en: "your Mac", hi: "तेरे Mac")
    switch ask {
    case .mac: found = await sentry.mac()
    case .project(let n): guard let d = dirs[n] else { return so("I don't have a project called \(n) here.", "\(n) नाम का project यहाँ नहीं है।") }; busy(en ? "Checking \(n)…" : "\(n) check kar raha hoon…"); (found, broken) = await sweep([n: d]); where_ = (n, n)
    default: guard !dirs.isEmpty else { return so("I found no projects with your commits on this Mac.", "इस Mac पर तेरे commits वाला कोई project नहीं मिला।") }; busy(en ? "Checking \(dirs.count) projects…" : "\(dirs.count) projects check kar raha hoon…"); (found, broken) = await sweep(dirs); where_ = ("\(dirs.count) projects", "\(dirs.count) projects")
    }
    if halted { return so("Stopped.", "रुक गया।") }
    risks = (found, 0, now()); seen.formUnion(found.map(\.mark)); keepWatch(watching, seen); if let f = found.first { lastLink = (f.link, now()) }
    let gap = broken.isEmpty ? (en: "", hi: "") : (en: " I couldn't finish everything: \(broken.prefix(2).joined(separator: "; ")).", hi: " सब पूरा नहीं हुआ: \(broken.prefix(2).joined(separator: "; "))।"), many = ask == .all
    guard let worst = found.first else { return so("I found no known problems in \(where_.en).\(gap.en)", "\(where_.hi) में कोई known problem नहीं मिली।\(gap.hi)") }
    let k = found.count, hit = Set(found.map(\.project)).count, head = many ? (en: "\(hit) of \(where_.en) need\(hit == 1 ? "s" : "") a look, \(k) problem\(k == 1 ? "" : "s").", hi: "\(where_.hi) में से \(hit) में कुछ मिला, कुल \(k) problems।") : (en: "\(k) problem\(k == 1 ? "" : "s") in \(where_.en).", hi: "\(where_.hi) में \(k) problem\(k == 1 ? "" : "s") मिली।")
    let first = " " + (en ? (k == 1 ? "It's this: " : "The worst: ") : (k == 1 ? "यह है: " : "सबसे बुरी: ")) + line(worst, en, project: many) + (en ? "." : "।")
    var r = so(head.en + first + gap.en, head.hi + first + gap.hi); r.shown = roman(((en ? head.en : head.hi) + "\n" + found.prefix(5).map { "· " + line($0, en, project: many) }.joined(separator: "\n") + (k > 5 ? "\n+ \(k - 5)" : "") + (gap.en.isEmpty ? "" : "\n" + (en ? gap.en : gap.hi).trimmingCharacters(in: .whitespaces)))); return r
  }

  /// "explain the second one", "how do I fix it", "what else": about the list he just gave.
  private func followUp(_ text: String, _ lang: Lang) async throws -> Reply? {
    guard let (list, at, when) = risks, !list.isEmpty, now().timeIntervalSince(when) < 900 else { return nil }
    let low = text.lowercased(), en = lang == .english, n = Self.ordinal(low, list.count)
    guard low.split(separator: " ").count <= 9 else { return nil }
    let fix = low.contains(#/\b(?:fix|solve|repair|theek|thik|kya karu|kya karoon|what (?:do|should) i do)\b/#), why = low.contains(#/\b(?:explain|why|what does (?:it|that) mean|meaning|matlab|samjha\w*|kyu|kyun|details?|tell me more)\b/#), next = low.wholeMatch(of: #/\W*(?:next|next one|what else|and then|aur|aur kya|agla|aur bata\w*|the next one)\W*/#) != nil, open = low.contains(#/^\W*(?:open|show|kholo|dikhao)\b/#) && n != nil && low.contains(#/\b(?:one|it|wala|wali|problem)\b/#)
    guard fix || why || next || open else { return nil }
    let i = min(list.count - 1, n ?? (next ? at + 1 : at)); if next, at + 1 >= list.count { return say(lang, "That was the last one.", "वो आखिरी थी।") }
    let r = list[i]; risks = (list, i, now()); lastLink = (r.link, now())
    if open { try await hands.open(URL(string: r.link)!); return say(lang, "It's open.", "खोल दिया।") }
    let head = line(r, en, project: r.kind != .mac), body = fix ? (en ? r.fix.en : r.fix.hi) : next ? "" : (en ? r.why.en : r.why.hi), t = fix ? body : head + (en ? ". " : "। ") + body
    return Reply(shown: roman(fix ? "\(head):\n\(body)" : t).trimmingCharacters(in: .whitespaces), spoken: t, lang: lang, kept: "(explained a security problem)")
  }

  /// Guard mode's daily round. Says nothing when there is nothing new.
  func patrol(_ lang: Lang, first: Bool = false) async {
    guard watching, let sentry else { return }
    await learnProjects(); halted = false; let (found, broken) = await sweep(dirs); if halted { return }
    let all = (found + (await sentry.mac())).sorted { $0.level > $1.level }, new = all.filter { !seen.contains($0.mark) }; seen.formUnion(all.map(\.mark)); keepWatch(watching, seen)
    guard let f = new.first else { if first { later(say(lang, "First round done. Nothing new to worry about.\(broken.isEmpty ? "" : " Some checks didn't finish.")", "पहला round हो गया। कुछ नया नहीं है।")) }; return }
    risks = (new, 0, now()); lastLink = (f.link, now()); let en = lang == .english, t = en ? "I found \(new.count == 1 ? "something new" : "\(new.count) new problems"). \(line(f, true, project: true))." : "\(new.count == 1 ? "कुछ नया मिला" : "\(new.count) नई problems मिलीं")। \(line(f, false, project: true))।"
    later(Reply(shown: roman(t), spoken: t, lang: lang))
  }

  /// What was searched for in the sentence before this one, so that "open it on YouTube" knows what "it" is.
  private var subject: String?, it: String?
  private func named(_ q: String) -> String? { q.wholeMatch(of: #/(?i)(?:it|this|that|isko|ise|usko|yeh|woh)/#) == nil ? q : it ?? past.last.map { $0.meant ?? $0.you } }

  /// Set when you call him or close him: whatever he was doing in an app ends before the next move.
  var halted = false
  private func screen(_ lang: Lang) async throws -> [Thing] {
    if Steps.isClosed(eyes.front()) { throw Cannot(en: "I stay out of \(eyes.front()). Your passwords are yours.", hi: "\(eyes.front()) में मैं नहीं जाता। Passwords तेरे अपने हैं।") }
    return try await eyes.things()
  }
  private func confirm(_ what: String, _ lang: Lang, _ act: @escaping () async throws -> Void) -> Reply {
    let app = eyes.front()
    return ask(.yes { [eyes] in
      guard eyes.front() == app else { return ("You're in another app now, so I left it.", "अब तू दूसरे app में है, तो रहने दिया।") }
      try await act(); return ("Done.", "हो गया।")
    }, Reply(shown: lang == .english ? "\(what) in \(app)?" : "\(app) mein \(what) karoon?", spoken: lang == .english ? "\(what)?" : "\(what) करूँ?", lang: lang, asking: true, yesNo: true))
  }
  private func click(_ t: Thing, _ lang: Lang) async throws -> Reply {
    if Steps.isRisky(t, in: eyes.front()) { eyes.point(t); return confirm("Click \"\(t.label)\"", lang) { [eyes] in try await eyes.click(t) } }
    try await eyes.click(t); return Reply(shown: lang == .english ? "Clicked \(t.label)." : "\(t.label) daba diya.", spoken: lang == .english ? "Clicked." : "दबा दिया।", lang: lang)
  }
  /// What is called so, or, when nothing is, what the model takes it for.
  private func look(for what: String, _ lang: Lang) async throws -> Steps.Match {
    if !Steps.isClosed(eyes.front()), let t = await eyes.spot(what) { return .one(t) }
    let all = try await screen(lang), hit = Steps.find(what, in: all); if hit != .none { return hit }
    let some = Steps.choices(all, for: what), n = some.isEmpty ? nil : await talker.choose(what, of: some.map { $0.menu ? "\($0.label) (\($0.value))" : $0.label })
    return n.map { Steps.akin(what, some[$0].label) ? .one(some[$0]) : .guess(some[$0]) } ?? .none
  }
  /// The moves of a plan, one after the other. Stops when you call or close him, when another app comes forward, and before anything risky.
  private func work(_ moves: [Steps.Move], _ before: [String], in home: String, _ lang: Lang) async throws -> Reply {
    var done = before
    func so(_ en: String, _ hi: String) -> Reply { Reply(shown: roman(lang == .english ? en : hi) + (done.isEmpty ? "" : "\n" + done.map { "· " + $0 }.joined(separator: "\n")), spoken: lang == .english ? en : hi, lang: lang) }
    func wait(_ what: String, _ rest: [Steps.Move], _ did: String, _ act: @escaping () async throws -> Void) -> Reply {
      let so = done + [did]
      return ask(.yes { [weak self] in
        guard let self, self.eyes.front() == home else { return ("You're in another app now, so I left it.", "अब तू दूसरे app में है, तो रहने दिया।") }
        try await act(); let r = try await self.work(rest, so, in: home, lang); return (r.shown, r.spoken)
      }, Reply(shown: lang == .english ? "\(what) in \(home)?" : "\(home) mein \(what) karoon?", spoken: lang == .english ? "\(what)?" : "\(what) करूँ?", lang: lang, asking: true, yesNo: true))
    }
    for (i, m) in moves.enumerated() {
      if halted { return so("Stopped.", "रुक गया।") }
      if eyes.front() != home { return so("Another app came to the front, so I stopped.", "दूसरा app सामने आ गया, तो रुक गया।") }
      let rest = Array(moves[(i + 1)...]); print("step: \(m)")
      switch m {
      case .click(let what):
        let hit = try await look(for: what, lang)
        if case .guess(let t) = hit { return wait("I don't see \"\(what)\". Click \"\(t.label)\" instead", rest, "clicked \(t.label)") { [eyes] in try await eyes.click(t) } }
        guard case .one(let t) = hit else { return so("I don't see \"\(what)\" here, so I stopped.", "यहाँ \"\(what)\" नहीं दिखा, तो रुक गया।") }
        if Steps.isRisky(t, in: home) { return wait("Click \"\(t.label)\"", rest, "clicked \(t.label)") { [eyes] in try await eyes.click(t) } }
        try await eyes.click(t); done.append("clicked \(t.label)")
      case .type(let text, let into):
        let all = try await screen(lang); var field: Thing?; if let into, case .one(let t) = Steps.find(into, in: all.filter { $0.kind == "field" }) { field = t }
        try await eyes.type(text, into: field); done.append("typed \"\(text)\"")
      case .press(let k):
        if Keys.isReturn(k), Steps.returnIsRisky(in: home + " " + eyes.page()) { return wait("Press \(k)", rest, "pressed \(k)") { [eyes] in try await eyes.press(k) } }
        try await eyes.press(k); done.append("pressed \(k)")
      case .scroll(let down): try await eyes.scroll(down: down); done.append("scrolled")
      }
    }
    return so("Done.", "हो गया।")
  }

  /// One order or several, in turn. A question ends it: nothing after it is done behind your back.
  func act(_ orders: [Order], _ lang: Lang) async throws -> Reply {
    var done: [Reply] = []
    for o in orders { let r = try await act(o, lang); done.append(r); if r.asking { break } }
    return done.count == 1 ? done[0] : Reply(shown: done.map(\.shown).joined(separator: "\n"), spoken: done.map(\.spoken).joined(separator: " "), lang: lang, asking: done.last!.asking, yesNo: done.last!.yesNo)
  }

  private func act(_ o: Order, _ lang: Lang) async throws -> Reply {
    switch o {
    case .open(let what):
      let key = String(what.lowercased().filter { $0.isLetter || $0.isNumber }), apps = hands.apps(), said = Order.nicknames[what.lowercased()] ?? what
      if let a = apps.first(where: { $0.key.lowercased() == said.lowercased() }) { return try await show(a.value, lang) }
      if let f = Order.folders[key] { return try await show(FileManager.default.homeDirectoryForCurrentUser.appending(path: f), lang) }
      if let s = Order.sites[key] { return try await show(URL(string: s)!, lang) }
      let dotted = what.lowercased().replacing(" dot ", with: ".").replacing(" ", with: "")
      if dotted.contains(#/^(?:https?:\/\/)?[a-z0-9-]+(?:\.[a-z0-9-]+)*\.(?:com|in|org|net|io|ai|dev|app|co|gov|edu|me|tv|xyz)(?:\/\S*)?$/#), let u = URL(string: dotted.hasPrefix("http") ? dotted : "https://" + dotted) { return try await show(u, lang) }
      switch pick(said, from: apps.keys.sorted().map { Person(name: $0) }) {
      case .one(let p): return try await show(apps[p.name]!, lang)
      case .many(let n): return which(n.compactMap { apps[$0] }, lang)
      case .none: return try await found(try await hands.find(what), what, open: true, lang)
      }
    case .find(let what): return try await found(try await hands.find(what), what, open: false, lang)
    case .latest(let shot):
      guard let u = await hands.newest(screenshot: shot) else { return say(lang, shot ? "I couldn't find a screenshot." : "Your Downloads folder looks empty to me.", shot ? "कोई screenshot नहीं मिला।" : "Downloads में कुछ नहीं दिखा।") }
      return try await show(u, lang)
    case .quit(let what):
      let open = hands.running(), said = Order.nicknames[what.lowercased()] ?? what
      switch pick(said, from: open.map { Person(name: $0) }) {
      case .none: return Reply(shown: lang == .english ? "\(what) isn't open." : "\(what) khula hi nahi hai.", spoken: lang == .english ? "That isn't open." : "वो खुला ही नहीं है।", lang: lang)
      case .many(let n): return Reply(shown: (lang == .english ? "Which one? Say \"close\" and its name:\n" : "Kaunsa? Naam ke saath bol:\n") + n.joined(separator: "\n"), spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang)
      case .one(let p):
        func squash(_ t: String) -> String { t.lowercased().filter { $0.isLetter || $0.isNumber } }
        let close = { [hands] () async throws -> (String, String) in await hands.quit(p.name) ? ("Closed \(p.name).", "\(p.name) बंद कर दिया।") : ("\(p.name) is still open. It may be asking you to save something.", "\(p.name) अभी खुला है। शायद कुछ save करने को पूछ रहा है।") }
        if squash(p.name).contains(squash(said)) { let (en, hi) = try await close(); return say(lang, en, hi) }
        return ask(.yes(close), Reply(shown: lang == .english ? "Close \(p.name)?" : "\(p.name) band kar doon?", spoken: lang == .english ? "Close \(p.name)?" : "\(p.name) बंद कर दूँ?", lang: lang, asking: true, yesNo: true)) // only sounds alike
      }
    case .click(let what):
      switch try await look(for: what, lang) {
      case .one(let t): return try await click(t, lang)
      case .guess(let t): return confirm(lang == .english ? "I don't see \"\(what)\". Click \"\(t.label)\" instead" : "\"\(what)\" nahi dikha. Uski jagah \"\(t.label)\" click", lang) { [eyes] in try await eyes.click(t) }
      case .many(let t):
        let few = Array(t.prefix(5))
        return ask(.thing(few), Reply(shown: (lang == .english ? "Which one?\n" : "Kaunsa?\n") + few.enumerated().map { "\($0.offset + 1). \($0.element.label) (\($0.element.menu ? $0.element.value : $0.element.kind))" }.joined(separator: "\n"), spoken: lang == .english ? "Which one?" : "कौनसा वाला?", lang: lang, asking: true))
      case .none: return Reply(shown: lang == .english ? "I don't see \"\(what)\" in \(eyes.front())." : "\(eyes.front()) mein \"\(what)\" nahi dikh raha.", spoken: lang == .english ? "I don't see that here." : "वो यहाँ नहीं दिख रहा।", lang: lang)
      }
    case .point(let what):
      switch try await look(for: what, lang) {
      case .one(let t), .guess(let t): eyes.point(t); return Reply(shown: lang == .english ? "There: \(t.label)." : "Yeh raha: \(t.label).", spoken: lang == .english ? "Right there." : "यह रहा।", lang: lang)
      case .many(let t): eyes.point(t[0]); return Reply(shown: (lang == .english ? "I see \(t.count), this is the first: " : "\(t.count) dikh rahe hain, yeh pehla: ") + t[0].label, spoken: lang == .english ? "This is the first one." : "यह पहला वाला है।", lang: lang)
      case .none: return Reply(shown: lang == .english ? "I don't see \"\(what)\" in \(eyes.front())." : "\(eyes.front()) mein \"\(what)\" nahi dikh raha.", spoken: lang == .english ? "I don't see that here." : "वो यहाँ नहीं दिख रहा।", lang: lang)
      }
    case .type(let text, let into):
      let all = try await screen(lang); var field: Thing?
      if let into { guard case .one(let t) = Steps.find(into, in: all.filter { $0.kind == "field" }) else { return say(lang, "I don't see that field here.", "वो जगह यहाँ नहीं दिख रही।") }; field = t }
      try await eyes.type(text, into: field); return say(lang, "Typed it.", "लिख दिया।")
    case .press(let k):
      _ = try await screen(lang)
      if Keys.isReturn(k) && Steps.returnIsRisky(in: eyes.front() + " " + eyes.page()) || k.lowercased().contains(#/delete|backspace|\b(?:q|w)$/#) && k.lowercased().contains(#/command|cmd/#) { return confirm("Press \(k)", lang) { [eyes] in try await eyes.press(k) } }
      try await eyes.press(k); return say(lang, "Pressed it.", "दबा दिया।")
    case .scroll(let down): _ = try await screen(lang); try await eyes.scroll(down: down); return say(lang, "There.", "ले।")
    case .steps(let app, let goal):
      if let app, case .one(let p) = pick(Order.nicknames[app.lowercased()] ?? app, from: hands.apps().keys.sorted().map { Person(name: $0) }), eyes.front() != p.name { try await hands.open(hands.apps()[p.name]!); for _ in 0..<20 where eyes.front() != p.name { try await Task.sleep(for: .milliseconds(150)) } }
      let home = eyes.front(); halted = false
      guard let moves = Steps.plan(await talker.moves(goal, app: home), goal: goal) else { return say(lang, "I didn't get what to do there. Say it step by step?", "समझा नहीं वहाँ क्या करना है। एक-एक करके बोल?") }
      return try await work(moves, [], in: home, lang)
    case .restart, .shutDown:
      let r = o == .restart
      return ask(.yes { [hands] in _ = try await hands.turn(o); return r ? ("Restarting.", "Restart कर रहा हूँ।") : ("Shutting down. Bye!", "बंद कर रहा हूँ। Bye!") }, { var q = say(lang, r ? "Restart the Mac now?" : "Shut the Mac down now?", r ? "Mac अभी restart कर दूँ?" : "Mac अभी बंद कर दूँ?", asking: true); q.yesNo = true; return q }())
    case .time:
      let c = Calendar.current.dateComponents([.hour, .minute], from: now()), h = (c.hour! + 11) % 12 + 1, t = c.minute! == 0 ? "\(h)" : String(format: "%d:%02d", h, c.minute!)
      return say(lang, "It's \(t) \(c.hour! < 12 ? "am" : "pm").", "अभी \(t) बजे हैं।")
    case .date: let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEEE, d MMMM"; let d = f.string(from: now()); return say(lang, "It's \(d).", "आज \(d) है।")
    case .shop(let what, let site, let app):
      guard let q = named(what) else { return say(lang, "What should I search for?", "क्या search करूँ?") }
      subject = q; sharable = true
      var ok = CharacterSet.urlQueryAllowed; ok.remove(charactersIn: "&+=?#/"); let u = URL(string: (site == "youtube" ? "https://www.youtube.com/results?search_query=" : Order.inside[site]!) + (q.addingPercentEncoding(withAllowedCharacters: ok) ?? ""))!, apps = hands.apps(); var with: URL?
      if let app, case .one(let p) = pick(Order.nicknames[app] ?? app, from: apps.keys.sorted().map { Person(name: $0) }) { with = apps[p.name] }
      try await hands.open(u, with: with); let place = site == "images" ? "Google Images" : site.capitalized
      return Reply(shown: lang == .english ? "\"\(q)\" on \(place)." : "\(place) pe \"\(q)\" khol diya.", spoken: lang == .english ? "Here you go." : "यह ले, खोल दिया।", lang: lang)
    case .browse(let what, let app):
      // No key and no reading here: the page itself, in the browser you named or your usual one.
      guard let q = what ?? it ?? past.last.map({ $0.meant ?? $0.you }) else { return say(lang, "What should I open there?", "वहाँ क्या खोलूँ?") }
      subject = q; sharable = true
      let site = Order.sites[q.lowercased().filter { $0.isLetter || $0.isNumber }].flatMap(URL.init) ?? (q.wholeMatch(of: #/(?i)(?:https?:\/\/)?[a-z0-9-]+(?:\.[a-z0-9-]+)+(?:\/\S*)?/#) != nil ? URL(string: q.hasPrefix("http") ? q : "https://" + q) : nil)
      let apps = hands.apps(); var with: URL?; if let app, case .one(let p) = pick(Order.nicknames[app] ?? app, from: apps.keys.sorted().map { Person(name: $0) }) { with = apps[p.name] }
      try await hands.open(site ?? Web.search(q), with: with)
      let place = with?.deletingPathExtension().lastPathComponent
      if let site { let n = (site.host() ?? q).replacing(#/^www\./#, with: ""); return Reply(shown: lang == .english ? "Opened \(n)\(place.map { " in \($0)" } ?? "")." : "\(place.map { "\($0) mein " } ?? "")\(n) khol diya.", spoken: lang == .english ? "Opened it." : "खोल दिया।", lang: lang) }
      return Reply(shown: lang == .english ? "Opened \"\(q)\" in the browser." : "Browser mein \"\(q)\" khol diya.", spoken: lang == .english ? "It's open in the browser." : "Browser में खोल दिया।", lang: lang)
    case .search(let what, let tube): let q = named(what) ?? what; subject = q; sharable = true; try await hands.open(tube ? Web.youTube(q) : Web.search(q)); return Reply(shown: lang == .english ? "Here's what's on \(tube ? "YouTube" : "Google") for \"\(q)\"." : "\(tube ? "YouTube" : "Google") pe \"\(q)\" khol diya.", spoken: lang == .english ? "Here you go." : "यह ले, खोल दिया।", lang: lang)
    case .play(let what):
      let u = (try? await hands.fetch(Web.youTube(what))).flatMap(Web.firstVideo) ?? Web.youTube(what)
      try await hands.open(u); return Reply(shown: lang == .english ? "Playing \"\(what)\" on YouTube." : "YouTube pe \"\(what)\" laga diya.", spoken: lang == .english ? "Here you go." : "यह ले, लगा दिया।", lang: lang)
    case .weather(let place, let tomorrow): return try await weather(place, tomorrow, lang)
    case .news(let topic):
      let all = Web.headlines(try await hands.fetch(Web.news(topic))).prefix(3).map(\.title)
      guard !all.isEmpty else { return say(lang, "I found no news on that.", "उस पर कोई news नहीं मिली।") }
      return Reply(shown: all.map { "• " + $0 }.joined(separator: "\n"), spoken: all.joined(separator: ". ") + ".", lang: .english) // headlines are in English
    default:
      let n = try await hands.turn(o)
      switch o {
      case .volume: return say(lang, "Volume \(n) percent.", "Volume \(n) percent।")
      case .brightness: return say(lang, "Brightness \(n) percent.", "Brightness \(n) percent।")
      case .battery: return n < 0 ? say(lang, "\(-n) percent, and charging.", "\(-n) percent है, charger लगा है।") : say(lang, n < 20 ? "Only \(n) percent. Plug it in soon." : "\(n) percent.", n < 20 ? "सिर्फ़ \(n) percent बची है, charger लगा दे।" : "\(n) percent है।")
      case .mute(let on): return on ? say(lang, "Muted.", "Mute कर दिया।") : say(lang, "Sound is back.", "आवाज़ वापस आ गई।")
      case .dark(let on): return on ? say(lang, "Dark mode is on.", "Dark mode on कर दिया।") : say(lang, "Light mode is on.", "Light mode on कर दिया।")
      case .wifi(let on): return on ? say(lang, "Wi-Fi is on.", "Wi-Fi on कर दिया।") : say(lang, "Wi-Fi is off.", "Wi-Fi off कर दिया।")
      case .bluetooth(let on): return on ? say(lang, "Bluetooth is on.", "Bluetooth on कर दिया।") : say(lang, "Bluetooth is off.", "Bluetooth off कर दिया।")
      case .screenshot: return say(lang, "Got it. Say \"open the last screenshot\" to see it.", "ले लिया। देखना हो तो बोल, last screenshot खोलो।")
      case .lock: return say(lang, "Locking it.", "Lock कर रहा हूँ।")
      case .sleep: return say(lang, "Okay, good night.", "ठीक है, good night।")
      default: return say(lang, "Done.", "हो गया।")
      }
    }
  }

  private func show(_ u: URL, _ lang: Lang) async throws -> Reply {
    try await hands.open(u)
    let n = u.isFileURL ? (u.pathExtension == "app" ? u.deletingPathExtension().lastPathComponent : u.path == NSHomeDirectory() ? "home" : u.lastPathComponent) : (u.host() ?? "").replacing(#/^www\./#, with: "")
    return Reply(shown: lang == .english ? "Opened \(n)." : "\(n) khol diya.", spoken: u.pathExtension == "app" ? (lang == .english ? "Opened \(n)." : "\(n) खोल दिया।") : (lang == .english ? "Opened it." : "खोल दिया।"), lang: lang)
  }
  private func which(_ urls: [URL], _ lang: Lang) -> Reply {
    let few = Array(urls.prefix(4)), names = few.enumerated().map { "\($0.offset + 1). \($0.element.pathExtension == "app" ? $0.element.deletingPathExtension().lastPathComponent : $0.element.lastPathComponent)" }
    return ask(.which(few), Reply(shown: (lang == .english ? "Which one?\n" : "Kaunsa?\n") + names.joined(separator: "\n"), spoken: lang == .english ? "Which one should I open?" : "कौनसा खोलूँ?", lang: lang, asking: true))
  }
  private func found(_ urls: [URL], _ what: String, open: Bool, _ lang: Lang) async throws -> Reply {
    guard let first = urls.first else { return Reply(shown: lang == .english ? "I couldn't find \"\(what)\" on this Mac." : "\"\(what)\" is Mac pe nahi mila.", spoken: lang == .english ? "I couldn't find that on this Mac." : "वो इस Mac पर नहीं मिला।", lang: lang) }
    if urls.count > 1 { return which(urls, lang) }
    if open { return try await show(first, lang) }
    let folder = first.deletingLastPathComponent().lastPathComponent
    return ask(.which([first]), Reply(shown: lang == .english ? "\(first.lastPathComponent), in \(folder). Open it?" : "\(first.lastPathComponent), \(folder) mein hai. Khol doon?", spoken: lang == .english ? "Found \(first.deletingPathExtension().lastPathComponent). Should I open it?" : "\(first.deletingPathExtension().lastPathComponent) मिल गई। खोल दूँ?", lang: lang, asking: true, yesNo: true))
  }

  private func weather(_ place: String?, _ tomorrow: Bool, _ lang: Lang) async throws -> Reply {
    guard let name = place ?? city else { return ask(.city(tomorrow), say(lang, "Which city are you in? I'll remember it.", "तू किस शहर में है? मैं याद रखूँगा।", asking: true)) }
    guard let p = try? JSONDecoder().decode(Web.Places.self, from: try await hands.fetch(Web.place(name))).results?.first else { return Reply(shown: lang == .english ? "I don't know a place called \(name)." : "\(name) naam ki jagah nahi mili.", spoken: lang == .english ? "I don't know that place." : "वो जगह नहीं मिली।", lang: lang) }
    if city == nil { city = p.name }
    let (shown, spoken) = Web.say(try JSONDecoder().decode(Web.Sky.self, from: try await hands.fetch(Web.forecast(p))), at: p.name, tomorrow: tomorrow, lang)
    return Reply(shown: shown, spoken: spoken, lang: lang)
  }
  /// A question about the world: today's headlines and whole encyclopedia pages are read, and he answers from the parts that are about it.
  private func lookUp(_ asked: String, _ lang: Lang) async throws -> Reply {
    // English is a search already; Hinglish is put into one first.
    let plan = language(of: asked) == .english && !asked.contains("(the same question") ? (question: asked, search: asked) : await talker.plan(asked)
    let (question, search) = Web.nextMatch(plan), query = Web.dated(search, now())
    let day = Date.FormatStyle.dateTime.day().month().year().locale(Locale(identifier: "en_GB")), hands = hands
    lookedUp = true; sharable = true; meaning = question; looking(lang)
    print("look up: \(question) | \(query)")
    @Sendable func headlines(_ words: String) async -> [String] { (try? await hands.fetch(Web.news(words))).map { Web.headlines($0).prefix(12).sorted { $0.day > $1.day }.prefix(7).map { "News, \($0.day.formatted(day)): \($0.title)" } } ?? [] }
    let daily = Web.daily(question + " " + query)
    // Headlines have the newest numbers; what is long past needs none.
    async let fresh = daily ? headlines(query) : []
    for n in 0..<2 { // and once more in other words, before he gives up
      var words = query
      if n == 1 { words = Web.dated(search == asked ? await talker.plan(asked).search : question, now()) }
      let news = await fresh
      var read = Web.best(await hands.search(words, fresh: daily && n == 0) ?? [], for: question, keep: n == 0 ? 6 : 10)
      if read.isEmpty {
        let titles = Array(Web.found((try? await hands.fetch(Web.titles(words))) ?? Data()).prefix(3))
        let texts = await withTaskGroup(of: (Int, String).self) { g in
          for (i, t) in titles.enumerated() { g.addTask { (i, (try? await hands.fetch(Web.article(t))).map(Web.text) ?? "") } }
          return await g.reduce(into: [Int: String]()) { $0[$1.0] = $1.1 }
        }
        read = Web.passages(titles.enumerated().map { (title: $0.element, text: texts[$0.offset] ?? "") }.filter { !$0.text.isEmpty }, for: question + " " + query, now: now())
      }
      if read.isEmpty, news.isEmpty { throw Cannot(en: "I couldn't reach the internet for that. Everything else still works.", hi: "Internet तक पहुँच नहीं पाया। बाकी सब चल रहा है।") }
      if let t = try await talker.tell(question, from: news + read, today: today, in: lang), Web.possible(t, question, now()) { return Reply(shown: roman(t), spoken: t, lang: lang) }
    }
    let google: Open = .yes { try await hands.open(Web.search(query)); return ("Here you go.", "यह ले, खोल दिया।") }
    if !Web.changes(question + " " + query), let t = try await talker.recollect(question, in: lang) { // like anyone: "I think it's him, but I'm not sure"
      return ask(google, Reply(shown: roman(t) + (lang == .english ? "\nThat's from memory, I couldn't confirm it. Check Google?" : "\nYaad se bata raha hoon, pakka nahi mila. Google pe dekhein?"), spoken: t + (lang == .english ? " That's from memory. Should I check Google?" : " याद से बता रहा हूँ, पक्का नहीं मिला। Google पर देखें?"), lang: lang, asking: true, yesNo: true))
    }
    return ask(google, { var r = say(lang, "I read a few pages but the answer wasn't in them. Open Google for it?", "कुछ pages पढ़े, पर पक्का जवाब नहीं मिला। Google पर खोल दूँ?", asking: true); r.yesNo = true; return r }())
  }

  private func sorry(_ e: Error, _ lang: Lang) -> Reply {
    switch e {
    case PlanTrouble.noReminders: say(lang, "I'm not allowed to use Reminders. Turn Ultron on in System Settings, Privacy & Security, Reminders.", "मुझे Reminders की permission नहीं है। System Settings, Privacy & Security, Reminders में Ultron को on कर दे।")
    case PlanTrouble.noCalendar: say(lang, "I'm not allowed to use your calendar. Turn Ultron on in System Settings, Privacy & Security, Calendars.", "मुझे Calendar की permission नहीं है। System Settings, Privacy & Security, Calendars में Ultron को on कर दे।")
    case PostTrouble.noAccess: say(lang, "I need Accessibility for that. Turn Ultron on in System Settings, Privacy & Security, Accessibility, then ask me again.", "इसके लिए Accessibility चाहिए। System Settings, Privacy & Security, Accessibility में Ultron को on कर दे, फिर से बोल।")
    case PostTrouble.noApp: say(lang, "WhatsApp isn't open. Open it and ask me again.", "WhatsApp खुला नहीं है। उसे खोल और फिर से बोल।")
    case PostTrouble.noContacts: say(lang, "I can't see your contacts. Turn Ultron on in System Settings, Privacy & Security, Contacts.", "मुझे तेरे contacts नहीं दिख रहे। System Settings, Privacy & Security, Contacts में Ultron को on कर दे।")
    case PostTrouble.notFound(let n): Reply(shown: lang == .english ? "I couldn't find \(n) there, so I sent nothing." : "\(n) mila nahi, kuch nahi bheja.", spoken: lang == .english ? "I couldn't find them, so I sent nothing." : "वो मिला नहीं, कुछ नहीं भेजा।", lang: lang)
    case PostTrouble.draft(let n): Reply(shown: lang == .english ? "You have a half-written message to \(n). Finish or clear it first; I sent nothing." : "\(n) ko tera ek adhoora message likha hua hai. Pehle woh dekh le, maine kuch nahi bheja.", spoken: lang == .english ? "You have a half-written message there. I sent nothing." : "वहाँ तेरा एक अधूरा message है। मैंने कुछ नहीं भेजा।", lang: lang)
    case PostTrouble.twins(let n): Reply(shown: lang == .english ? "Two chats are called \(n) and I couldn't be sure which, so I sent nothing." : "\(n) naam ki do chats hain, pakka nahi tha kaunsi, isliye kuch nahi bheja.", spoken: lang == .english ? "Two chats have that name, so I sent nothing." : "उस नाम की दो chats हैं, इसलिए कुछ नहीं भेजा।", lang: lang)
    case PostTrouble.stopped: say(lang, "Stopped. I sent nothing.", "रुक गया, कुछ नहीं भेजा।")
    case PostTrouble.wrongChat: say(lang, "I couldn't get to the right chat, so I sent nothing.", "सही chat नहीं खुली, इसलिए कुछ नहीं भेजा।")
    case PostTrouble.notSent: say(lang, "I'm not sure that went out. Have a look at the chat before trying again.", "पक्का नहीं है कि गया या नहीं। दोबारा भेजने से पहले chat देख ले।")
    case let e as Cannot: say(lang, e.en, e.hi)
    default: say(lang, "Sorry, that didn't work. Say it again?", "Sorry यार, वो हुआ नहीं। फिर से बोल?")
    }
  }

  /// A clear yes to sending: yes words, "send it", "haan bhej do", and nothing else. With a question mark it is "pardon?"; "delete it" is a yes to other questions, never to this one.
  static func isSend(_ t: String) -> Bool {
    !t.contains(#/(?i)\?|\b(?:delete|hata)\b|हटा/#) && (isYes(t) || Letter.clean(t).wholeMatch(of: #/(?i)(?:(?:yes|yeah|yep|haan|han|ji|ok|okay|sure)[,. ]+)*(?:please )?(?:send|bhej|bhejo|send kar|bhej hi)(?: (?:it|this|that|do|de|dena|dijiye|now|na|away|please|yaar|bhai))*/#) != nil)
  }
  static func isYes(_ t: String) -> Bool { t.firstMatch(of: #/(?i)^\W*((yes|yeah|yep|yup|sure|ok|okay|go ahead|please do(?: it)?|do it|delete it|haan|han|haa|ha|y|ji|theek hai|kar do|kar de|hata do|hata de|bilkul|हाँ|हां|जी|ठीक है|कर दो|कर दे|हटा दो|हटा दे)(?:\W+|$))+(yaar|please)?\W*$/#) != nil }
  static func isNo(_ t: String) -> Bool { t.firstMatch(of: #/(?i)^\W*((no|nope|nah|(?:do not|don'?t|mat) (?:send|bhej)\w*(?: it| that)?|don'?t|(?:sorry\W+)?cancel(?: (?:it|that|this|the message))?|stop|leave it|never ?mind|nahi|nahin|na|mat|mat karo|rehne do|rehne de|chhodo|chhod|नहीं|मत|रहने दो|रहने दे)(?:\W+|$))+(yaar|please|karo|kar|it)?\W*$/#) != nil }
}
