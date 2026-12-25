import Foundation

/// Finds the time in "kal subah nau baje gym yaad dilana" or "remind me at 6 to call Maa", and what is left without it.
/// Plain code, not a model: a wrong guess here is a missed appointment. "Kal" means tomorrow, because reminders look forward.
struct When {
  var date: Date?
  var rest: String

  private static let numbers: [String: Int] = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "fifteen": 15, "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50,
    "ek": 1, "do": 2, "teen": 3, "tin": 3, "char": 4, "chaar": 4, "paanch": 5, "panch": 5, "chhe": 6, "che": 6, "chhah": 6, "saat": 7, "aath": 8, "nau": 9, "das": 10, "dus": 10, "gyarah": 11, "barah": 12, "baarah": 12, "pandrah": 15, "bees": 20, "tees": 30, "chalis": 40, "pachas": 50]
  private static let weekdays: [String: Int] = ["sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7, "ravivar": 1, "itvaar": 1, "itwar": 1, "somvar": 2, "somwar": 2, "mangalvar": 3, "mangalwar": 3, "budhvar": 4, "budhwar": 4, "guruvar": 5, "guruwar": 5, "shukravar": 6, "shukrawar": 6, "shanivar": 7, "shaniwar": 7]
  private static let months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"]
  private enum Part { case morning, noon, evening, night }

  static func find(in text: String, now: Date = Date(), calendar cal: Calendar = .current) -> When {
    var s = " " + text.replacing(#/[,?!]/#, with: " ") + " "
    /// Takes the first match out of the sentence and returns its groups.
    func take(_ pattern: String) -> [String]? {
      let re = try! NSRegularExpression(pattern: "(?i)(?<=\\s)" + pattern + "(?=[\\s.]|$)")
      guard let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) else { return nil }
      let groups = (0..<m.numberOfRanges).map { Range(m.range(at: $0), in: s).map { String(s[$0]).lowercased() } ?? "" }
      s.replaceSubrange(Range(m.range, in: s)!, with: " ")
      return groups
    }
    // "nau baje" -> "9 baje". Only next to a time word: "do" is also "give", "saat" also "with".
    let words = numbers.keys.sorted { $0.count > $1.count }.joined(separator: "|"), units = "baje|bajay|baj|a\\.?m|p\\.?m|o'?clock|minutes?|mins?|ghant[ea]|hours?|days?|din|tarikh"
    for p in ["(?<=\\s)(\(words))(?=\\s+(?:\(units))\\b)", "(?<=\\s(?:at|saade|sade|sawa|paune)\\s)(\(words))(?=\\s)"] {
      let re = try! NSRegularExpression(pattern: "(?i)" + p)
      while let m = re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)), let r = Range(m.range(at: 1), in: s) { s.replaceSubrange(r, with: String(numbers[s[r].lowercased()]!)) }
    }

    // "in 10 minutes", "10 minute mein", "aadhe ghante baad"
    let much = "(\\d+|half an?|half|an?|aadhe|aadha|dedh|dhai|adhai)", unit = "(minutes?|mins?|hours?|hrs?|ghant[ea]|days?|din)"
    if let g = take("(?:in|after)\\s+\(much)\\s+\(unit)") ?? take("\(much)\\s+\(unit)\\s+(?:mein|me|main|baad|ke baad|mein se|later|from now)") {
      let n: Double = g[1].hasPrefix("half") || g[1].hasPrefix("aadh") ? 0.5 : g[1] == "dedh" ? 1.5 : g[1].hasSuffix("dhai") ? 2.5 : Double(g[1]) ?? 1
      let each: Double = g[2].hasPrefix("m") ? 60 : g[2].hasPrefix("d") ? 86400 : 3600
      return When(date: now.addingTimeInterval(n * each), rest: tidy(s))
    }

    var day: Date?, part: Part?, hour: Int?, minute = 0, fixed = false // fixed: am, pm or a 24-hour time
    let today = cal.startOfDay(for: now)
    func plus(_ n: Int, _ d: Date) -> Date { cal.date(byAdding: .day, value: n, to: d)! }
    if take("day after tomorrow") ?? take("parso[nh]?(?: ko)?") != nil { day = plus(2, today) }
    else if take("tomorrow") ?? take("kal(?: ko)?") != nil { day = plus(1, today) }
    else if take("tonight") != nil { day = today; part = .night }
    else if take("today") ?? take("aaj") != nil { day = today }
    else if let g = take("(?:on\\s+|next\\s+|this\\s+|is\\s+|agle\\s+)?(\(weekdays.keys.joined(separator: "|")))(?:\\s+ko)?") {
      let ahead = (weekdays[g[1]]! - cal.component(.weekday, from: now) + 7) % 7
      day = plus(ahead, today)
    } else {
      let month = "(\(months.joined(separator: "|")))[a-z]*"
      var d = 0, m = cal.component(.month, from: now), named = false
      if let g = take("(?:on\\s+)?(\\d{1,2})(?:st|nd|rd|th)?\\s+(?:of\\s+)?\(month)(?:\\s+ko)?") { d = Int(g[1])!; m = months.firstIndex(of: g[2])! + 1; named = true }
      else if let g = take("(?:on\\s+)?\(month)\\s+(\\d{1,2})(?:st|nd|rd|th)?") { d = Int(g[2])!; m = months.firstIndex(of: g[1])! + 1; named = true }
      else if let g = take("(\\d{1,2})\\s+tarikh(?:\\s+ko)?") ?? take("on the (\\d{1,2})(?:st|nd|rd|th)") { d = Int(g[1])! }
      if d > 0 {
        let year = cal.component(.year, from: now)
        for step in 0..<13 { // the next such day that exists
          let c = named ? DateComponents(year: year + step, month: m, day: d) : DateComponents(year: year + (m - 1 + step) / 12, month: (m - 1 + step) % 12 + 1, day: d)
          if c.isValidDate(in: cal), let x = cal.date(from: c), x >= today { day = x; break }
        }
      }
    }

    if take("(?:at\\s+)?noon") != nil { hour = 12; fixed = true } else if take("(?:at\\s+)?midnight") != nil { hour = 0; fixed = true; day = plus(1, day ?? today) }
    else if let g = take("(?:at\\s+|around\\s+)?(?:(saade|sade|sawa|paune)\\s+)?(\\d{1,2})(?:[:.](\\d{2}))?\\s*(baje|bajay|baj|o'?clock)?\\s*(a\\.?m\\.?|p\\.?m\\.?)(?:\\s+ko)?")
      ?? take("(?:at\\s+|around\\s+)?(?:(saade|sade|sawa|paune)\\s+)?(\\d{1,2})(?:[:.](\\d{2}))?\\s*(baje|bajay|baj|o'?clock)()(?:\\s+(?:ko|tak))?")
      ?? take("(?:at\\s+|around\\s+)?(saade|sade|sawa|paune)\\s+(\\d{1,2})()()()") ?? take("(?:at\\s+|around\\s+)()(\\d{1,2})(?:[:.](\\d{2}))?()()") ?? take("()(\\d{1,2}):(\\d{2})()()") {
      var h = Int(g[2])!; minute = Int(g[3]) ?? 0
      switch g[1] { case "saade", "sade": minute = 30; case "sawa": minute = 15; case "paune": h -= 1; minute = 45; default: break }
      guard h <= 23, minute < 60 else { return When(date: nil, rest: tidy(text)) }
      if !g[5].isEmpty { h = h % 12 + (g[5].hasPrefix("p") ? 12 : 0); fixed = true } else if h > 12 || h == 0 { fixed = true }
      hour = h
    }
    if let g = take("(?:in the\\s+|this\\s+)?(subah|savere|morning|dopahar|dopeher|afternoon|shaam|sham|evening|raat|night)(?:\\s+(?:ko|mein|me|ke))?") {
      switch g[1] { case "subah", "savere", "morning": part = .morning; case "dopahar", "dopeher", "afternoon": part = .noon; case "shaam", "sham", "evening": part = .evening; default: part = .night }
    }
    guard day != nil || hour != nil || part != nil else { return When(date: nil, rest: tidy(s)) }

    func at(_ d: Date, _ h: Int) -> Date { cal.date(bySettingHour: h, minute: minute, second: 0, of: d)! }
    var result: Date
    if let h = hour {
      if fixed { result = at(day ?? today, h) }
      else {
        switch part {
        case .morning: result = at(day ?? today, h % 12)
        case .noon, .evening: result = at(day ?? today, h % 12 + 12)
        case .night: result = h >= 6 && h < 12 ? at(day ?? today, h + 12) : at(plus(1, day ?? today), h % 12) // "raat 1 baje" is after midnight
        case nil:
          // Nothing said: the sensible half of the day for another day, else the next one coming.
          if let d = day, d > today { result = at(d, h == 12 ? 12 : h < 7 ? h + 12 : h) }
          else { result = [(today, h % 12), (today, h % 12 + 12), (plus(1, today), h % 12), (plus(1, today), h % 12 + 12)].filter { $0.1 >= 6 }.map { at($0.0, $0.1) }.first { $0 > now }! } // never 1 am unless you say "raat"
        }
      }
    } else { result = at(day ?? today, [.morning: 9, .noon: 14, .evening: 18, .night: 21][part ?? .morning]!) }
    if part == .night, let h = hour, h % 12 < 6, !fixed, day == nil, at(today, h % 12) > now { result = at(today, h % 12) } // said after midnight
    if result <= now { result = plus(day == nil ? 1 : day == today && s != " " && weekdays.keys.contains(where: { text.lowercased().contains($0) }) ? 7 : 0, result) }
    return When(date: result > now ? result : nil, rest: tidy(s))
  }

  private static func tidy(_ s: String) -> String { s.replacing(#/\s+/#, with: " ").trimmingCharacters(in: CharacterSet.whitespaces.union(.punctuationCharacters)) }

  /// "tomorrow at 9:30 am" / "कल सुबह 9:30 बजे": how a time is said back, so a wrong one is noticed at once.
  static func say(_ d: Date, _ lang: Lang, now: Date = Date(), calendar cal: Calendar = .current) -> String {
    let h = cal.component(.hour, from: d), m = cal.component(.minute, from: d), days = cal.dateComponents([.day], from: cal.startOfDay(for: now), to: cal.startOfDay(for: d)).day!
    let clock = "\(h % 12 == 0 ? 12 : h % 12)" + (m == 0 ? "" : String(format: ":%02d", m)), f = DateFormatter()
    f.calendar = cal; f.timeZone = cal.timeZone; f.locale = Locale(identifier: lang == .english ? "en_IN" : "hi_IN"); f.dateFormat = days < 7 ? "EEEE" : "d MMMM"
    if lang == .english { return (days == 0 ? "today" : days == 1 ? "tomorrow" : "on " + f.string(from: d)) + " at \(clock) \(h < 12 ? "am" : "pm")" }
    return (days == 0 ? "आज" : days == 1 ? "कल" : days == 2 ? "परसों" : f.string(from: d) + " को") + (h < 4 ? " रात " : h < 12 ? " सुबह " : h < 16 ? " दोपहर " : h < 20 ? " शाम " : " रात ") + "\(clock) बजे"
  }
}
