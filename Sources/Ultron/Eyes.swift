import AppKit
import ApplicationServices

/// One thing on the screen that can be used: a button, a field, a menu entry.
struct Thing: Sendable, Equatable { let id: Int, kind: String, label: String, value: String, menu: Bool; var secret = false }

/// The app in front, as its own accessibility names describe it, never as pixels. The brain only sees this, so it can be tested without a screen.
@MainActor protocol Eyes: AnyObject {
  func front() -> String
  func page() -> String // the title of the window: WhatsApp can also be a page in Safari
  func things() async throws -> [Thing]
  func click(_ t: Thing) async throws
  func type(_ text: String, into: Thing?) async throws
  func press(_ keys: String) async throws
  func scroll(down: Bool) async throws
  /// "the address bar", "the second video": places a name alone does not find.
  func spot(_ what: String) async -> Thing?
  func point(_ t: Thing)
}
extension Eyes { func spot(_ what: String) async -> Thing? { nil }; func point(_ t: Thing) {} }

@MainActor final class MacEyes: Eyes {
  var letGo: @MainActor () -> Void = {}
  /// For Wukong: where on the screen something happens now.
  var pointed: @MainActor (Sight.Spot, Double) -> Void = { _, _ in }
  func point(_ t: Thing) { if !t.menu, let e = seen[t.id] { pointed(.init(name: t.label, element: e), 8) } }
  func spot(_ what: String) async -> Thing? {
    guard let pid = app?.processIdentifier, Sight.isBrowser(app) else { return nil }
    func keep(_ e: AXUIElement, _ kind: String, _ name: String) -> Thing { let t = Thing(id: 100_000 + seen.count, kind: kind, label: String(name.prefix(80)), value: "", menu: false); seen[t.id] = e; return t }
    if what.contains(#/(?i)\b(?:address|url|link) ?(?:bar|field)?$|\b(?:address|url) bar\b/#), !what.contains(#/(?i)first|second|third|pehl|d(?:oo|u)sr|teesr/#) { return await Task.detached { Sight.address(pid)?.element }.value.map { keep($0, "field", "address bar") } }
    guard what.contains(Order.listed) else { return nil }
    let all = await Task.detached { Sight.results(pid, for: nil) }.value
    return Brain.ordinal(what, all.count).map { keep(all[$0].spot, "link", all[$0].title) }
  }
  private var seen: [Int: AXUIElement] = [:], last: [Thing] = []
  private var app: NSRunningApplication? { NSWorkspace.shared.frontmostApplication }
  func page() -> String {
    guard let app else { return "" }; let root = AXUIElementCreateApplication(app.processIdentifier); var w: CFTypeRef?, t: CFTypeRef?
    guard AXUIElementCopyAttributeValue(root, "AXFocusedWindow" as CFString, &w) == .success, let w else { return "" }
    AXUIElementCopyAttributeValue(w as! AXUIElement, "AXTitle" as CFString, &t); return t as? String ?? ""
  }
  func front() -> String { app?.bundleURL?.deletingPathExtension().lastPathComponent ?? app?.localizedName ?? "" }

  private nonisolated static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
  private nonisolated static func text(_ e: AXUIElement, _ a: String) -> String { ((attr(e, a) as? String) ?? "").replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces) }
  private nonisolated static func frame(_ e: AXUIElement) -> CGRect? {
    var p = CGPoint.zero, z = CGSize.zero
    guard let a = attr(e, "AXPosition"), let b = attr(e, "AXSize"), AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &z) else { return nil }
    return CGRect(origin: p, size: z)
  }
  private struct Found: @unchecked Sendable { var things: [Thing] = [], els: [AXUIElement] = [], allowed = true }
  private nonisolated static let kinds = ["AXButton": "button", "AXMenuButton": "button", "AXPopUpButton": "menu", "AXCheckBox": "checkbox", "AXRadioButton": "option", "AXTextField": "field", "AXTextArea": "field", "AXSearchField": "field", "AXComboBox": "field", "AXLink": "link", "AXTab": "tab", "AXRow": "row", "AXCell": "row", "AXSlider": "slider", "AXDisclosureTriangle": "button", "AXMenuItem": "menu entry", "AXSwitch": "checkbox"]

  func things() async throws -> [Thing] {
    guard AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) else { throw Self.closed("") }
    let end = Date().addingTimeInterval(3); var f = Found()
    repeat { // an app that has just opened needs a moment
      guard let pid = app?.processIdentifier else { throw Self.closed("") }
      f = await Task.detached { Self.look(pid) }.value
      if f.things.contains(where: { !$0.menu }) { break }
      try await Task.sleep(for: .milliseconds(200))
    } while Date() < end
    if !f.allowed { throw Self.closed(front()) } // still so after three seconds: not just an app that is starting
    seen = Dictionary(uniqueKeysWithValues: zip(f.things.map(\.id), f.els)); last = f.things; return f.things
  }
  static func closed(_ app: String) -> Cannot { Cannot(en: "I'm not allowed in \(app.isEmpty ? "other apps" : app). System Settings, Privacy & Security, Accessibility, click Ultron, then Choose Apps, and add \(app.isEmpty ? "the ones you want" : "it").", hi: "मुझे \(app.isEmpty ? "दूसरे apps" : app) में permission नहीं है। System Settings, Privacy & Security, Accessibility, Ultron पर click कर, फिर Choose Apps में \(app.isEmpty ? "जो चाहिए" : "इसे") add कर दे।") }

  private nonisolated static func look(_ pid: pid_t) -> Found {
    let root = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(root, 1)
    var f = Found(), role: CFTypeRef?; let e = AXUIElementCopyAttributeValue(root, "AXRole" as CFString, &role)
    if e == .apiDisabled || e == .cannotComplete || e == .notImplemented { f.allowed = false; return f }
    AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, true as CFTypeRef) // web-made apps show their insides only when asked
    let stop = Date().addingTimeInterval(1.6)
    func words(_ e: AXUIElement, _ deep: Int) -> String { // a row or an unnamed button is known by the text inside it
      guard deep < 5 else { return "" }; var out = ""
      for k in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { let t = text(k, "AXValue").isEmpty ? text(k, "AXTitle") + text(k, "AXDescription") : text(k, "AXValue"); out += " " + (t.isEmpty ? words(k, deep + 1) : t); if out.count > 80 { break } }
      return out.trimmingCharacters(in: .whitespaces)
    }
    func add(_ e: AXUIElement, _ kind: String, _ label: String, _ value: String, menu: Bool, secret: Bool = false) { f.things.append(Thing(id: f.things.count + 1, kind: kind, label: String(label.prefix(80)), value: String(value.prefix(120)), menu: menu, secret: secret)); f.els.append(e) }
    func walk(_ e: AXUIElement, _ depth: Int, _ inside: CGRect) {
      guard depth < 45, f.things.count < 350, Date() < stop else { return }
      let r = text(e, "AXRole"), sub = text(e, "AXSubrole")
      if let kind = kinds[r], attr(e, "AXEnabled") as? Bool != false, let box = frame(e), box.width > 3, box.height > 3, box.intersects(inside) {
        let field = kind == "field", secret = sub == "AXSecureTextField"
        var label = [text(e, "AXTitle"), text(e, "AXDescription"), text(e, "AXPlaceholderValue"), text(e, "AXHelp")].first { !$0.isEmpty } ?? ""
        if label.isEmpty, let t = attr(e, "AXTitleUIElement") { label = text(t as! AXUIElement, "AXValue") }
        if label.isEmpty, !field { label = words(e, 0) }
        if label.isEmpty, ["AXCloseButton": "close window", "AXMinimizeButton": "minimize window", "AXFullScreenButton": "full screen", "AXZoomButton": "zoom window"][sub] != nil { label = ["AXCloseButton": "close window", "AXMinimizeButton": "minimize window", "AXFullScreenButton": "full screen", "AXZoomButton": "zoom window"][sub]! }
        if !label.isEmpty || field { add(e, kind, label.isEmpty ? "text" : label, secret ? "" : field ? text(e, "AXValue") : (attr(e, "AXValue") as? Int).map { kind == "checkbox" ? ($0 == 1 ? "on" : "off") : "" } ?? "", menu: false, secret: secret) }
        if r == "AXRow" || r == "AXCell" || kind == "button" || kind == "link" { return }
      }
      for k in (attr(e, "AXVisibleChildren") as? [AXUIElement]) ?? (attr(e, "AXChildren") as? [AXUIElement]) ?? [] { walk(k, depth + 1, inside) }
    }
    if let win = attr(root, "AXFocusedWindow") ?? attr(root, "AXMainWindow") ?? (attr(root, "AXWindows") as? [AXUIElement])?.first {
      let w = win as! AXUIElement; walk(w, 0, frame(w) ?? .infinite)
    }
    // The menu bar: everything an app can do has a name there.
    func menu(_ e: AXUIElement, _ path: String, _ depth: Int) {
      guard depth < 6, f.things.count < 700, Date() < stop.addingTimeInterval(1) else { return }
      for k in (attr(e, "AXChildren") as? [AXUIElement]) ?? [] {
        let t = text(k, "AXTitle"), r = text(k, "AXRole"), inner = (attr(k, "AXChildren") as? [AXUIElement]) ?? []
        if r == "AXMenuBarItem" { if t != "Apple" { menu(k, t, depth + 1) } } else if r == "AXMenu" { menu(k, path, depth + 1) }
        else if r == "AXMenuItem", !t.isEmpty { if inner.isEmpty { if attr(k, "AXEnabled") as? Bool != false { add(k, "menu entry", t, path, menu: true) } } else { menu(k, path + " > " + t, depth + 1) } }
      }
    }
    if let bar = attr(root, "AXMenuBar") { menu(bar as! AXUIElement, "", 0) }
    return f
  }

  func click(_ t: Thing) async throws {
    guard let e = seen[t.id] else { throw Cannot(en: "That's gone from the screen.", hi: "वो अब screen पर नहीं है।") }
    if !t.menu { pointed(.init(name: t.label, element: e), 2.5) }; letGo()
    var acts: CFArray?; AXUIElementCopyActionNames(e, &acts); let can = (acts as? [String]) ?? []
    for a in ["AXPress", "AXPick", "AXConfirm"] where can.contains(a) { let r = AXUIElementPerformAction(e, a as CFString); if r == .success || r == .cannotComplete { try await Task.sleep(for: .milliseconds(350)); return } } // cannotComplete: it opened something and is still busy with it
    if t.kind == "field", AXUIElementSetAttributeValue(e, "AXFocused" as CFString, true as CFTypeRef) == .success { return }
    if t.kind == "row", AXUIElementSetAttributeValue(e, "AXSelected" as CFString, true as CFTypeRef) == .success { try await Task.sleep(for: .milliseconds(300)); return }
    guard let b = Self.frame(e), let pid = app?.processIdentifier else { throw Cannot(en: "I couldn't press that.", hi: "वो दबा नहीं पाया।") }
    for k in [CGEventType.leftMouseDown, .leftMouseUp] { CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: CGPoint(x: b.midX, y: b.midY), mouseButton: .left)?.postToPid(pid); usleep(25_000) }
    try await Task.sleep(for: .milliseconds(350))
  }

  /// Types where the cursor is, or in the field given, and looks whether it arrived.
  func type(_ text: String, into t: Thing?) async throws {
    guard let pid = app?.processIdentifier else { return }
    if let t, let e = seen[t.id] { pointed(.init(name: t.label, element: e), 4) }; letGo(); try await Task.sleep(for: .milliseconds(120))
    let root = AXUIElementCreateApplication(pid)
    if let t, let e = seen[t.id] { AXUIElementSetAttributeValue(e, "AXFocused" as CFString, true as CFTypeRef); try await Task.sleep(for: .milliseconds(150)) }
    // No cursor anywhere: the biggest field is where one writes.
    if t == nil, !(Self.attr(root, "AXFocusedUIElement").map { ["AXTextArea", "AXTextField", "AXSearchField", "AXComboBox", "AXWebArea"].contains(Self.text($0 as! AXUIElement, "AXRole")) } ?? false),
      let big = last.filter({ $0.kind == "field" && !$0.secret }).compactMap({ seen[$0.id] }).max(by: { let a = Self.frame($0) ?? .zero, b = Self.frame($1) ?? .zero; return a.width * a.height < b.width * b.height }) { AXUIElementSetAttributeValue(big, "AXFocused" as CFString, true as CFTypeRef); try await Task.sleep(for: .milliseconds(200)) }
    guard let at = Self.attr(root, "AXFocusedUIElement") else { throw Self.text(root, "AXRole").isEmpty ? Self.closed(front()) : Cannot(en: "Nothing here is waiting for text. Click where it should go first.", hi: "यहाँ लिखने की कोई जगह चुनी नहीं है। पहले जगह पर click कर।") }
    let e = at as! AXUIElement
    if Self.text(e, "AXSubrole") == "AXSecureTextField" { throw Cannot(en: "That's a password field. I never type there.", hi: "यह password की जगह है। वहाँ मैं कभी नहीं लिखता।") }
    let had = Self.text(e, "AXValue"); var text = text, r = CFRange()
    // Two things said one after the other are two things, not "plumbermilk".
    if Self.text(e, "AXRole") == "AXTextArea", let whole = Self.attr(e, "AXValue") as? String, let v = Self.attr(e, "AXSelectedTextRange"), AXValueGetValue(v as! AXValue, .cfRange, &r), r.location > 0, r.location <= whole.utf16.count, let c = UnicodeScalar((whole as NSString).character(at: r.location - 1)), !CharacterSet.whitespacesAndNewlines.contains(c) { text = " " + text }
    let plain = text.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
    // Put in as a whole where the app allows it: typed key by key, autocorrect makes "dodo" out of "doodh".
    if AXUIElementSetAttributeValue(e, "AXSelectedText" as CFString, text as CFTypeRef) == .success { try await Task.sleep(for: .milliseconds(200)); if Self.text(e, "AXValue") != had { return } }
    Keys.type(text, to: pid); try await Task.sleep(for: .milliseconds(250 + text.count * 3))
    let now = Self.text(e, "AXValue")
    if Self.attr(e, "AXValue") is String, now == had, !now.contains(plain) { throw Cannot(en: "I typed, but nothing arrived there.", hi: "लिखा तो सही, पर वहाँ कुछ आया नहीं।") }
  }
  func press(_ keys: String) async throws {
    guard let pid = app?.processIdentifier, let (code, flags) = Keys.read(keys) else { throw Cannot(en: "I don't know that key.", hi: "वो key मुझे नहीं पता।") }
    letGo(); try await Task.sleep(for: .milliseconds(100)); Keys.press(code, flags, to: pid); try await Task.sleep(for: .milliseconds(300))
  }
  func scroll(down: Bool) async throws { try await press(down ? "page down" : "page up") }
}

