import Foundation
import JavaScriptCore

/// The only things that leave this Mac: the name of a city, a news topic, or the question you asked to look up.
enum Web {
  static func link(_ base: String, _ q: [String: String]) -> URL { var c = URLComponents(string: base)!; c.queryItems = q.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }; c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B"); return c.url! }
  /// "last IPL winner" -> "2026 IPL winner": pages are filed under the year.
  static func dated(_ q: String, _ now: Date) -> String { let y = Calendar.current.component(.year, from: now); return q.replacing(#/(?i)\b(?:last|latest|most recent|recent|current|this year'?s?)\b(?! year)/#, with: "\(y)").replacing(#/(?i)\blast year'?s?\b/#, with: "\(y - 1)") }
  /// What can be different by now is never told from memory.
  static func changes(_ q: String) -> Bool { q.contains(#/(?i)\b(20[2-9]\d|last|latest|current|currently|now|today|price|rate|score|goals|runs|record|age|old|population|abhi|aaj|kal|kitne ka|ceo|minister|president|captain|chairman|winner|won)\b/#) }
  /// "Is there an India match today?" -> "When and where is the next India match?" Every sports page says "match today" on every day,
  /// so a yes means nothing; a day and a date do.
  static func nextMatch(_ p: (question: String, search: String)) -> (question: String, search: String) {
    guard p.question.contains(#/(?i)^(?:is|are|does|do|will)\b.*\b(?:match|game|play|playing)\b.*\b(?:today|tonight|tomorrow)\b/#) else { return p }
    let who = p.search.replacing(#/(?i)\b(?:match|game|today|tonight|tomorrow|schedule|cricket)\b/#, with: "").split(separator: " ").joined(separator: " ")
    return ("On which weekday and date is the next \(who) match, against whom and where?", "\(who) next match date venue schedule")
  }
  /// Dates are checked by the calendar: the weekday must be right, what is "next" cannot be over, and "yesterday" was not last week.
  static func possible(_ answer: String, _ question: String, _ now: Date) -> Bool {
    let cal = Calendar.current, today = cal.startOfDay(for: now), months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"], days = ["sun", "mon", "tue", "wed", "thu", "fri", "sat"], t = answer.lowercased()
    var dates: [Date] = []
    func add(_ weekday: Substring?, _ d: Substring, _ m: Substring, _ y: Substring?) -> Bool {
      guard let day = Int(d), let month = months.firstIndex(of: String(m.prefix(3))), let date = cal.date(from: DateComponents(year: y.flatMap { Int($0) } ?? cal.component(.year, from: now), month: month + 1, day: day)) else { return true }
      dates.append(date); return weekday.map { days.firstIndex(of: String($0.prefix(3))) == cal.component(.weekday, from: date) - 1 } ?? true
    }
    for m in t.matches(of: #/(?:\b(sun|mon|tues|wednes|thurs|fri|satur)day,? (?:the )?)?\b(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]* (\d{1,2})(?:st|nd|rd|th)?\b(?:,? (\d{4}))?/#) where !add(m.1, m.3, m.2, m.4) { return false }
    for m in t.matches(of: #/(?:\b(sun|mon|tues|wednes|thurs|fri|satur)day,? (?:the )?)?\b(\d{1,2})(?:st|nd|rd|th)? (?:of )?(jan|feb|mar|apr|may|jun|jul|aug|sep|oct|nov|dec)[a-z]*(?:,? (\d{4}))?/#) where !add(m.1, m.2, m.3, m.4) { return false }
    let q = question.lowercased()
    if q.contains(#/\bnext\b/#) { return dates.contains { $0 >= today } }
    if q.contains("yesterday"), !dates.isEmpty { return dates.contains { $0 >= today.addingTimeInterval(-172_800) } }
    return true
  }
  /// Different from one day to the next: old pages about it are worse than none.
  static func daily(_ q: String) -> Bool { q.contains(#/(?i)\b(today|tonight|now|yesterday|tomorrow|latest|price|rate|score|scored|match|goals|runs|centuries|record|weather|news|aaj|abhi|kal)\b/#) }
  static func search(_ q: String) -> URL { link("https://www.google.com/search", ["q": q]) }
  static func youTube(_ q: String) -> URL { link("https://www.youtube.com/results", ["search_query": q]) }
  static func news(_ topic: String?) -> URL { topic.map { link("https://news.google.com/rss/search", ["q": $0, "hl": "en-IN", "gl": "IN", "ceid": "IN:en"]) } ?? link("https://news.google.com/rss", ["hl": "en-IN", "gl": "IN", "ceid": "IN:en"]) }
  static func place(_ name: String) -> URL { link("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "1"]) }
  static func forecast(_ p: Place) -> URL { link("https://api.open-meteo.com/v1/forecast", ["latitude": "\(p.latitude)", "longitude": "\(p.longitude)", "timezone": "auto", "forecast_days": "2", "current": "temperature_2m,weather_code", "daily": "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code"]) }
static func titles(_ q: String) -> URL { link("https://en.wikipedia.org/w/api.php", ["action": "query", "format": "json", "list": "search", "srsearch": q, "srlimit": "3", "srprop": ""]) }
  static func article(_ title: String) -> URL { link("https://en.wikipedia.org/w/api.php", ["action": "query", "format": "json", "prop": "extracts", "explaintext": "1", "redirects": "1", "titles": title]) }

  struct Place: Decodable { let name: String, latitude: Double, longitude: Double }
  struct Places: Decodable { let results: [Place]? }
  struct Sky: Decodable {
    struct Now: Decodable { let temperature_2m: Double, weather_code: Int }
    struct Days: Decodable { let temperature_2m_max: [Double], temperature_2m_min: [Double], precipitation_probability_max: [Int?], weather_code: [Int] }
    let current: Now, daily: Days
  }
  /// Read out from the numbers by code, so no model can make up a temperature.
  static func say(_ s: Sky, at place: String, tomorrow: Bool, _ lang: Lang) -> (String, String) {
    let d = tomorrow ? 1 : 0, low = Int(s.daily.temperature_2m_min[d].rounded()), high = Int(s.daily.temperature_2m_max[d].rounded()), rain = s.daily.precipitation_probability_max[d] ?? 0, now = Int(s.current.temperature_2m.rounded())
    let (en, hi): (String, String) = switch tomorrow ? s.daily.weather_code[1] : s.current.weather_code {
    case 0: ("clear", "साफ़"); case 1, 2: ("a few clouds", "हल्के बादल"); case 3: ("cloudy", "बादल"); case 45, 48: ("foggy", "कोहरा")
    case 51...67, 80...82: ("rain", "बारिश"); case 71...77, 85, 86: ("snow", "बर्फ़"); case 95...99: ("thunderstorms", "तूफ़ान"); default: ("mixed", "मिला-जुला मौसम") }
    if lang == .english { let t = tomorrow ? "\(place) tomorrow: \(en), \(low) to \(high) degrees, \(rain)% chance of rain." : "\(place): \(now) degrees now, \(en). Today \(low) to \(high), \(rain)% chance of rain."; return (t, t.replacingOccurrences(of: "%", with: " percent")) }
    let t = tomorrow ? "कल \(low) से \(high) degree, \(hi)। बारिश का chance \(rain)%।" : "अभी \(now) degree, \(hi)। आज \(low) से \(high)। बारिश का chance \(rain)%।"
    return ("\(place): " + roman(t), "\(place) में " + t.replacingOccurrences(of: "%", with: " percent"))
  }

  /// Headlines without the newspaper's name at the end.
  static func headlines(_ rss: Data) -> [(title: String, day: Date)] {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
    return String(decoding: rss, as: UTF8.self).components(separatedBy: "<item>").dropFirst().compactMap { item in
      guard let t = item.firstMatch(of: #/(?s)<title>(.*?)<\/title>/#) else { return nil }
      let title = plain(String(t.1)).replacing(#/ - [^-]{2,40}$/#, with: "")
      return title.isEmpty ? nil : (title, item.firstMatch(of: #/<pubDate>(.*?)<\/pubDate>/#).flatMap { f.date(from: String($0.1)) } ?? .distantPast)
    }
  }
  private static func plain(_ s: String) -> String { [("<![CDATA[", ""), ("]]>", ""), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&apos;", "'"), ("&nbsp;", " "), ("&amp;", "&")].reduce(s) { $0.replacingOccurrences(of: $1.0, with: $1.1) }.trimmingCharacters(in: .whitespacesAndNewlines) }

  static func found(_ json: Data) -> [String] {
    struct R: Decodable { struct Q: Decodable { struct S: Decodable { let title: String }; let search: [S] }; let query: Q? }
    return (try? JSONDecoder().decode(R.self, from: json))?.query?.search.map(\.title) ?? []
  }
  static func text(_ json: Data) -> String {
    struct R: Decodable { struct Q: Decodable { struct P: Decodable { let extract: String? }; let pages: [String: P] }; let query: Q? }
    return (try? JSONDecoder().decode(R.self, from: json))?.query?.pages.values.first?.extract ?? ""
  }

  /// "(born 5 November 1988)" -> "(born 5 November 1988, now 38 years old)": he should not have to do that sum.
  static func aged(_ t: String, _ now: Date) -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "d MMMM yyyy"
    return t.replacing(#/\(([^()]{0,120}?)born (\d{1,2} \w+ \d{4})([^()]{0,40})\)/#) { m in
      guard let d = f.date(from: String(m.2)), let y = Calendar.current.dateComponents([.year], from: d, to: now).year else { return String(m.0) }
      return "(\(m.1)born \(m.2), now \(y) years old\(m.3))"
    }
  }

  /// The few pieces of long pages that are about the question: rare words of it count most, and numbers count when it asks for one.
  static func passages(_ pages: [(title: String, text: String)], for question: String, keep: Int = 6, now: Date = Date()) -> [String] {
    func stems(_ t: String) -> Set<String> { Set(Notebook.keywords(t).map { String($0.prefix(5)) }) }
    let want = stems(question), number = question.lowercased().contains(#/\b(how (?:many|much|old|tall|high|far|long|big)|when|total|number|price|cost|age|height|population|date|year|goals|runs|record)\b/#)
    var all: [(where: Int, text: String, stems: Set<String>)] = [], first: [String] = []
    for p in pages {
      let lines = aged(p.text, now).components(separatedBy: "\n").filter { $0.count > 60 }
      if first.count < 2 { first.append("\(p.title): \(lines.prefix(3).joined(separator: " ").prefix(first.isEmpty ? 1000 : 450))") }
      for l in lines.dropFirst() { // cut long paragraphs into pieces of a few sentences
        var piece = ""
        for sentence in l.components(separatedBy: ". ") { piece += sentence + ". "; if piece.count > 280 { all.append((all.count, "\(p.title): \(piece)", stems(piece))); piece = "" } }
        if piece.count > 50 { all.append((all.count, "\(p.title): \(piece)", stems(piece))) }
      }
    }
    let rare = Dictionary(uniqueKeysWithValues: want.map { w in (w, log(Double(all.count + 1) / Double(all.filter { $0.stems.contains(w) }.count + 1)) + 0.2) })
    let best = all.map { a in (a, want.reduce(0) { $0 + (a.stems.contains($1) ? rare[$1]! : 0) } + (number && a.text.contains(#/\d/#) ? 0.4 : 0) + (a.text.contains(#/\b(?:as of|currently|incumbent|current)\b/#) ? 0.5 : 0)) }.sorted { $0.1 > $1.1 }.prefix(keep)
    return first + best.sorted { $0.0.where < $1.0.where }.map { String($0.0.text.prefix(420)) }
  }

  static func results(_ json: Data) -> [String]? {
    struct R: Decodable { struct Hit: Decodable { let title: String, content: String, published_date: String? }; let results: [Hit] }
    guard let r = try? JSONDecoder().decode(R.self, from: json), !r.results.isEmpty else { return nil }
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "EEE, dd MMM yyyy"
    // Newest first; a page without a date may be old and says so.
    let sorted = r.results.map { ($0, $0.published_date.flatMap { f.date(from: String($0.prefix(16))) } ?? .distantPast) }.sorted { $0.1 > $1.1 }.map(\.0)
    return sorted.map { "\($0.title), \($0.published_date.map { String($0.prefix(16)) } ?? "no date"): \($0.content.replacingOccurrences(of: "\n", with: " ").prefix(600))" }
  }
  /// "How many goals ..." must be answered with goals, not trophies.
  static func fits(_ answer: String, _ question: String) -> Bool {
    if question.contains(#/(?i)\b(?:price|cost|rate|how (?:many|much|old|tall|high|far|long)|population|height)\b/#), !answer.contains(#/\d/#) { return false }
    guard let m = question.firstMatch(of: #/(?i)\bhow (?:many|much) (\w+)/#), m.1.count > 3 else { return true }
    return answer.lowercased().contains(m.1.lowercased().prefix(4))
  }

  /// The few lines out of the search results that are about the question. Reading is what takes him longest, so he reads little.
  static func best(_ hits: [String], for question: String, keep: Int = 6) -> [String] {
    func stems(_ t: String) -> Set<String> { Set(Notebook.keywords(t).map { String($0.prefix(5)) }) }
    let want = stems(question); var all: [(Int, String, Double)] = []
    for h in hits {
      let cut = h.range(of: ": "), head = cut.map { String(h[..<$0.lowerBound]) } ?? "", body = cut.map { String(h[$0.upperBound...]) } ?? h, title = head.suffix(18).contains(",") ? "\(head.prefix(45))… \(head.suffix(17))" : String(head.prefix(60))
      var piece = ""
      func add() { if piece.count > 25 { all.append((all.count, "\(title): \(piece)", Double(stems(piece).intersection(want).count) + (piece.contains(#/\d/#) ? 0.6 : 0) - Double(all.count) * 0.02)) }; piece = "" }
      for s in body.components(separatedBy: ". ") { piece += s + ". "; if piece.count > 200 { add() } }; add()
    }
    return all.sorted { $0.2 > $1.2 }.prefix(keep).sorted { $0.0 < $1.0 }.map { String($0.1.prefix(380)) }
  }

  /// Sums are done by arithmetic, not by a language model. Only digits and + - * / ( ) are let in.
  static func sum(_ s: String) -> String? {
    guard s.wholeMatch(of: #/[\d\s+\-*\/().]{1,80}/#) != nil, s.contains(#/\d\s*[+\-*\/]/#), let n = JSContext()?.evaluateScript(s), n.isNumber, n.toDouble().isFinite else { return nil }
    let f = NumberFormatter(); f.locale = Locale(identifier: "en_IN"); f.numberStyle = .decimal; f.maximumFractionDigits = 4; return f.string(from: n.toDouble() as NSNumber)
  }
  static func firstVideo(_ html: Data) -> URL? { String(decoding: html, as: UTF8.self).firstMatch(of: #/"videoRenderer":\{"videoId":"([\w-]{11})"/#).flatMap { URL(string: "https://www.youtube.com/watch?v=\($0.1)") } }
}
