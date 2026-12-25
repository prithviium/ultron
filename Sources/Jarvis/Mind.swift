import Foundation

/// What a friend keeps in mind: the last talks, and lasting things about you. Both stay on this Mac. The facts are a plain file,
/// ~/Jarvis/Memory.md, that you can read, change or delete.
@MainActor final class Mind {
  private let folder: URL?, log: URL?
  private(set) var turns: [Turn] = [], facts: [String] = []

  /// Without folders nothing is written: that is how the tests run.
  init(facts folder: URL? = nil, log: URL? = nil) {
    self.folder = folder; self.log = log
    if let log, let d = try? Data(contentsOf: log), let t = try? JSONDecoder().decode([Turn].self, from: d) { turns = t }
    read()
  }
  static func real() -> Mind { Mind(facts: .homeDirectory.appending(path: "Jarvis"), log: .applicationSupportDirectory.appending(path: "Jarvis/talk.json")) }
  private var file: URL? { folder?.appending(path: "Memory.md") }
  private func read() { if let file, let t = try? String(contentsOf: file, encoding: .utf8) { facts = t.split(separator: "\n").map(String.init).filter { $0.hasPrefix("- ") } } } // your own edits count

  func heard(_ t: Turn) { turns.append(t); turns = turns.suffix(300); keep() }
  private func keep() { if let log, let d = try? JSONEncoder().encode(turns) { save(d, log) } }
  /// Talk from the last half hour is what "it" and "he" can point at.
  func fresh(_ now: Date) -> [Turn] { turns.filter { now.timeIntervalSince($0.at) < 1800 }.suffix(12) }

  func learn(_ new: [String], on day: Date) {
    read(); let stamp = day.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
    for f in new {
      let words = Set(Notebook.keywords(f)); guard words.count > 1, !facts.contains(where: { words.isSubset(of: Notebook.keywords(Notebook.plain($0))) }) else { continue }
      // The same thing said again, or changed, replaces the old line.
      facts.removeAll { let old = Set(Notebook.keywords(Notebook.plain($0))); return old.isSubset(of: words) || Double(old.intersection(words).count) >= 0.75 * Double(max(old.count, words.count)) }
      facts.append("- \(stamp): \(f)")
    }
    write()
  }
  /// The talk it came from goes too, or he would just read it there again.
  func forget(_ lines: [String]) {
    read(); facts.removeAll(where: lines.contains); write()
    let gone = Set(lines.flatMap { Notebook.keywords(Notebook.plain($0)) }).subtracting(["user", "user's", "users"])
    turns.removeAll { !gone.isDisjoint(with: Notebook.keywords($0.you + " " + $0.jarvis)) }; keep()
  }
  func forgetAll() { facts = []; turns = []; write(); if let log { try? FileManager.default.removeItem(at: log) } }
  private func write() { if let file { save(Data(("# What Jarvis remembers about you\n\n" + facts.joined(separator: "\n") + "\n").utf8), file) } }
  private func save(_ d: Data, _ u: URL) {
    try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? d.write(to: u, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: u.path) // for your eyes only
  }

  /// What is worth having in mind for this sentence: what it touches first, then the newest.
  func about(_ said: String, keep: Int = 24) -> [String] {
    read(); let hit = Notebook.matching(said, in: facts).suffix(8)
    return hit + facts.suffix(keep).filter { !hit.contains($0) }.suffix(keep - hit.count)
  }
  /// Older talks that a question like "what did I tell you about the exam" is about.
  func talks(_ said: String, _ now: Date) -> [String] {
    let day = Date.FormatStyle.dateTime.weekday(.wide).day().month().locale(Locale(identifier: "en_GB")), cal = Calendar.current
    let yesterday = said.lowercased().contains(#/\b(yesterday|kal|last time|pichli baar)\b/#) ? turns.filter { cal.isDate($0.at, inSameDayAs: now.addingTimeInterval(-86400)) }.suffix(10) : []
    let hits = Set(Notebook.matching(said, in: turns.map(\.you)).suffix(6)), found = turns.filter { hits.contains($0.you) }.suffix(6)
    return (yesterday + found).map { "On \($0.at.formatted(day)) the user said: \($0.you.prefix(200))" }
  }
}

/// Is every number and every name in `line` also in `sources`? What a small model makes up fails here.
func grounded(_ line: String, in sources: String) -> Bool {
  let src = sources.lowercased().replacingOccurrences(of: ",", with: ""), folded = src.folding(options: .diacriticInsensitive, locale: nil)
  let numbers = line.matches(of: #/\d[\d,.]*/#).map { String($0.0).replacingOccurrences(of: ",", with: "").trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
  guard numbers.allSatisfy({ folded.contains($0) }) else { return false }
  let everyday = Set("i i'm he she it they the a an as in on at by his her its their you your yes no and but so for from of to is was this that these there today now currently around about over just since after before january february march april may june july august september october november december monday tuesday wednesday thursday friday saturday sunday user mac jarvis".split(separator: " ").map(String.init))
  let names = line.matches(of: #/\b[A-Z][\p{L}'’]+/#).map { String($0.0).lowercased().folding(options: .diacriticInsensitive, locale: nil).replacing(#/['’]s$/#, with: "") }.filter { !everyday.contains($0) }
  // The first word of a sentence has a capital letter too; one stranger is allowed there, not elsewhere.
  let starts = Set(line.matches(of: #/(?:^|[.!?]\s+)([A-Z][\p{L}'’]+)/#).map { String($0.1).lowercased() })
  return names.allSatisfy { folded.contains($0) || starts.contains($0) && !line.contains(#/^[A-Z]\p{L}+ [A-Z]/#) }
}
