import AppKit
import ApplicationServices

/// Finds where things are on the screen, so he can point at them. Frames come from the apps themselves and stay in memory.
enum Sight {
  /// A place that may move: asked again while he points at it.
  struct Spot: @unchecked Sendable { var name: String, element: AXUIElement?, fixed: CGRect? = nil
    /// In AppKit's coordinates, from the bottom of the main screen.
    func box() -> CGRect? { (element.map { Sight.frame($0) } ?? fixed).map(Sight.flip) }
  }
  static func flip(_ r: CGRect) -> CGRect { CGRect(x: r.minX, y: (NSScreen.screens.first?.frame.height ?? 0) - r.maxY, width: r.width, height: r.height) }
  static func attr(_ e: AXUIElement, _ a: String) -> AnyObject? { var v: CFTypeRef?; return AXUIElementCopyAttributeValue(e, a as CFString, &v) == .success ? v : nil }
  static func frame(_ e: AXUIElement) -> CGRect? {
    var p = CGPoint.zero, z = CGSize.zero
    guard let a = attr(e, "AXPosition"), let b = attr(e, "AXSize"), AXValueGetValue(a as! AXValue, .cgPoint, &p), AXValueGetValue(b as! AXValue, .cgSize, &z), z.width > 0 else { return nil }
    return CGRect(origin: p, size: z)
  }
  private static func text(_ e: AXUIElement, _ a: String) -> String { (attr(e, a) as? String) ?? "" }
  private static func kids(_ e: AXUIElement) -> [AXUIElement] { (attr(e, "AXChildren") as? [AXUIElement]) ?? [] }
  private static func window(_ pid: pid_t) -> AXUIElement? {
    let root = AXUIElementCreateApplication(pid); AXUIElementSetMessagingTimeout(root, 0.6)
    return (attr(root, "AXFocusedWindow") ?? attr(root, "AXMainWindow")).map { $0 as! AXUIElement }
  }
  /// The first of its kind, looking at what is near the surface before going deeper.
  private static func first(_ e: AXUIElement, _ stop: Date, skip: String? = nil, where ok: (String, AXUIElement) -> Bool) -> AXUIElement? {
    var line = [e], n = 0
    while n < line.count, n < 1500, Date() < stop { let x = line[n], r = text(x, "AXRole"); n += 1; if ok(r, x) { return x }; if r != skip { line += kids(x) } }
    return nil
  }

  static func isBrowser(_ a: NSRunningApplication?) -> Bool { a?.bundleIdentifier.map { ["com.apple.Safari", "com.google.Chrome", "com.brave.Browser", "company.thebrowser.Browser", "company.thebrowser.dia", "com.microsoft.edgemac", "org.mozilla.firefox", "com.operasoftware.Opera", "com.vivaldi.Vivaldi", "app.zen-browser.zen", "com.openai.atlas"].contains($0) } ?? false }

