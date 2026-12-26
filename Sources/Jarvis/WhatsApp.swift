import AppKit
import ApplicationServices

/// The WhatsApp app, driven by the names it gives its own buttons (accessibility), never by guessing at pixels.
/// Reading works while it is in the background and opens no chat, so nobody gets blue ticks. Sending brings it forward for a moment,
/// because it ignores text that did not come from a keyboard.
@MainActor enum WhatsApp {
  nonisolated static let id = "net.whatsapp.WhatsApp"
  struct Row: @unchecked Sendable { let name: String, value: String, el: AXUIElement }

  private nonisolated static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
  private nonisolated static func kids(_ e: AXUIElement) -> [AXUIElement] { attr(e, "AXChildren") as? [AXUIElement] ?? [] }
  /// Without the invisible direction marks WhatsApp puts around names.
  private nonisolated static func text(_ e: AXUIElement, _ a: String) -> String { String(String.UnicodeScalarView((attr(e, a) as? String ?? "").unicodeScalars.filter { !(0x200E...0x200F).contains($0.value) && !(0x202A...0x202E).contains($0.value) && !(0x2066...0x2069).contains($0.value) })) }

  /// The copy that is running (there can be two installed), else the one used last.
  private nonisolated static var running: NSRunningApplication? { NSWorkspace.shared.runningApplications.filter { $0.bundleIdentifier == id }.max { ($0.isActive ? 1 : 0) < ($1.isActive ? 1 : 0) } }
  private nonisolated static func installed() -> URL? {
    func used(_ u: URL) -> Date { MDItemCreateWithURL(nil, u as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) as? Date } ?? .distantPast }
    return NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id).max { used($0) < used($1) }
  }

  /// Everything needed from one walk through the window. Stage Manager hides the window from AXWindows; AXMainWindow still has it.
  struct Look: @unchecked Sendable { fileprivate var ids: [String: AXUIElement] = [:], rows: [Row] = [], results: [Row] = [], bubbles: [AXUIElement] = []
    var title: String { ids["NavigationBar_HeaderViewButton"].map { WhatsApp.text($0, "AXDescription") } ?? "" }
    var draft: String { ids["ChatBar_ComposerTextView"].map { WhatsApp.text($0, "AXValue") } ?? "" }
    var send: AXUIElement? { ids.first { $0.key.contains("SendButton") }?.value }
  }
  private nonisolated static func look() throws -> Look {
    guard AXIsProcessTrusted() else { throw PostTrouble.noAccess }
    guard let app = running else { throw PostTrouble.noApp }
    let root = AXUIElementCreateApplication(app.processIdentifier); AXUIElementSetMessagingTimeout(root, 2)
    guard let win = (attr(root, "AXWindows") as? [AXUIElement])?.first ?? attr(root, "AXMainWindow").map({ $0 as! AXUIElement }) else { throw PostTrouble.noApp }
    var l = Look()
    func walk(_ e: AXUIElement, _ depth: Int, _ list: Bool) {
      let i = attr(e, "AXIdentifier") as? String ?? ""
      if !i.isEmpty, l.ids[i] == nil { l.ids[i] = e }
      if i == "ChatMessagesTableView" { l.bubbles = kids(e); return }
      if i == "ChatListSearchView_ChatResult" { l.results.append(Row(name: text(e, "AXDescription"), value: text(e, "AXValue"), el: e)) }
      else if list, i.isEmpty { let n = text(e, "AXDescription"), v = text(e, "AXValue"); if !n.isEmpty, !v.isEmpty { l.rows.append(Row(name: n, value: v, el: e)) } }
      if depth < 24 { for k in kids(e) { walk(k, depth + 1, list || i == "ChatListView_TableView") } }
    }
    walk(win, 0, false)
    return l
  }
  /// Shows macOS's own question the first time.
  static func allowed() -> Bool { AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary) }
  nonisolated static func rows() throws -> [Row] { try look().rows }
  /// The same, but when WhatsApp is closed or its window is, it is opened quietly first, behind what you are doing.
  static func rowsNow() async throws -> [Row] {
    if let r = try? rows(), !r.isEmpty { return r }
    guard let url = running?.bundleURL ?? installed() else { throw PostTrouble.noApp }
    let how = NSWorkspace.OpenConfiguration(); how.activates = false
    _ = try? await NSWorkspace.shared.openApplication(at: url, configuration: how)
    return try await wait(8) { !$0.rows.isEmpty }.rows
  }

  /// Brings WhatsApp forward and opens exactly this chat, or throws.
  @discardableResult static func goTo(_ person: Person) async throws -> Look {
    let name = person.name
    guard allowed() else { throw PostTrouble.noAccess }
    guard let url = running?.bundleURL ?? installed() else { throw PostTrouble.noApp }
    let how = NSWorkspace.OpenConfiguration(); how.activates = true
    _ = try await NSWorkspace.shared.openApplication(at: url, configuration: how)
    var now = try await wait(6) { inFront && !$0.title.isEmpty || !$0.rows.isEmpty && inFront }
    // The open chat may be the other one of two with this name: it is right when its last message is the one in the list.
    func same(_ l: Look, _ last: Latest) -> Bool { l.bubbles.suffix(3).contains { let b = text($0, "AXDescription"); return b.ranges(of: last.time).contains { $0.lowerBound == b.startIndex || !b[b.index(before: $0.lowerBound)].isNumber } || (last.text.count > 3 && b.contains(last.text.prefix(25))) } }
    let listed = now.rows.filter { $0.name == name }, was = now.title == name
    if !was || person.mark != nil || listed.count != 1 || !(Latest(name: name, row: listed[0].value).map { same(now, $0) } ?? false) {
      let mine = now.rows.filter { $0.name == name && (person.mark == nil || Latest(name: name, row: $0.value)?.time == person.mark) }
      if mine.count > 1 || (person.mark != nil && mine.isEmpty) { throw PostTrouble.twins(name) }
      let last = mine.first.flatMap { Latest(name: name, row: $0.value) }
      if let r = mine.first { AXUIElementPerformAction(r.el, "AXScrollToVisible" as CFString); try await pause(300); AXUIElementPerformAction(r.el, "AXPress" as CFString) }
      else {
        try key(3, .maskCommand); try await pause(250); try key(0, .maskCommand); try await pause(100); try type(name) // Cmd+F, select all, the name
        guard let found = try? await wait(4, { $0.results.contains { $0.name == name } }), let r = found.results.first(where: { $0.name == name }) else { try? await closeSearch(); throw PostTrouble.notFound(name) }
        if found.results.filter({ $0.name == name }).count > 1 { try? await closeSearch(); throw PostTrouble.twins(name) }
        AXUIElementPerformAction(r.el, "AXPress" as CFString); _ = try? await wait(3) { $0.title == name }
        if let x = try look().ids["TokenizedSearchBar_DeleteButton"] { AXUIElementPerformAction(x, "AXPress" as CFString); try await pause(300) } // no Escape here: it would close the chat again
      }
      // Two chats with one name have one title too: there, the last message must also be the one in the list.
      func right(_ l: Look) -> Bool {
        guard l.title == name else { return false }; guard person.mark != nil, let last else { return true }
        return same(l, last)
      }
      if was { try await pause(500) } // the title was right before the press too
      guard let opened = try? await wait(3, right) else { throw PostTrouble.wrongChat }
      now = opened
    }
    return now
  }

  /// Only ever called after your yes. Every step is checked, and nothing is pressed unless the right chat holds exactly this text.
  static func send(_ message: String, to person: Person, stopped: @MainActor () -> Bool) async throws {
    let name = person.name, before = NSWorkspace.shared.frontmostApplication, mouse = CGEvent(source: nil)?.location
    defer { if let mouse { CGWarpMouseCursorPosition(mouse) }; if before?.bundleIdentifier != id { before?.activate() } }
    let now = try await goTo(person)
    if !now.draft.isEmpty, now.draft != message { throw PostTrouble.draft(name) } // something you were writing: never written over
    guard let box = now.ids["ChatBar_ComposerTextView"] else { throw PostTrouble.wrongChat }
    if await stopped() { throw PostTrouble.stopped }
    try await focus(box); if now.draft.isEmpty { try type(message) }
    guard let ready = try? await wait(3, { $0.draft == message && $0.send != nil && $0.title == name }), ready.send != nil, inFront else {
      let l = try? look()
      if let l = try? look(), l.title == name, !l.draft.isEmpty, message.hasPrefix(l.draft) { AXUIElementSetAttributeValue(box, "AXValue" as CFString, "" as CFString) } // take back only his own half-typed text
      throw PostTrouble.notSent("the text did not land in the box: \(l?.draft.count ?? -1) of \(message.count) letters, same: \(l?.draft == message), send button: \(l?.send != nil), right chat: \(l?.title == name), in front: \(inFront), box has keyboard: \(attr(box, "AXFocused") as? Bool == true)")
    }
    // The button ignores a press while it is still sliding in. Pressed again only while the words are still in the box, so never sent twice.
    var said: [Int32] = []
    for _ in 0..<4 {
      try await pause(350)
      if said.isEmpty, await stopped() { // the last moment to change your mind; his own words are taken back
        if now.draft.isEmpty, let l = try? look(), l.title == name, l.draft == message { AXUIElementSetAttributeValue(box, "AXValue" as CFString, "" as CFString) }
        throw PostTrouble.stopped
      }
      guard let l = try? look(), l.title == name, l.draft == message, let button = l.send else { break }
      said.append(AXUIElementPerformAction(button, "AXPress" as CFString).rawValue)
      if (try? await wait(1.2, { $0.draft.isEmpty })) != nil { break }
    }
    guard (try? await wait(4, { l in l.draft.isEmpty && l.bubbles.suffix(2).contains { text($0, "AXDescription").contains(message.prefix(40)) } })) != nil else { throw PostTrouble.notSent("not seen in the chat, presses: \(said)") }
  }

  private static var inFront: Bool { NSWorkspace.shared.frontmostApplication?.bundleIdentifier == id }
  private static func pause(_ ms: Int) async throws { try await Task.sleep(for: .milliseconds(ms)) }
  private static func wait(_ seconds: Double, _ ok: (Look) -> Bool) async throws -> Look {
    let end = Date().addingTimeInterval(seconds); var last: Error = PostTrouble.wrongChat
    repeat { do { let l = try look(); if ok(l) { return l } } catch { last = error }; try await pause(120) } while Date() < end
    throw last
  }
  private static func closeSearch() async throws {
    if let x = try look().ids["TokenizedSearchBar_DeleteButton"] { AXUIElementPerformAction(x, "AXPress" as CFString) }
    try key(53); try await pause(200)
  }
  /// Keys and clicks go to whatever is in front, so each one first makes sure that is WhatsApp.
  /// Straight to WhatsApp, never to the Mac at large: he may be allowed to control only this one app, and that is enough.
  private static func post(_ e: CGEvent) throws { guard let app = running else { throw PostTrouble.noApp }; e.postToPid(app.processIdentifier) }
  private static func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) throws {
    guard inFront else { throw PostTrouble.wrongChat }
    for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: down)!; e.flags = flags; try post(e) }
  }
  private static func type(_ s: String) throws {
    var part: [UniChar] = []
    func flush() throws {
      guard !part.isEmpty else { return }; guard inFront else { throw PostTrouble.wrongChat }
      for down in [true, false] { let e = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: down)!; e.flags = []; e.keyboardSetUnicodeString(stringLength: part.count, unicodeString: part); try post(e) }
      part = []; usleep(15_000)
    }
    for c in s { if part.count + c.utf16.count > 16 { try flush() }; part += Array(c.utf16) } // never splits an emoji
    try flush()
  }
  private nonisolated static func frame(_ e: AXUIElement) -> CGRect? {
    var p = CGPoint.zero, z = CGSize.zero
    guard let a = attr(e, "AXPosition"), let b = attr(e, "AXSize"), AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &z) else { return nil }
    return CGRect(origin: p, size: z)
  }
  /// Puts the keyboard into the message box. Stage Manager slides the window in first, so wait until the box stands still, and
  /// type nothing before the keyboard is really there.
  private static func focus(_ box: AXUIElement) async throws {
    for _ in 0..<4 {
      var last: CGRect?, calm = 0
      for _ in 0..<25 where calm < 2 { let f = frame(box); calm = f != nil && f == last ? calm + 1 : 0; last = f; try await pause(80) }
      guard inFront, let f = last, f.width > 20 else { throw PostTrouble.wrongChat }
      let at = CGPoint(x: f.minX + min(f.width / 2, 120), y: f.midY)
      for k in [CGEventType.leftMouseDown, .leftMouseUp] { try post(CGEvent(mouseEventSource: nil, mouseType: k, mouseCursorPosition: at, mouseButton: .left)!); usleep(25_000) }
      try await pause(200)
      if let app = running, let e = attr(AXUIElementCreateApplication(app.processIdentifier), "AXFocusedUIElement"), attr(e as! AXUIElement, "AXIdentifier") as? String == "ChatBar_ComposerTextView" { return }
      if attr(box, "AXFocused") as? Bool == true { return }
    }
    throw PostTrouble.notSent("the message box did not take the keyboard")
  }
}
