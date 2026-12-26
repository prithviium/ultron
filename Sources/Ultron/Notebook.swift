import Foundation

/// What you asked him to remember: one line each in ~/Jarvis/Notes.md, a plain file you can open and edit. Your words are kept as you said them.
struct Notebook {
  let file: URL
  init(_ file: URL = FileManager.default.homeDirectoryForCurrentUser.appending(path: "Jarvis/Notes.md")) { self.file = file }

  /// Lines you added yourself count too, with or without a date.
  var notes: [String] { ((try? String(contentsOf: file, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init).filter { !$0.hasPrefix("#") && !$0.trimmingCharacters(in: .whitespaces).isEmpty } }

  func add(_ what: String, now: Date = Date()) throws {
    var all = (try? String(contentsOf: file, encoding: .utf8)) ?? "# Ultron's notes\n\n"
    if FileManager.default.fileExists(atPath: file.path), (try? String(contentsOf: file, encoding: .utf8)) == nil { throw CocoaError(.fileReadCorruptFile) } // unreadable is not empty: never write over it
    if !all.hasSuffix("\n") { all += "\n" }
    try save(all + "- \(now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())): \(what)\n")
  }
  func remove(_ line: String) throws {
    var lines = try String(contentsOf: file, encoding: .utf8).components(separatedBy: "\n")
    if let i = lines.lastIndex(of: line) { lines.remove(at: i); try save(lines.joined(separator: "\n")) }
  }
  private func save(_ all: String) throws {
    try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
    try Data(all.utf8).write(to: file, options: .atomic)
  }

  static func plain(_ line: String) -> String { line.replacing(#/^\s*[-*]\s*(\d{4}-\d\d-\d\d:\s*)?/#, with: "") }

  /// The notes that share the most words with what was said. "rent wala note" finds "rent 18000 hai".
  static func matching(_ said: String, in lines: [String]) -> [String] {
    let want = Set(keywords(said)), scored = lines.map { l in (l, keywords(plain(l)).filter { w in want.contains { $0 == w || (w.count > 4 && $0.count > 4 && $0.prefix(5) == w.prefix(5)) } }.count) }
    let best = scored.map(\.1).max() ?? 0
    return best == 0 ? [] : scored.filter { $0.1 == best }.map(\.0)
  }
  static func keywords(_ t: String) -> [String] { roman(t).lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init).filter { $0.count > 1 && !dull.contains($0) } }
  private static let dull = Set("the an is was are my your of to in on at for and or it that this what when where which how did do does tell told say said about note notes reminder reminders delete remove cancel mark done finish finished erase forget please jarvis me you i've have had been from with mera meri mere tera teri ka ki ke ko se mein me par pe hai hain tha thi the ho gaya gayi hoon main maine tune kya kab kahan kaun kitna kitni wala wali woh yeh batao bata bola bol tha hata hatao hata mita mitao do de dena diya kar karo karna yaad likh likha nikaal baare bare aur bhi toh".split(separator: " ").map(String.init))
}

/// "note down that the rent is 18000" -> "the rent is 18000". Cuts only the asking, at the start or the end; the rest is yours, untouched.
func strip(_ text: String, _ kind: String) -> String {
  let ends: [String: ([String], [String])] = [
    "note": (["(?:please\\s+)?(?:note(?: down)?|write down|remember|save|make a note|take a note|jot down|keep in mind|don'?t forget)(?:\\s+(?:that|this|ki|about|of))?", "(?:yeh |ye |yah )?(?:yaad rakh(?:na|o|iyo|lena| le| lo)?|note kar(?:o|na| lo| le| lena)?|likh(?:o|na| lo| le| lena)?)(?:\\s+ki)?"],
             ["(?:yeh |ye )?(?:yaad rakh(?:na|o|iyo|lena| le| lo)?|note kar(?:o|na| lo| le| lena)?|likh(?:o|na| lo| le| lena)?)"]),
    "remind": (["(?:please\\s+)?(?:remind me|set a reminder|set reminder|add a reminder|reminder)(?:\\s+(?:to|that|about|for|ki))?", "mujhe(?:\\s+yaad dila\\w*(?:\\s+(?:dena|do|de))?)?(?:\\s+ki)?", "yaad dila\\w*(?:\\s+(?:dena|do|de))?(?:\\s+ki)?", "(?:please\\s+)?(?:add|put|schedule|create)(?:\\s+an?)?(?:\\s+(?:event|appointment)(?:\\s+(?:for|called))?)?", "calendar (?:mein|me|main|par|pe)", "to", "ki", "ko", "that", "for"],
               ["(?:ki|ka|ke liye)?\\s*yaad (?:dila|kara)\\w*(?:\\s+(?:dena|do|de))?", "(?:to|in|on|into)\\s+(?:my\\s+|the\\s+)?calendar", "(?:ko\\s+)?calendar (?:mein|me|main|par|pe)(?:\\s+(?:daal\\w*|add|rakh\\w*|likh\\w*|kar\\w*))*(?:\\s+(?:do|de|dena))?", "ke liye", "ki", "ka", "ko", "for", "to", "on", "at"]),
  ]
  var s = text.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
  guard let (starts, tails) = ends[kind] else { return s }
  var before = ""
  while s != before {
    before = s
    for p in starts { s = s.replacingOccurrences(of: "^(?i)(?:\(p))(?=\\s|$)", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",.:"))) }
    for p in tails { s = s.replacingOccurrences(of: "(?i)(?<=\\s|^)(?:\(p))$", with: "", options: .regularExpression).trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",.:"))) }
  }
  return s
}