  /// The app whose window is on top. A browser can be there without being the active app yet.
  static func onTop() -> NSRunningApplication? { windows().first.flatMap { NSRunningApplication(processIdentifier: $0.pid) } }
  /// macOS lets you choose which apps Ultron may look into.
  static func allowed(_ pid: pid_t) -> Bool {
    guard AXIsProcessTrusted() else { return false }
    var v: CFTypeRef?; return ![.apiDisabled, .cannotComplete, .notImplemented].contains(AXUIElementCopyAttributeValue(AXUIElementCreateApplication(pid), "AXRole" as CFString, &v))
  }
  /// Where the link is written in a browser. Without permission for that browser: about where it always is.
  static func address(_ pid: pid_t) -> Spot? {
    if AXIsProcessTrusted(), let w = window(pid), let f = first(w, Date().addingTimeInterval(0.8), skip: "AXWebArea", where: { r, e in ["AXTextField", "AXComboBox", "AXSearchField"].contains(r) && (frame(e)?.width ?? 0) > 120 }) { return Spot(name: "address", element: f) }
    guard let r = front(pid) else { return nil }
    return Spot(name: "address", element: nil, fixed: CGRect(x: r.midX - min(200, r.width / 4), y: r.minY + 12, width: min(400, r.width / 2), height: 28))
  }
  /// Only the name of the site in the address field, to notice that you went somewhere else.
  static func site(_ s: Spot) -> String? {
    guard let e = s.element, attr(e, "AXFocused") as? Bool != true else { return nil }
    return text(e, "AXValue").firstMatch(of: #/(?i)^\W*(?:https?:\/\/)?(?:www\.|m\.)?((?:[a-z0-9-]+\.)+[a-z]{2,})(?:[\/\s:?]|$)/#).map { String($0.1).lowercased() }
  }
  /// The biggest window of an app, on top first. Needs no permission.
  static func front(_ pid: pid_t) -> CGRect? { windows().first { $0.pid == pid }?.box }

  /// What a page of results lists: videos on YouTube, links elsewhere. From the top, only what is in sight.
  static func results(_ pid: pid_t, for url: URL?) -> [(title: String, spot: AXUIElement)] {
    guard AXIsProcessTrusted(), let w = window(pid), let seen = frame(w) else { return [] }
    AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXManualAccessibility" as CFString, true as CFTypeRef)
    let stop = Date().addingTimeInterval(2)
    guard let web = first(w, stop, where: { r, _ in r == "AXWebArea" }) else { return [] }
    let page = attr(web, "AXURL") as? URL
    if let url, page?.host()?.replacing("www.", with: "") != url.host()?.replacing("www.", with: "") || page?.path() != url.path() { return [] } // still the page before
    let area = (frame(web) ?? seen).intersection(seen), tube = page?.host()?.contains("youtube.") ?? false
    var out: [(id: String, title: String, e: AXUIElement, y: CGFloat)] = [], n = 0
    func heading(_ e: AXUIElement, _ d: Int) -> Bool { d < 4 && kids(e).contains { text($0, "AXRole") == "AXHeading" || heading($0, d + 1) } }
    func words(_ e: AXUIElement, _ d: Int) -> String { let own = [text(e, "AXTitle"), text(e, "AXDescription"), d > 0 ? text(e, "AXValue") : ""].first { !$0.isEmpty } ?? ""; return own.isEmpty && d < 5 ? kids(e).map { words($0, d + 1) }.joined(separator: " ").trimmingCharacters(in: .whitespaces) : own }
    func walk(_ e: AXUIElement, _ depth: Int, _ inHeading: Bool) {
      n += 1; guard depth < 60, n < 6000, out.count < 24, Date() < stop else { return }
      let r = text(e, "AXRole")
      if r == "AXLink", let to = attr(e, "AXURL") as? URL, let f = frame(e), f.width > 90, f.height > 9, area.insetBy(dx: 0, dy: 4).contains(CGPoint(x: f.midX, y: f.midY)) {
        let title = words(e, 0)
        if tube { if let id = to.absoluteString.firstMatch(of: #/[?&]v=([\w-]{6,})/#).map({ String($0.1) }), title.count > 8, title.contains(#/\p{L}{3}/#), !title.contains("YouTube Video Player"), f.height < 90 { out.append((id, title, e, f.minY)) } }
        else if inHeading || heading(e, 0), to.host() != nil, to.host() != page?.host() || !(page?.host()?.contains("google.") ?? false) { out.append((to.absoluteString, title, e, f.minY)) }
        return
      }
      for k in kids(e) { walk(k, depth + 1, inHeading || r == "AXHeading") }
    }
    walk(web, 0, false)
    var had = Set<String>(); return out.sorted { $0.y < $1.y }.filter { had.insert($0.id).inserted }.map { ($0.title, $0.e) }
  }

  struct Window { let id: CGWindowID, pid: pid_t, box: CGRect }
  /// Ordinary windows, front to back: only their outlines, never what is in them.
  static func windows() -> [Window] {
    let mine = getpid(), all = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
    return all.compactMap { w in
      guard w[kCGWindowLayer as String] as? Int == 0, let pid = w[kCGWindowOwnerPID as String] as? pid_t, pid != mine, (w[kCGWindowAlpha as String] as? Double ?? 1) > 0.1, let id = w[kCGWindowNumber as String] as? CGWindowID,
        let b = w[kCGWindowBounds as String] as? NSDictionary, let r = CGRect(dictionaryRepresentation: b), r.width > 200, r.height > 120 else { return nil }
      return Window(id: id, pid: pid, box: r)
    }
  }
}
