import Foundation

/// The only things that leave this Mac: the name of a city, a news topic, or the question you asked to look up.
enum Web {
  static func link(_ base: String, _ q: [String: String]) -> URL { var c = URLComponents(string: base)!; c.queryItems = q.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }; c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B"); return c.url! }
  static func search(_ q: String) -> URL { link("https://www.google.com/search", ["q": q]) }
  static func youTube(_ q: String) -> URL { link("https://www.youtube.com/results", ["search_query": q]) }
  static func news(_ topic: String?) -> URL { topic.map { link("https://news.google.com/rss/search", ["q": $0, "hl": "en-IN", "gl": "IN", "ceid": "IN:en"]) } ?? link("https://news.google.com/rss", ["hl": "en-IN", "gl": "IN", "ceid": "IN:en"]) }
  static func place(_ name: String) -> URL { link("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "1"]) }
  static func forecast(_ p: Place) -> URL { link("https://api.open-meteo.com/v1/forecast", ["latitude": "\(p.latitude)", "longitude": "\(p.longitude)", "timezone": "auto", "forecast_days": "2", "current": "temperature_2m,weather_code", "daily": "temperature_2m_max,temperature_2m_min,precipitation_probability_max,weather_code"]) }
  static func facts(_ q: String) -> URL { link("https://en.wikipedia.org/w/api.php", ["action": "query", "format": "json", "generator": "search", "gsrsearch": q, "gsrlimit": "3", "prop": "extracts", "exintro": "1", "explaintext": "1", "exlimit": "3"]) }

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

  /// "who is the prime minister of Japan" -> "prime minister japan": both sources match words, not questions.
  static func topic(_ question: String) -> String { let w = Notebook.keywords(question).filter { !["who", "whom", "whose", "whats", "who's", "now", "right", "currently", "aaj", "kal", "abhi", "kis", "konsa", "kaunsa", "mujhe", "please", "know"].contains($0) }; return w.isEmpty ? question : w.joined(separator: " ") }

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

  static func extracts(_ json: Data) -> [String] {
    struct R: Decodable { struct Q: Decodable { struct P: Decodable { let title: String, index: Int?, extract: String? }; let pages: [String: P] }; let query: Q? }
    let pages = (try? JSONDecoder().decode(R.self, from: json))?.query?.pages.values.sorted { ($0.index ?? 9) < ($1.index ?? 9) } ?? []
    return pages.compactMap { p in
      guard let e = p.extract?.replacingOccurrences(of: "\n", with: " "), !e.isEmpty else { return nil }
      let now = e.components(separatedBy: ". ").filter { $0.contains(#/\b(incumbent|current|currently|as of)\b/#) }.prefix(2).joined(separator: ". ") // who holds a post today is often said far down
      return "\(p.title): \(now.isEmpty ? "" : now.prefix(400) + ". ")\(e.prefix(600))"
    }
  }
  static func firstVideo(_ html: Data) -> URL? { String(decoding: html, as: UTF8.self).firstMatch(of: #/"videoRenderer":\{"videoId":"([\w-]{11})"/#).flatMap { URL(string: "https://www.youtube.com/watch?v=\($0.1)") } }
}
