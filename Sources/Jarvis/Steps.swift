import Foundation

/// Working inside an app: finding what you named, and going several steps towards a goal.
enum Steps {
  /// guess: nothing is called that; the model thinks this is it. Never pressed without asking.
  enum Match: Equatable { case one(Thing), many([Thing]), guess(Thing), none }
  private static func words(_ t: String) -> [String] { t.lowercased().folding(options: .diacriticInsensitive, locale: nil).split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init) }
  private static let signs = ["+": "add", "plus": "add", "-": "subtract", "minus": "subtract", "x": "multiply", "*": "multiply", "times": "multiply", "/": "divide", "=": "equals", "equal": "equals"]

  /// "the send button" -> the one thing called so. What you see wins over the menu bar; two equally good ones are asked about.
  static func find(_ said: String, in all: [Thing]) -> Match {
    let raw = said.lowercased().trimmingCharacters(in: .whitespaces), dull = Set("the a an on button link tab field box option menu icon wala wali pe par ko".split(separator: " ").map(String.init))
    var q = words(signs[raw] ?? raw); let short = q.filter { !dull.contains($0) }; if !short.isEmpty { q = short }
    guard !q.isEmpty else { return .none }
    let scored = all.filter { !$0.secret }.compactMap { t -> (Thing, Int)? in
      let w = words(t.label); guard !w.isEmpty else { return nil }
      let s = w == q ? 100 : w.starts(with: q) ? 70 : q.allSatisfy { a in w.contains { $0 == a } } ? 55 : q.allSatisfy({ a in a.count > 2 && w.contains { $0.hasPrefix(a) } }) ? 40 : q.joined().count > 4 && far(q.joined(), w.joined()) <= 1 ? 30 : 0
      return s == 0 ? nil : (t, s + (t.menu ? 0 : 8) + (t.kind == "row" ? -4 : 0))
    }
    guard let best = scored.map(\.1).max() else { return .none }
    let top = scored.filter { $0.1 == best }.map(\.0), names = Set(top.map { $0.label.lowercased() + ($0.menu ? $0.value : "") })
    return top.count == 1 || (names.count == 1 && top.allSatisfy { $0.menu || $0.kind == "row" }) ? .one(top[0]) : .many(top)
  }

  /// "New Note" and "New Quick Note" are cousins; "Delete" and "Search" are not.
  static func akin(_ said: String, _ label: String) -> Bool { let w = words(label).map { String($0.prefix(4)) }; return words(said).contains { $0.count > 3 && w.contains(String($0.prefix(4))) } }

  /// Things that cannot be taken back, or that reach other people or your money: he asks first, every time.
  static func isRisky(_ t: Thing, in app: String) -> Bool {
    t.label.contains(#/(?i)\b(?:send|submit|post|publish|share|reply|tweet|delete|remove|erase|trash|discard|clear (?:history|data|cache|chat|recents|all data)|empty|reset|uninstall|format|buy|pay|purchase|order|checkout|subscribe|book|transfer|donate|confirm|agree|accept|allow|approve|authorize|sign out|log ?out|turn off|disable|deactivate|unfollow|block|replace|overwrite|don['’]t save|quit|shut down|restart|install|call|bhejo|hatao)\b/#)
  }
  /// Return sends in a chat and runs in a terminal.
  static func returnIsRisky(in app: String) -> Bool { app.contains(#/(?i)whatsapp|messages|telegram|discord|slack|teams|mail|instagram|signal|terminal|iterm|warp|cmux|ghostty|claude|chatgpt|cursor|codex|messenger|gmail|inbox|outlook|linkedin|twitter| \/ x\b/#) }
  /// Apps he stays out of, whatever is allowed: your secrets and the Mac's own locks.
  static func isClosed(_ app: String) -> Bool { app.contains(#/(?i)keychain|passwords|1password|bitwarden|lastpass|dashlane|wallet|securityagent|universalaccess/#) }

  enum Move: Equatable { case click(String), type(String, into: String?), press(String), scroll(down: Bool) }
  /// Reads the plan, one move a line. Text to type must be your words; a line that makes no sense makes the plan worthless.
  static func plan(_ lines: String, goal: String) -> [Move]? {
    var out: [Move] = []
    for l in lines.split(separator: "\n").prefix(8) {
      let f = l.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: true).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " \"“”.-")) }
      guard f.count > 1, !f[1].isEmpty else { return nil }
      switch f[0].lowercased() {
      case "click": out.append(.click(f[1]))
      case "press": guard Keys.read(f[1]) != nil else { return nil }; out.append(.press(f[1]))
      case "scroll": out.append(.scroll(down: !f[1].lowercased().contains("up")))
      case "type": guard let r = goal.range(of: f[1], options: [.caseInsensitive, .diacriticInsensitive]) else { return nil }; out.append(.type(String(goal[r]), into: f.count > 2 ? f[2] : nil))
      default: return nil
      }
    }
    return out.isEmpty ? nil : out
  }
  /// When nothing is called exactly that: what the model may choose from, nearest first.
  static func choices(_ all: [Thing], for what: String) -> [Thing] {
    let want = Set(words(what).map { String($0.prefix(4)) }); func near(_ t: Thing) -> Bool { words(t.label).contains { want.contains(String($0.prefix(4))) } }
    let seen = all.filter { !$0.menu && !$0.secret && $0.kind != "row" && !$0.label.hasSuffix("window") }
    return Array((all.filter { !$0.secret && near($0) } + seen.filter { !near($0) }).prefix(35))
  }

  static let rules = """
    The user wants something done inside a Mac app. Write the moves, in order, one a line, as few as possible:
    click | the name of the button or menu entry, in English, as a Mac app would call it
    type | the text, copied exactly from the user's words
    press | a key: enter, tab, command n, command f, command t
    scroll | down
    Make something new only when they say new, create or bana. Otherwise just type: it goes where the cursor is. Leave out opening the app; that is done already.
    """
  static let examples = [
    Turn(you: "Notes: make a new note saying call the plumber", jarvis: "click | New Note\ntype | call the plumber"), Turn(you: "TextEdit: write water the plants", jarvis: "type | water the plants"), Turn(you: "Notes: ek naya note bana, doodh lana hai", jarvis: "click | New Note\ntype | doodh lana hai"),
    Turn(you: "Safari: open a new tab and go to github.com", jarvis: "press | command t\ntype | github.com\npress | enter"), Turn(you: "Finder: search for resume", jarvis: "press | command f\ntype | resume"), Turn(you: "Pages: make it bold and center it", jarvis: "click | Bold\nclick | Center"),
    Turn(you: "Music: search for Kesariya", jarvis: "click | Search\ntype | Kesariya\npress | enter"), Turn(you: "Reminders: add buy eggs", jarvis: "click | New Reminder\ntype | buy eggs"), Turn(you: "Mail: send it", jarvis: "click | Send")]
}
