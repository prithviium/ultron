import Foundation

enum Level: Equatable { case to(Int), by(Int) }
enum Media: Equatable { case play, pause, next, previous }

/// A plain order for the Mac, read from the words by rule and not by a model: it answers at once and never guesses.
enum Order: Equatable {
  case open(String), quit(String), find(String), latest(screenshot: Bool)
  case volume(Level), mute(Bool), brightness(Level), dark(Bool), wifi(Bool), bluetooth(Bool), media(Media), screenshot
  case lock, sleep, restart, shutDown, battery, time, date
  case browse(String?, in: String?), shop(String, at: String, in: String?), search(String, youTube: Bool), play(String), weather(String?, tomorrow: Bool), news(String?)
  case click(String), type(String, into: String?), press(String), scroll(down: Bool), steps(app: String?, goal: String), point(String)

  /// One of a list on a page: "the second video", "pehla result".
  static var listed: Regex<Substring> { #/(?i)\b(?:first|second|third|fourth|fifth|last|pehl[aie]|d(?:oo|u)sr[aie]|teesr[aie]|chauth[aie]|[1-5](?:st|nd|rd|th)?) (?:video|result|link|one|wal[aie])\b/# }

  /// "open Notes and turn the volume down" is two orders, but only when every part is one: "play rock and roll" stays whole.
  static func readAll(_ said: String) -> [Order]? {
    if let b = browse(said) { return [b] }
    let parts = said.replacing(#/(?i),? (?:and then|and|aur phir|aur|phir|then) /#, with: "\u{1}").split(separator: "\u{1}").map { read(String($0)) }
    if parts.count > 1, !parts.contains(nil) { return parts.map { $0! } }
    return read(said).map { [$0] }
  }

  /// Only when you name the browser does a question open there; otherwise he reads up and answers. nil = "it": what you just asked about.
  static func browse(_ said: String) -> Order? {
    let s = Letter.clean(said).trimmingCharacters(in: CharacterSet(charactersIn: ".!?। ")), low = s.lowercased()
    if low.contains(#/\b(?:tell me|let me know|batao|bata|bata do|answer me)\b/#) { return nil } // "google it and tell me" wants the answer
    let b = "(?:the |my |a |new )*(browser|web browser|internet|google|chrome|google chrome|safari|brave|brave browser|firefox|edge|arc)(?: browser| tab)?", verb = "(?:search|search for|look up|look for|find|open|open up|show|show me|check|google|pull up|bring up)"
    func groups(_ p: String) -> [String]? {
      guard let m = try! NSRegularExpression(pattern: "(?i)^(?:\(p))$").firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
      return (1..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]).trimmingCharacters(in: CharacterSet(charactersIn: " ,:\"“”")) } ?? "" }
    }
    func made(_ what: String, _ app: String) -> Order? {
      let name = app.lowercased(), what = what.replacing(#/(?i)^(?:for|about) |\s+ko$/#, with: "")
      let it = what.isEmpty || what.wholeMatch(of: #/(?i)(?:it|this|that|them|isko|ise|isse|usko|use|yeh|ye|woh|the answer|that one)/#) != nil
      if let m = what.wholeMatch(of: #/(?i)(.+?) (?:on|in) (?:the )?youtube/#) { return .shop(String(m.1), at: "youtube", in: ["browser", "web browser", "internet", "google"].contains(name) ? nil : name) } // "search DS unit 1 on YouTube in Safari"
      return .browse(it ? nil : what, in: ["browser", "web browser", "internet", "google"].contains(name) ? nil : name)
    }
    // "open it on YouTube", "play that on YouTube in Safari": "it" is what was just searched for.
    if let g = groups("(?:open|play|search|show|find|put)(?: up)?(?: for)? (it|this|that) (?:on|in) (?:the )?(youtube|amazon|flipkart|github|wikipedia|reddit)(?: (?:in|on) \(b))?") { return .shop(g[0], at: g[1].lowercased(), in: g[2].isEmpty ? nil : g[2].lowercased()) }
    // "search running shoes on Amazon", "Flipkart pe headphones dhoondo": the site has a search of its own.
    let at = "(" + inside.keys.sorted { $0.count > $1.count }.joined(separator: "|") + ")", look = "(?:search|search for|look up|look for|find|check|show me|show)"
    for (p, what, site) in [("\(look) (.+?) (?:on|in|at|from) (?:the )?\(at)(?: (?:app|site|website))?(?: (?:in|on) \(b))?", 0, 1), ("(?:search|look|check) (?:on|in|at) \(at)(?: for)? (.+)", 1, 0), ("\(at) (?:pe|par|mein|me) (.+?) (?:search|dhoondo|dhundo|dikhao|dikha do|dikha|dekho|dekh|find)(?: (?:karo|kar do|kar de|kar|do|de))?", 1, 0), ("search \(at) for (.+)", 1, 0)] {
      if let g = groups(p), !g[what].isEmpty { return .shop(g[what], at: g[site].lowercased(), in: g.count > 2 && !["", "browser", "web browser", "internet", "google"].contains(g[2].lowercased()) ? g[2].lowercased() : nil) }
    }
    if let g = groups("open(?: up)? \(b) and (?:search|look|find)(?: up| for)? (.+)") { return made(g[1], g[0]) }
    if let g = groups("(?:search|look|find|check) (?:in|on|with|using) \(b)(?: for| about)?(?: (.+))?") { return made(g[1], g[0]) }
    if let g = groups("\(verb) (.+?) (?:in|on|with|using) \(b)") { return made(g[0], g[1]) }
    if let g = groups("\(b) (?:pe|par|mein|me) (?:(.+?) )?(?:search|khol|kholo|khol do|khol de|dikha|dikhao|dikha do|open|dhoondo|dhundo|dekho|dekh)(?: (?:kar|karo|kar do|kar de|do|de|na))?") { return made(g[1], g[0]) }
    if let g = groups("(.+?) (?:ko )?\(b) (?:pe|par|mein|me) (?:search|khol|kholo|khol do|khol de|dikha|dikhao|dikha do|open|dhoondo|dhundo|dekho|dekh)(?: (?:kar|karo|kar do|kar de|do|de|na))?") { return made(g[0], g[1]) }
    if let g = groups("\(look) (?:some )?(?:images|pictures|photos|pics|wallpapers?) (?:of|for) (?!my )(.+)") ?? groups("(.+?) ki (?:photos?|images?|pictures?|pics?) (?:dikhao|dikha do|dikha|search karo)"), g[0].range(of: "(?i)^(?:meri|mera|mere|my)$", options: .regularExpression) == nil { return .shop(g[0], at: "images", in: nil) }
    // "search GitHub": a place, not a question.
    if let g = groups("(?:search|search for|go to) (?:the )?(.+?)(?: (?:website|site))?"), let u = sites[g[0].lowercased().filter { $0.isLetter || $0.isNumber }], !u.isEmpty { return .browse(g[0], in: nil) }
    if groups("google (?:it|this|that|isko|karo|kar|kar do|kar de)") != nil { return .browse(nil, in: nil) }
    return nil
  }

  static func read(_ said: String) -> Order? {
    var s = said.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".!?।")))
    for p in ["^(?:hey |ok |arre |arey )?(?:ultron|jarvis),? ", "^(?:please|zara|can you|could you|will you|yaar|bhai|abhi),? ", ",? (?:please|yaar|bhai|na|ultron|jarvis|for me|right now)$"] { s = s.replacingOccurrences(of: "(?i)" + p, with: "", options: .regularExpression) }
    let low = s.lowercased(), count = low.split(separator: " ").count
    func has(_ p: String) -> Bool { low.range(of: "\\b(?:\(p))\\b", options: .regularExpression) != nil }
    func groups(_ p: String) -> [String]? {
      guard let m = try! NSRegularExpression(pattern: "(?i)^(?:\(p))$").firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
      return (1..<m.numberOfRanges).compactMap { Range(m.range(at: $0), in: s).map { String(s[$0]).trimmingCharacters(in: CharacterSet(charactersIn: " ,:\"“”")) } }.filter { !$0.isEmpty }
    }
    let kar = "(?:kar|karo|kardo|karde|karna|kar do|kar de|kar dena|kr do|do|de|dena)", mac = "(?:mac|macbook|laptop|computer|system|pc)"
    let asksHow = has("how do|how to|how can|kaise|why|kyu|kyun|kyon")

    // Questions about the Mac and the day.
    if groups("(?:what(?:'s| is) the time|what time is it|time|(?:abhi )?(?:kitne baje|time kya|kya time|time kitna)(?: hai| hain| hua| ho raha| ho gaya| raha| gaye)*)(?: now| abhi)?") != nil { return .time }
    if groups("(?:what(?:'s| is) (?:the |today'?s )?date(?: today)?|what day is (?:it|today)(?: today)?|(?:aaj )?(?:kya |kaunsi |kaun si |kaunsa )?(?:date|tarikh|tareekh|din)(?: kya| kaunsi| kaunsa)?(?: hai)?(?: aaj)?)") != nil { return .date }
    if has("battery"), count <= 7, has("how|what|kitni|kitna|percent|percentage|level|status|left|bachi") || low == "battery" { return .battery }
    if count <= 12, !asksHow, has("weather|mausam|temperature|forecast") || groups("(?:will|is) it (?:going to )?rain.*|.*barish (?:hogi|hoga|hone wali hai|aayegi).*") != nil {
      let when = "(?:today|tomorrow|tonight|now|right now|outside|aaj|kal|abhi|bahar|the|this week|this weekend)"
      let place = groups(".*\\b(?:in|at|of|for)\\s+(.+?)(?:\\s+\(when))*") ?? groups("(?:\(when)\\s+)*(?!(?:what|whats|what's|how|how's|the|kya|kaisa|aaj|kal|mausam|weather|barish|will|is)\\b)(\\w+(?: \\w+)?) (?:ka|ki|mein|me|main) (?:\\w+ ){0,2}(?:mausam|weather|temperature|barish).*") ?? groups("(?!(?:what|whats|what's|how|how's|the|kya|kaisa|today|tomorrow|check|show)\\b)(\\w+) weather(?: \(when))*")
      let name = place?.first.flatMap { p in p.range(of: "(?i)^\(when)$", options: .regularExpression) == nil ? p : nil }
      return .weather(name, tomorrow: has("tomorrow|kal"))
    }
    if has("news|khabar|khabrein|khabre|headlines"), count <= 10, !has("good|bad|great|have|got|achi|achhi|buri|mili|hai yaar|fake|sad"), groups("(?:what|whats|what's|any|show|tell|give|read|aaj|latest|top|headlines|news|khabar|today|taza|get).*|.*(?:sunao|suna do|batao|bata do|bata|dikhao|dikha do|padho|kya hai|kya chal raha hai)") != nil {
      let about = groups(".*(?:news|headlines) (?:about|on|of|from|regarding) (.+)") ?? groups("(?!(?:aaj|kal|taza|latest|today|top|koi|kya)\\b)(\\w+(?: \\w+)?) (?:ki|ke baare mein) (?:latest |taza )?(?:news|khabar|khabrein).*") ?? groups("(?:any |show me |tell me |give me |read |the |latest |top |get )*(?!(?:any|show|tell|give|read|the|latest|top|get|aaj|today|what|whats|what's|news|me)\\b)(\\w+) news(?: today)?")
      return .news(about?.first.flatMap { ["today", "aaj", "the day", "todays", "ki", "main"].contains($0.lowercased()) ? nil : $0 })
    }

    // Switches and levels. Short sentences only, and never "how do I ...".
    if count <= 9, !asksHow {
      let off = has("off|band|bandh|disable|hata|hatao|hata do"), on = has("on|chalu|chala|chalao|chala do|enable|laga|lagao|laga do|start")
      if has("wi-?fi|internet"), off || on { return .wifi(!off) }
      if has("bluetooth"), off || on { return .bluetooth(!off) }
      if has("dark mode|dark theme"), off || on || groups("(?:switch to |go |use )?dark (?:mode|theme)(?: \(kar))?") != nil { return .dark(!off) }
      if has("light mode|light theme"), on || off || groups("(?:switch to |go |use )?light (?:mode|theme)(?: \(kar))?") != nil { return .dark(off) }
      let up = has("up|increase|raise|louder|brighter|badha|badhao|badhana|badha do|badha de|(?:tez|zyada|jyada) (?:kar|karo|kardo)"), down = has("down|decrease|lower|reduce|quieter|dimmer|dim|ghata|ghatao|ghata do|(?:kam|dheere|dheema|dheemi) (?:kar|karo|kardo)")
      let number = low.firstMatch(of: #/\b(\d{1,3})\b/#).flatMap { Int($0.1) }.map { min($0, 100) }
      func level() -> Level? {
        if has("full|max|maximum") { return .to(100) }; if has("half|aadha|aadhi") { return .to(50) }
        if let number { return has("by|se") && (up || down) ? .by(up ? number : -number) : .to(number) }
        return up ? .by(15) : down ? .by(-15) : nil
      }
      if groups("(?:un ?mute)(?: .*)?|.*unmute \(kar)") != nil { return .mute(false) }
      if groups("mute(?: (?:it|the|my|mac|laptop|sound|volume).*)?|(?:mac |laptop |sound |volume |awaaz )?(?:ko )?mute \(kar)|(?:awaaz|awaz|sound) (?:band|off) \(kar)|turn (?:the )?sound off|turn off (?:the )?sound") != nil { return .mute(true) }
      if has("volume|awaaz|awaz|sound") || groups("(?:make it )?(?:louder|quieter)") != nil, let l = level() { return .volume(l) }
      if has("brightness|roshni") || (has("screen|display") && has("brighter|dimmer|dim|bright")), let l = level() { return .brightness(l) }
    }

    // Inside the app in front.
    if let g = groups("(?:point|pointing)(?: your staff)?(?: at| to| towards?)?(?: the)? (.+)") ?? groups("(?:show me |tell me )?where(?:'s| is| are) (?:the )?(.+? (?:button|field|tab|video|bar|icon|link|menu))(?: is)?") ?? groups("show me (?:the )?(.+? (?:button|field|tab|video|bar|icon|link))") ?? groups("(.+?) (?:ki taraf|ki or|pe|par|ko)? ?(?:point|ishara|ishaara) (?:kar|karo|kar do|kar de)") ?? groups("(.+? (?:button|field|tab|video|bar|icon|link)) (?:kahan|kaha|kidhar) (?:hai|h)(?: dikha(?:o| do| de)?)?") { return .point(g[0]) }
    if low.contains(listed), let g = groups("(?:open|play|click|choose|select)(?: on)? (?:the )?(.+? (?:video|result|link))") ?? groups("(.+? (?:video|result|link|wala|wali)) (?:khol|chala|laga|play|open)(?:o| do| de| kar| karo| kar do| kar de)?") { return .click(g[0]) }
    if let g = groups("(?:click|tap|double click)(?: on)? (.+)") ?? groups("(.+?) (?:pe |par |ko )?(?:click|tap|daba|dabao|daba do|daba de)(?: \(kar))?"), !asksHow { return Keys.read(g[0]) != nil && !low.contains("click") ? .press(g[0]) : .click(g[0]) }
    if let g = groups("(?:press|hit)(?: the)? (.+)") { return Keys.read(g[0]) != nil ? .press(g[0]) : .click(g[0]) }
    if let g = groups("type (?:out )?(.+?)(?: (?:in|into) the (.+?)(?: (?:field|box|bar))?)?") { return .type(g[0], into: g.count > 1 ? g[1] : nil) }
    if let g = groups("(.+?) (?:type|likh) (?:karo|kar do|kar de|kar|do|de)") { return .type(g[0], into: nil) }
    if groups("scroll(?: \(kar)| down| (?:a )?(?:bit|little) down)?|(?:neeche|niche) (?:scroll )?(?:\(kar)|jao|ja)") != nil { return .scroll(down: true) }
    if groups("scroll (?:back )?up|(?:upar|oopar) (?:scroll )?(?:\(kar)|jao|ja)") != nil { return .scroll(down: false) }

    // The Mac itself. "laptop band karo" must come before closing an app.
    if groups("lock(?: (?:the |my |this )?(?:screen|\(mac)))?|(?:screen|\(mac)) (?:ko )?lock \(kar)") != nil { return .lock }
    if groups("(?:put (?:the |my |this )?\(mac) to sleep|sleep (?:the |my )?\(mac)|\(mac) (?:ko )?(?:sula|sleep|sleep mein|sleep pe)(?: daal)? ?\(kar))") != nil { return .sleep }
    if groups("(?:restart|reboot)(?: (?:the |my |this )?\(mac))?|\(mac) (?:ko )?(?:restart|reboot) \(kar)") != nil { return .restart }
    if groups("(?:shut ?down|turn off|switch off|power off)(?: (?:the |my |this )?\(mac))|shut ?down|\(mac) (?:ko )?(?:band|bandh|shut ?down|off) \(kar)") != nil { return .shutDown }
    if has("screen ?shot"), count <= 6, groups("(?:take|capture|grab)?(?: a| the)? ?screen ?shot(?: of (?:the |my )?screen)?|(?:ek )?screen ?shot (?:le|lo|lelo|le lo|le le|lena|kheech|kheecho|kheench lo)") != nil { return .screenshot }

    // Files.
    let newest = "(?:latest|last|newest|most recent|recent|aakhri|sabse naya|sabse nayi)"
    if let g = groups("(?:open|show|find|kholo|dikhao)?(?: me)?(?: my| the| meri| mera)? ?\(newest) (screen ?shot|download|downloaded file)s?(?: (?:kholo|khol do|dikhao|dikha do|open karo|open kar do))?") { return .latest(screenshot: g[0].lowercased().hasPrefix("screen")) }
    let fileWord = "(?:files?|pdfs?|docs?|docx|documents?|folders?|photos?|images?|pictures?|pics?|ppts?|presentations?|spreadsheets?|excel|xlsx?|csv|resume|cv|videos?|zip|invoice|certificate|marksheet)"
    let name = { (t: String) in t.replacingOccurrences(of: "(?i)^(?:(?:for|me|my|the|a|mera|meri|mere|woh|wo|wali|wala|named|called) )+|(?: (?:file|named|called|on my mac|on my laptop|wali|wala|ko))+$", with: "", options: .regularExpression) }
    if let g = groups("(?:find|locate|search|look)(?: for)? (.+?) (?:on|in) (?:my |the |this )?(?:mac|macbook|laptop|computer|files|downloads|documents)") ?? groups("(?:search|look in|look through) my (?:files|mac|laptop|computer|downloads)(?: for)? (.+)") { return .find(name(g[0])) }
    if let g = groups("(?:find|locate|search(?: for)?|look for|where(?:'s| is| are)|dhoondo|dhundho) (.*\\b\(fileWord)\\b.*)") ?? groups("(.*\\b\(fileWord)\\b.*?) (?:dhoondo|dhundo|dhundho|dhoond do|dhund do|dhoondh do|find \(kar)|kahan hai|kaha hai)") { return .find(name(g[0])) }

    // Music, video and searching.
    let song = "(?:music|song|songs|gaana|gana|gaane|gane|video|track|audio)"
    if groups("(?:next|skip)(?: (?:the |this )?\(song))?|skip (?:it|this)(?: one)?|(?:agla|next)(?: wala)? \(song)(?: (?:chalao|chala do|bajao|baja do|laga do|lagao|\(kar)))?|\(song) (?:badlo|badal do|change \(kar))|change the song") != nil { return .media(.next) }
    if groups("(?:previous|go back a)(?: \(song))?|(?:pichla|previous)(?: wala)? \(song)(?: (?:chalao|chala do|bajao|baja do|laga|lagao|laga do|\(kar)))?") != nil { return .media(.previous) }
    if groups("pause(?: (?:it|the |this |my )?\(song)?)?|stop (?:the |this |my )?\(song)|\(song) (?:ko )?(?:pause|band|bandh|stop|rok|roko)(?: \(kar))?") != nil { return .media(.pause) }
    if groups("(?:play|resume|unpause)(?: (?:it|the |my )?\(song)?)?|\(song) (?:chalu \(kar)|resume \(kar)|play \(kar))") != nil { return .media(.play) }
    if let g = groups("(?:search|look up|find) (?:for )?(.+?) (?:on|in) youtube") ?? groups("(?:search )?youtube (?:pe|par|mein|for) (.+?)(?: (?:search|dhoondo|dhundho|dikhao)(?: \(kar))?)") { return .search(g[0], youTube: true) }
    if let g = groups("play (.+?)(?: (?:on|from|in) (?:youtube|spotify|apple music))?") ?? groups("(?:youtube (?:pe|par) )?(.+?) (?:baja|bajao|baja do|baja de)") ?? groups("youtube (?:pe|par) (.+?) (?:chala|chalao|chala do|chala de|laga|lagao|laga do|laga de)") ?? groups("(.*\\b\(song)) (?:chala|chalao|chala do|chala de|laga|lagao|laga do|laga de)") { return .play(g[0]) }
    // "search for ..." without a browser in it wants an answer, so it is not an order.
    if let g = groups("google (.+?)") ?? groups("(.+?) google \(kar)"), !has("tell me|batao|bata") { return .browse(g[0], in: nil) }

    // Apps, sites and folders.
    if let g = groups("(?:open|launch|go to|open up)(?: up)? (.+)") ?? groups("(.+?) (?:khol|kholo|kholna|khol do|khol de|khol dena|open \(kar)|chalu \(kar))") {
      let what = name(g[0].replacingOccurrences(of: "(?i) (?:app|application|website|site|folder|ka folder|wala folder)$", with: "", options: .regularExpression))
      return what.range(of: "(?i)^(?:up|it|this|that|a|to .*|.*\\b(?:chat|message|msg|and|aur)\\b.*)$", options: .regularExpression) == nil ? .open(what) : nil
    }
    if let g = groups("(?:quit|close|exit) (.+)") ?? groups("(.+?) (?:ko )?(?:band|bandh|close|quit) (?:kar|karo|kardo|karde|karna|kar do|kar de|kar dena)") {
      let what = name(g[0].replacingOccurrences(of: "(?i) (?:app|application)$", with: "", options: .regularExpression))
      return what.split(separator: " ").count <= 4 && what.range(of: "(?i)^(?:it|this|that|yeh|ye|isko|sab|all|everything)$", options: .regularExpression) == nil ? .quit(what) : nil
    }
    return nil
  }

  /// Names worth listening for.
  /// Sites that can be searched from outside; the words go at the end.
  static let inside = ["amazon": "https://www.amazon.in/s?k=", "flipkart": "https://www.flipkart.com/search?q=", "myntra": "https://www.myntra.com/", "github": "https://github.com/search?q=", "wikipedia": "https://en.wikipedia.org/w/index.php?search=", "reddit": "https://www.reddit.com/search/?q=", "linkedin": "https://www.linkedin.com/search/results/all/?keywords=", "instagram": "https://www.instagram.com/explore/search/keyword/?q=", "twitter": "https://x.com/search?q=", "spotify": "https://open.spotify.com/search/", "netflix": "https://www.netflix.com/search?q=", "google maps": "https://www.google.com/maps/search/", "maps": "https://www.google.com/maps/search/", "gmail": "https://mail.google.com/mail/u/0/#search/", "stack overflow": "https://stackoverflow.com/search?q=", "pinterest": "https://www.pinterest.com/search/pins/?q=", "images": "https://www.google.com/search?udm=2&q="]
  static let known = ["GitHub", "YouTube", "WhatsApp", "Instagram", "Gmail", "Google", "LinkedIn", "Netflix", "Spotify", "ChatGPT", "Claude", "Vercel", "Supabase", "Reddit", "Flipkart", "Amazon", "Wikipedia"]
  static let sites = ["supabase": "https://supabase.com/dashboard", "tavily": "https://app.tavily.com", "browser": "https://www.google.com", "youtube": "https://www.youtube.com", "gmail": "https://mail.google.com", "email": "https://mail.google.com", "google": "https://www.google.com", "github": "https://github.com", "instagram": "https://www.instagram.com", "insta": "https://www.instagram.com", "facebook": "https://www.facebook.com", "twitter": "https://x.com", "x": "https://x.com", "linkedin": "https://www.linkedin.com", "netflix": "https://www.netflix.com", "reddit": "https://www.reddit.com", "amazon": "https://www.amazon.in", "flipkart": "https://www.flipkart.com", "spotify": "https://open.spotify.com", "chatgpt": "https://chatgpt.com", "claude": "https://claude.ai", "googlemaps": "https://maps.google.com", "googledrive": "https://drive.google.com", "drive": "https://drive.google.com", "googledocs": "https://docs.google.com", "googlecalendar": "https://calendar.google.com", "hotstar": "https://www.hotstar.com", "primevideo": "https://www.primevideo.com", "wikipedia": "https://www.wikipedia.org", "whatsappweb": "https://web.whatsapp.com", "vercel": "https://vercel.com"]
  static let folders = ["downloads": "Downloads", "download": "Downloads", "desktop": "Desktop", "documents": "Documents", "pictures": "Pictures", "movies": "Movies", "home": "", "ultronnotes": "Jarvis/Notes.md", "ultronmemory": "Jarvis/Memory.md", "jarvisnotes": "Jarvis/Notes.md", "jarvismemory": "Jarvis/Memory.md", "yourmemory": "Jarvis/Memory.md"]
  static let nicknames = ["vscode": "Visual Studio Code", "vs code": "Visual Studio Code", "chrome": "Google Chrome", "edge": "Microsoft Edge", "settings": "System Settings", "system preferences": "System Settings", "word": "Microsoft Word", "powerpoint": "Microsoft PowerPoint"]
}