/// Keys go to one app only, never to the Mac at large.
enum Keys {
  static func type(_ s: String, to pid: pid_t) {
    var part: [UniChar] = []
    func flush() { guard !part.isEmpty else { return }; for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!; e.flags = []; e.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part); e.postToPid(pid) }; part = []; usleep(15_000) }
    for c in s { if c == "\n" { flush(); press(36, [], to: pid); continue }; if part.count + c.utf16.count > 16 { flush() }; part += Array(c.utf16) }
    flush()
  }
  static func press(_ code: CGKeyCode, _ flags: CGEventFlags, to pid: pid_t) { for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!; e.flags = flags; e.postToPid(pid); usleep(12_000) } }
  private static let codes: [String: CGKeyCode] = ["enter": 36, "return": 36, "tab": 48, "space": 49, "escape": 53, "esc": 53, "delete": 51, "backspace": 51, "left": 123, "right": 124, "down": 125, "up": 126, "page down": 121, "page up": 116, "home": 115, "end": 119,
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11, "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "i": 34, "p": 35, "l": 37, "j": 38, "k": 40, "n": 45, "m": 46]
  static func isReturn(_ t: String) -> Bool { read(t)?.0 == 36 }
  /// "command shift S", "cmd+c", "enter"
  static func read(_ t: String) -> (CGKeyCode, CGEventFlags)? {
    var w = t.lowercased().replacingOccurrences(of: "+", with: " ").split(separator: " ").map(String.init).filter { !["the", "key", "button", "and", "arrow"].contains($0) }, flags: CGEventFlags = []
    for (names, f) in [(["command", "cmd"], CGEventFlags.maskCommand), (["shift"], .maskShift), (["option", "alt"], .maskAlternate), (["control", "ctrl"], .maskControl)] { if w.contains(where: names.contains) { flags.insert(f); w.removeAll(where: names.contains) } }
    guard let c = codes[w.joined(separator: " ")], !flags.isEmpty || w[0].count > 1 else { return nil }
    return (c, flags)
  }
}
