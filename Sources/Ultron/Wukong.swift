import AppKit
import WebKit

/// Takes the mouse for him: grab, throw, pat, and a double click to talk.
private final class Skin: NSView {
  var down: () -> Void = {}, moved: () -> Void = {}, up: (Int) -> Void = { _ in }
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with e: NSEvent) { down() }
  override func mouseDragged(with e: NSEvent) { moved() }
  override func mouseUp(with e: NSEvent) { up(e.clickCount) }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
}
private final class Stage: NSPanel { override var canBecomeKey: Bool { false }; override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { r } }

/// The pages of the app itself, for the web view that draws him. Nothing is loaded from anywhere else.
private final class Shelf: NSObject, WKURLSchemeHandler {
  let dir: URL; init(_ d: URL) { dir = d }
  func webView(_ w: WKWebView, start t: any WKURLSchemeTask) {
    let u = t.request.url!, name = u.lastPathComponent
    guard let data = try? Data(contentsOf: dir.appending(path: name)) else { return t.didFailWithError(URLError(.fileDoesNotExist)) }
    t.didReceive(HTTPURLResponse(url: u, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": name.hasSuffix(".js") ? "text/javascript" : "text/html; charset=utf-8"])!); t.didReceive(data); t.didFinish()
  }
  func webView(_ w: WKWebView, stop t: any WKURLSchemeTask) {}
}

/// Wukong on your screen: a small clear window that follows his feet. Clicks go through it except on his body.
/// He sleeps when there is nothing to do, and leaves his place only to point at something (or when you throw him).
@MainActor final class Wukong: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
  static let size = CGSize(width: 250, height: 230), foot = 28.0, tall = 96.0
  static var shelf: URL? { Bundle.main.resourceURL?.appending(path: "Wukong") }

  var onCall: () -> Void = {}, onMove: () -> Void = {}, lang: () -> Lang = { .hinglish }
  private(set) var feet = CGPoint(x: 700, y: 0)
  /// Set while he points: which side of him is free for the words.
  private(set) var pointing: CGFloat?
  var mood = Mood.waiting { didSet { if mood != oldValue { feel() } } }
  /// He stays put as long as your talk with him is on the screen.
  var talking = false { didSet { if oldValue, !talking, aim == nil { rest() } } }

  private enum Doing { case idle, jump(from: CGPoint, to: CGPoint, high: Double, of: Double, t: Double, then: () -> Void), air, held }
  private struct Perch { var id: CGWindowID?; var left: CGFloat, right: CGFloat, y: CGFloat }
  private var doing = Doing.idle, perch = Perch(left: 0, right: 0, y: 0), speed = CGVector.zero
  private let panel: Stage, web: WKWebView, skin = Skin()
  private var clock: Timer?, rate = 0.0, last = CACurrentMediaTime(), slow = 0.0, ready = false, hidden = false, asleep = false
  private var trail: [(CGPoint, Double)] = [], grabbedAt = CGPoint.zero, shown = "", hop = 0.0, still = 0.0, sleeping = false, deep = false, thrown = false
  private var aim: (spot: Sight.Spot, until: Double)?, quest: Task<Void, Never>?, seenSite: (pid: pid_t, spot: Sight.Spot, site: String)?, glanced = 0.0, told = Set<pid_t>(), lastTold = "", full = false, lookedAt = 0.0

  init?(_ dir: URL?) {
    guard let dir, FileManager.default.fileExists(atPath: dir.appending(path: "index.html").path) else { return nil }
    let how = WKWebViewConfiguration(); how.setURLSchemeHandler(Shelf(dir), forURLScheme: "wukong"); how.websiteDataStore = .nonPersistent()
    web = WKWebView(frame: CGRect(origin: .zero, size: Self.size), configuration: how)
    panel = Stage(contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    super.init()
    web.configuration.userContentController.add(self, name: "wukong")
    web.setValue(false, forKey: "drawsBackground"); web.navigationDelegate = self
    panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = false; panel.level = .floating; panel.ignoresMouseEvents = true; panel.isReleasedWhenClosed = false; panel.hidesOnDeactivate = false
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    let box = NSView(frame: CGRect(origin: .zero, size: Self.size)); box.addSubview(web)
    skin.frame = CGRect(x: Self.size.width / 2 - 34, y: Self.foot, width: 68, height: Self.tall); box.addSubview(skin); panel.contentView = box
    skin.down = { [weak self] in self?.grab() }; skin.moved = { [weak self] in self?.drag() }; skin.up = { [weak self] n in self?.letGo(n) }
    let s = Self.home; perch = ground(s); feet = CGPoint(x: s.maxX - 220, y: perch.y)
    place(); panel.orderFrontRegardless() // a page whose window was never shown is not run
    web.load(URLRequest(url: URL(string: "wukong://app/index.html")!))
    let c = NSWorkspace.shared.notificationCenter
    for (n, dark) in [(NSWorkspace.screensDidSleepNotification, true), (NSWorkspace.screensDidWakeNotification, false)] { c.addObserver(forName: n, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.asleep = dark; self?.shown = ""; dark ? self?.js("W.fps(0)") : self?.rest(); self?.pace(dark ? 0.5 : 10) } } }
  }
  func leave() { clock?.invalidate(); quest?.cancel(); panel.orderOut(nil); web.configuration.userContentController.removeAllScriptMessageHandlers(); web.stopLoading() }

  func userContentController(_ c: WKUserContentController, didReceive m: WKScriptMessage) {
    guard m.body as? String == "ready" else { return print("wukong: \(m.body)") }
    ready = true; shown = ""; place(); panel.orderFrontRegardless(); strike("Standing"); pace(10); feel()
    if !UserDefaults.standard.bool(forKey: "metWukong") { UserDefaults.standard.set(true, forKey: "metWukong"); strike("Waving"); say(.first, 4) }
  }
  func webViewWebContentProcessDidTerminate(_ w: WKWebView) { ready = false; w.reload() }
  private func js(_ s: String) { if ready { web.evaluateJavaScript(s) { _, _ in } } }
  /// How many pictures a second each thing needs. His window glides at sixty all the same.
  private static func pictures(_ pose: String) -> Int {
    switch pose { case "Sleeping": 3; case "Sitting": 8; case "Standing", "Asking": 14; case "Listening", "Working", "Answering", "Waving", "Pointing", "Angry", "Dizzy": 20; default: 40 }
  }
  private func strike(_ pose: String) { sleeping = pose == "Sleeping"; if !sleeping { deep = false }; let n = Self.pictures(pose), k = "W.pose('\(pose)');W.fps(\(ProcessInfo.processInfo.isLowPowerModeEnabled ? min(n, 20) : n))"; if k != shown { shown = k; js(k) } }
  func say(_ q: Quip, _ seconds: Double = 2.2) { let t = q.line(lang()).replacing("'", with: "\\'"); js("W.say('\(t)',\(seconds))") }

  // MARK: where he can be
  private static var home: CGRect { (NSScreen.main ?? NSScreen.screens[0]).visibleFrame }
  private var screen: CGRect { (NSScreen.screens.first { $0.frame.insetBy(dx: -2, dy: -200).contains(feet) } ?? NSScreen.main ?? NSScreen.screens[0]).visibleFrame }
  private func ground(_ s: CGRect) -> Perch { Perch(id: nil, left: s.minX + 40, right: s.maxX - 40, y: s.minY) }
  /// The ground, and every top edge of a window that is in sight and has room above it.
  private func perches() -> [Perch] {
    let s = screen; var out = [ground(s)], over: [CGRect] = []
    for w in Sight.windows() { let b = Sight.flip(w.box); defer { over.append(b) }
      guard b.maxY < s.maxY - Self.tall - 20, b.maxY > s.minY + 60, b.width > 260 else { continue }
      var from: CGFloat?; let hi = min(b.maxX, s.maxX) - 40
      for x in stride(from: max(b.minX, s.minX) + 40, through: hi, by: 20) {
        let free = !over.contains { $0.insetBy(dx: -20, dy: 0).contains(CGPoint(x: x, y: b.maxY + 2)) }
        if free, from == nil { from = x }
        if let f = from, !free || x + 20 > hi { if x - f > 60 { out.append(Perch(id: w.id, left: f, right: x, y: b.maxY)) }; from = nil }
      }
    }
    return out
  }
  private var now: Double { CACurrentMediaTime() }
  private func pace(_ hz: Double) {
    guard hz != rate else { return }; rate = hz; clock?.invalidate(); last = now
    let t = Timer(timeInterval: 1 / hz, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }; t.tolerance = hz > 30 ? 0 : 0.02; RunLoop.main.add(t, forMode: .common); clock = t
  }
  private func place() { panel.setFrameOrigin(CGPoint(x: feet.x - Self.size.width / 2, y: feet.y - Self.foot)); onMove() }

  // MARK: every moment
  private func tick() {
    guard ready, !asleep else { return }
    let t = now, dt = min(0.05, t - last), gone = t - last; last = t
    let c = NSEvent.mouseLocation
    let head = CGPoint(x: feet.x, y: feet.y + 60), was = feet; var moving = true
    switch doing {
    case .held: feet = CGPoint(x: c.x, y: c.y - 78); trail.append((c, t)); trail.removeAll { t - $0.1 > 0.12 }
    case .air: fly(dt)
    case .jump(let from, let to, let high, let of, let gone, let then):
      let k = min(1, (gone + dt) / of), e = k * k * (3 - 2 * k); feet = CGPoint(x: from.x + (to.x - from.x) * (high > 0 ? k : e), y: from.y + (to.y - from.y) * e + high * 4 * k * (1 - k))
      if k >= 1 { feet = to; doing = .idle; then() } else { doing = .jump(from: from, to: to, high: high, of: of, t: gone + dt, then: then) }
    case .idle: moving = false
    }
    if gone > 0 { speed = moving ? CGVector(dx: (feet.x - was.x) / max(dt, 0.004), dy: (feet.y - was.y) / max(dt, 0.004)) : .zero }
    if moving { place() }
    let told = "W.move(\(Int(speed.dx)),\(Int(speed.dy)),\(String(format: "%.1f,%.1f", max(-1, min(1, (c.x - head.x) / 520)), max(-1, min(1, (c.y - head.y) / 520)))))"; if told != lastTold, !sleeping { lastTold = told; js(told) }
    // He takes the mouse only where his body is.
    let over = abs(c.x - feet.x) < 32 && c.y > feet.y && c.y < feet.y + Self.tall && !hidden; if case .held = doing {} else if panel.ignoresMouseEvents == over { panel.ignoresMouseEvents = !over }
    pace(moving ? 60 : aim != nil || hypot(c.x - head.x, c.y - head.y) < 260 ? 10 : 4)
    slow += gone; if slow > (sleeping ? 1 : 0.25) { slow = 0; notice() }
  }

  /// A few times a second: did the world change, and is there anything left to do?
  private func notice() {
    let t = now
    if case .idle = doing {} else { return }
    if let aim { // it may have scrolled away or closed
      if t > aim.until || aim.spot.box() == nil { stopAiming() } else if let b = aim.spot.box(), hypot(b.midX - aimed.midX, b.midY - aimed.midY) > 3 { point(aim.spot, until: aim.until) }
      return
    }
    let look = t - lookedAt > 1; if look { lookedAt = t; full = Self.fullScreen(on: screen) } // a film, a game, a talk: he is not in it unless you call him
    if full != hidden, !(full && (talking || mood != .waiting)) { hidden = full; shown = ""; if full { panel.orderOut(nil); js("W.fps(0)") } else { panel.orderFrontRegardless(); rest() } }
    if hidden { return }
    // The window under his feet moved: he rides along, or falls.
    if !look, perch.id == nil {} else if let id = perch.id {
      if let w = Sight.windows().first(where: { $0.id == id }).map({ Sight.flip($0.box) }) {
        if abs(w.maxY - perch.y) > 1 || feet.x < w.minX || feet.x > w.maxX { let dy = w.maxY - perch.y; if feet.x > w.minX, feet.x < w.maxX, w.maxY < screen.maxY - Self.tall { feet.y += dy; perch.y += dy; place() } else { drop() } }
      } else { drop() }
    } else if abs(ground(screen).y - feet.y) > 1 { perch = ground(screen); leap(to: CGPoint(x: feet.x, y: perch.y), perch) } // the Dock came or went
    if talking || mood != .waiting { return }
    if t - glanced > 4 { glanced = t; glance() }
    if sleeping, !deep, t - still > 70 { deep = true; js("W.fps(0)"); shown = "" } // fast asleep: one still picture, which costs nothing
    if !sleeping, t - still > 3 { if t - still > 11 { strike("Sleeping") } else { strike("Sitting") } } // nothing to do: he sits down, and is soon asleep
  }
  private static func fullScreen(on s: CGRect) -> Bool { guard let f = NSScreen.screens.first(where: { $0.visibleFrame == s })?.frame, let w = Sight.windows().first else { return false }; let b = Sight.flip(w.box); return b.width >= f.width && b.height >= f.height - 1 }

  // MARK: getting about
  /// He is done: from here on he gets sleepy.
  private func rest() { still = now; if case .idle = doing { strike("Standing"); js("W.face(0)") } }
  private func leap(to p: CGPoint, _ on: Perch, flip: Bool = false, cloud: Bool = false, then: @escaping () -> Void = {}) {
    let d = hypot(p.x - feet.x, p.y - feet.y), of = min(1.05, 0.42 + d / 1500), way = p.x < feet.x ? -1 : 1
    perch = on; js("W.cloud(\(cloud));W.face(\(d > 60 ? Double(way) * 0.7 : 0))"); strike(cloud && d > 500 ? "Standing" : "Jumping"); if flip { js("W.flip(\(way),\(of * 0.92))") }
    doing = .jump(from: feet, to: p, high: cloud ? 0 : max(46, min(170, d * 0.22)), of: cloud ? min(0.95, 0.4 + d / 2200) : of, t: 0) { [weak self] in
      guard let self else { return }; js("W.face(0)"); if cloud { return then() }
      strike("Landing"); then(); let mine = now; hop = mine; Task { try? await Task.sleep(for: .milliseconds(260)); if self.hop == mine, case .idle = self.doing, self.aim == nil { self.mood == .waiting ? self.rest() : self.feel() } }
    }
    pace(60)
  }
  private func drop() { speed = .zero; doing = .air; js("W.cloud(0)"); strike("Jumping"); pace(60) }

  // MARK: your hand
  private func grab() { grabbedAt = NSEvent.mouseLocation; trail = [] }
  private func drag() {
    let c = NSEvent.mouseLocation; if case .held = doing { return }; guard hypot(c.x - grabbedAt.x, c.y - grabbedAt.y) > 4 else { return }
    stopAiming(quiet: true); doing = .held; js("W.face(0);W.cloud(0)"); strike("Grabbed"); if .random(in: 0..<2) == 0 { say(.grabbed) }; pace(60)
  }
  private func letGo(_ clicks: Int) {
    guard case .held = doing else {
      if clicks == 2 { onCall() } else { let slept = sleeping; if mood == .waiting, aim == nil { still = now; strike("Waving"); say(slept ? .woke : .pat, 1.6) } }
      return
    }
    if let a = trail.first, let b = trail.last, b.1 - a.1 > 0.01 { speed = CGVector(dx: (b.0.x - a.0.x) / (b.1 - a.1), dy: (b.0.y - a.0.y) / (b.1 - a.1)) } else { speed = .zero }
    let v = hypot(speed.dx, speed.dy); if v > 2600 { speed.dx *= 2600 / v; speed.dy *= 2600 / v }
    thrown = v > 700; if v > 1100 { say(.thrown, 1.4); js("W.flip(\(speed.dx < 0 ? -1 : 1),0.8)") }
    doing = .air; strike(v > 700 ? "Grabbed" : "Jumping")
  }
  /// Falling: gravity, walls that push back, and any edge he can land on.
  private func fly(_ dt: Double) {
    let s = screen, old = feet; speed.dy -= 2300 * dt; feet.x += speed.dx * dt; feet.y += speed.dy * dt
    if feet.x < s.minX + 30 || feet.x > s.maxX - 30 { feet.x = min(s.maxX - 30, max(s.minX + 30, feet.x)); speed.dx *= -0.5 }
    if feet.y > s.maxY - 60 { feet.y = s.maxY - 60; speed.dy = min(0, -speed.dy * 0.3) }
    guard speed.dy < 0, let p = perches().filter({ $0.y <= old.y + 1 && $0.y >= feet.y && feet.x >= $0.left - 30 && feet.x <= $0.right + 30 }).max(by: { $0.y < $1.y }) ?? (feet.y <= s.minY ? ground(s) : nil) else { return }
    let hard = -speed.dy; feet.y = p.y; perch = p; speed = .zero; doing = .idle; still = now; place()
    if hard > 1250, thrown { strike("Dizzy"); still = now + 2; Task { try? await Task.sleep(for: .seconds(1.7)); if case .idle = doing, mood == .waiting, aim == nil { strike("Angry"); say(.angry) } } } else { strike("Landing"); Task { try? await Task.sleep(for: .milliseconds(280)); if case .idle = doing, aim == nil { mood == .waiting ? rest() : feel() } } }
  }

  // MARK: working for you
  private func feel() {
    guard ready, aim == nil else { return }
    if mood != .waiting { if hidden { hidden = false; panel.orderFrontRegardless(); shown = ""; js("W.fps(30)") }; js("W.cloud(0)")
      if feet.y - perch.y > 1, case .idle = doing { feet.y = perch.y; place() } }
    guard case .idle = doing else { return }
    switch mood {
    case .waiting: talking ? strike("Standing") : rest()
    case .listening: strike("Listening"); case .asking: strike("Asking"); case .speaking: strike("Answering")
    case .working: strike("Working")
    }
  }

  // MARK: pointing
  private var aimed = CGRect.zero
  /// Goes next to it, on his cloud if there is nothing to stand on, and puts the tip of the staff on it.
  private func point(_ s: Sight.Spot, until: Double) {
    guard ready, let b = s.box(), let scr = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x: b.midX, y: b.midY)) })?.visibleFrame else { return }
    if case .held = doing { return }
    let fresh = aim == nil; aim = (s, until); aimed = b; thrown = false
    let text = s.name == "address" ? .infinity : CGFloat(s.name.count) * 8.5 + 8 // about where the title ends
    let wide = b.width > 420, right = CGPoint(x: wide ? b.minX + min(230, b.width * 0.62, text) : b.maxX - min(14, b.width / 3), y: b.midY), left = CGPoint(x: wide ? b.minX + b.width * 0.38 : b.minX + min(14, b.width / 3), y: b.midY)
    let flipped = right.x + 150 > scr.maxX, tip = flipped ? left : right, side: CGFloat = flipped ? -1 : 1
    var to = CGPoint(x: tip.x + 84 * side, y: tip.y - 84); to.x = min(scr.maxX - 45, max(scr.minX + 45, to.x)); to.y = min(scr.maxY + 10 - Self.tall, max(scr.minY, to.y))
    pointing = side
    let cloud = to.y > scr.minY + 4, aimJS = "W.aim(\(Int(tip.x - to.x)),\(Int(tip.y - to.y)))"
    js("W.mirror(\(flipped))"); let show = { [weak self] in guard let self else { return }; js("W.face(\(-0.25 * side));" + aimJS); strike("Pointing"); if fresh { say(Bool.random() ? .look : .here, 1.8) } }
    if hypot(to.x - feet.x, to.y - feet.y) < 6 { feet = to; place(); show() } else { leap(to: to, Perch(id: nil, left: scr.minX + 40, right: scr.maxX - 40, y: to.y), flip: fresh && !cloud, cloud: cloud, then: show) }
  }
  private func stopAiming(quiet: Bool = false) {
    guard aim != nil else { return }; aim = nil; pointing = nil; js("W.mirror(false);W.cloud(0)"); if quiet { return }
    if talking || mood != .waiting { js("W.face(0)"); let g = ground(screen); if feet.y > g.y + 4 { js("W.cloud(1)") }; perch = Perch(id: nil, left: g.left, right: g.right, y: feet.y); feel() } else { drop() }
  }
  /// Something he is about to press, or was asked to show.
  func show(_ s: Sight.Spot, _ seconds: Double) { quest?.cancel(); point(s, until: now + seconds) }

  /// You asked for a page: first where the link is, then the first results, one after the other.
  func visit(_ url: URL) {
    quest?.cancel(); quest = Task {
      var app: NSRunningApplication?; for _ in 0..<30 { app = Sight.onTop(); if Sight.isBrowser(app) { break }; try? await Task.sleep(for: .milliseconds(150)); if Task.isCancelled { return } }
      guard let pid = app?.processIdentifier, Sight.isBrowser(app) else { return }
      try? await Task.sleep(for: .milliseconds(250))
      if let s = await Task.detached(operation: { Sight.address(pid) }).value, !Task.isCancelled { point(s, until: now + 6) }
      guard url.absoluteString.contains(#/(?i)[?&](?:q|query|search_query|k|s)=/#) else { return }
      try? await Task.sleep(for: .seconds(1.6))
      guard Sight.allowed(pid) else { if told.insert(pid).inserted { say(.blind(app?.localizedName ?? "the browser"), 14) }; return }
      for _ in 0..<14 {
        let hits = await Task.detached { Sight.results(pid, for: url).prefix(2).map { Sight.Spot(name: $0.title, element: $0.spot) } }.value
        if Task.isCancelled { return }
        if !hits.isEmpty { for (n, h) in hits.enumerated() { point(h, until: now + 7); if n == 0 { try? await Task.sleep(for: .seconds(4.5)); if Task.isCancelled || aim == nil { return } } }; return }
        try? await Task.sleep(for: .milliseconds(500)); if Task.isCancelled { return }
      }
    }
  }
  /// You went to another site yourself: now and then he hops over and shows where you are. Only where you allowed him, and never while you type.
  private func glance() {
    guard AXIsProcessTrusted(), CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown) > 1.5, let app = Sight.onTop(), Sight.isBrowser(app) else { return }
    let pid = app.processIdentifier, had = seenSite
    Task {
      let got = await Task.detached { () -> (Sight.Spot, String)? in guard let s = had?.pid == pid ? had!.spot : Sight.address(pid), let w = Sight.site(s) else { return nil }; return (s, w) }.value
      guard let (s, site) = got else { if had?.pid == pid { seenSite = nil }; return }
      seenSite = (pid, s, site)
      if had?.pid == pid, had?.site != site, mood == .waiting, !talking, aim == nil, case .idle = doing { point(s, until: now + 4) }
    }
  }
  var status: String { "feet \(Int(feet.x)),\(Int(feet.y)) " + (aim.map { "pointing at \($0.spot.name) \($0.spot.element == nil ? "(about)" : "")" } ?? (sleeping ? "asleep" : "awake")) }
  /// The corner where the Mac shows sound, Wi-Fi and battery.
  func showCorner() { let f = NSScreen.main?.frame ?? .zero, h = NSScreen.screens.first?.frame.height ?? 0; show(.init(name: "corner", element: nil, fixed: CGRect(x: f.maxX - 190, y: h - f.maxY + 6, width: 24, height: 20)), 4) }
}

/// The few words he says on his own, in a small bubble and never aloud.
enum Quip {
  case grabbed, thrown, angry, pat, look, here, woke, first, blind(String)
  func line(_ l: Lang) -> String {
    let all: [String] = switch self {
    case .grabbed: l == .english ? ["Hey! Put me down!", "Careful with the tail!", "Whoa!"] : ["Arre chhod na!", "Poonch mat kheench!", "Oye oye!"]
    case .thrown: l == .english ? ["Wheee!", "Not agaaain!"] : ["Udd gayaaa!", "Phir seee!"]
    case .angry: l == .english ? ["Very funny.", "I'll remember that."] : ["Bahut hasi aa rahi hai?", "Yaad rakhunga."]
    case .pat: l == .english ? ["Hehe.", "Again!", "What's up?"] : ["Hehe.", "Aur kar!", "Haan bol?"]
    case .look: l == .english ? ["Look here!", "This one!"] : ["Idhar dekh!", "Yeh wala!"]
    case .here: l == .english ? ["Here!", "There it is."] : ["Yahan!", "Yeh raha."]
    case .blind(let app): l == .english ? ["To point at results I need to see \(app): Settings, Privacy & Security, Accessibility, Ultron, Choose Apps."] : ["Results pe point karne ke liye \(app) dekhna padega: Settings, Privacy & Security, Accessibility, Ultron, Choose Apps."]
    case .woke: l == .english ? ["I'm up, I'm up."] : ["Uth gaya, uth gaya."]
    case .first: l == .english ? ["I live here now. Grab me!"] : ["Ab main yahin rahunga. Pakad ke dekh!"]
    }
    return all.randomElement()!
  }
}
