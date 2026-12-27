import AppKit
import AVFoundation
import Carbon.HIToolbox
import Contacts
import CoreAudio
import EventKit
import SwiftUI

@MainActor @Observable final class Ultron: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var mood = Mood.waiting { didSet { wukong?.mood = mood } }
  private(set) var wukong: Wukong?
  var level = 0.0
  var seed = Int.random(in: 0..<42)
  var since = Date()
  var heard = ""
  var said = ""
  var typed = ""
  var yesNo = false
  @ObservationIgnored private var panel: FloorPanel!
  @ObservationIgnored private var item: NSStatusItem!
  @ObservationIgnored private var turn = 0 // bumped by every new request, so an older one can no longer touch the window or speak
  @ObservationIgnored private let ear = Ear()
  @ObservationIgnored private var lastLang = Lang.hinglish
  @ObservationIgnored private var opening = false // between the key and the microphone
  @ObservationIgnored private let voice = Voice()
  @ObservationIgnored private let talker = LocalTalker()
  @ObservationIgnored private let planner = MacPlanner()
  @ObservationIgnored private let post = MacPost()
  @ObservationIgnored private let hands = MacHands()
  @ObservationIgnored private let eyes = MacEyes()
  @ObservationIgnored private lazy var brain = Brain(talker: talker, planner: planner, post: post, hands: hands, eyes: eyes, octo: MacOcto(hands), sentry: MacSentry(), memory: .real())
  @ObservationIgnored private var placed = false
  @ObservationIgnored private var leaving: Task<Void, Never>?
  @ObservationIgnored private var watching: Task<Void, Never>?

  func applicationDidFinishLaunching(_ n: Notification) {
    panel = FloorPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
    panel.level = .floating; panel.isOpaque = false; panel.backgroundColor = .clear; panel.hasShadow = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]; panel.isMovableByWindowBackground = true
    panel.delegate = self
    let host = NSHostingController(rootView: FloorView(j: self)); host.sizingOptions = .preferredContentSize
    panel.contentViewController = host
    item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = NSImage(systemSymbolName: "circle.grid.3x3", accessibilityDescription: "Ultron")
    let menu = NSMenu()
    let live = NSMenuItem(title: "Wukong on the screen", action: #selector(toggleWukong), keyEquivalent: ""); live.target = self; live.state = wantsWukong ? .on : .off
    menu.addItem(withTitle: "Talk to Ultron (Option+Space)", action: #selector(call), keyEquivalent: "").target = self
    menu.addItem(live); menu.addItem(.separator()); menu.addItem(withTitle: "Quit Ultron", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    item.menu = menu
    Shortcut.onPress = { [weak self] in self?.call() }
    hands.opened = { [weak self] u in if u.scheme?.hasPrefix("http") == true { self?.wukong?.visit(u) } }; hands.turned = { [weak self] in self?.wukong?.showCorner() }
    eyes.pointed = { [weak self] s, t in self?.wukong?.show(s, t) }
    if wantsWukong { wake() }
    for (center, name) in [(NotificationCenter.default, Notification.Name.EKEventStoreChanged), (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)] {
      center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.watch() } }
    }
    eyes.letGo = { [weak self] in self?.panel.orderOut(nil); self?.panel.orderFrontRegardless() }
    post.stopped = { [weak self] in self?.brain.halted ?? true }
    post.letGo = { [weak self] in self?.panel.orderOut(nil); self?.panel.orderFrontRegardless() }
    Task { _ = try? await ear.prepare(); ear.people = await earNames(); brain.names = post.known }
    brain.looking = { [weak self] lang in self?.heard = lang == .english ? "Looking it up…" : "Ruk, dekh raha hoon…" }
    brain.later = { [weak self] r in Task { await self?.speakUp(r) } }
    brain.gitHubAllowed = UserDefaults.standard.object(forKey: "gitHub") as? Bool; brain.remember = { UserDefaults.standard.set($0, forKey: "gitHub") }
    Task { await brain.learnRepos() }
    brain.busy = { [weak self] t in guard let self, mood == .working else { return }; said = ""; heard = t }
    let d = UserDefaults.standard; brain.seen = Set(d.stringArray(forKey: "guardSeen") ?? []); brain.watching = d.bool(forKey: "guardOn"); brain.keepWatch = { d.set($0, forKey: "guardOn"); d.set(Array($1), forKey: "guardSeen") }
    Task { while true { try? await Task.sleep(for: .seconds(900)); if brain.watching, mood == .waiting, Date().timeIntervalSince(d.object(forKey: "guardLast") as? Date ?? .distantPast) > 86400 { d.set(Date(), forKey: "guardLast"); await brain.patrol(lastLang) } } }
    if brain.gitHubAllowed == nil { Task { try? await Task.sleep(for: .seconds(2)); let r = brain.offerGitHub(nil, nil, .english); if turn == 0 { heard = ""; said = r.shown; yesNo = true; be(.asking); show(keys: false) } } } // once, the first time he runs
    let asked = CommandLine.arguments.drop { $0 != "--say" }.dropFirst() // for trying him out: each line typed for real, eleven seconds apart
    if !asked.isEmpty { Task { for t in asked { try? await Task.sleep(for: .seconds(t == asked.first ? 5 : 11)); show(keys: false); typed = t; sendTyped(); for _ in 0..<5 { try? await Task.sleep(for: .seconds(2)); print("\(t) | \(mood) | \(said) | \(wukong?.status ?? "")") } } } }
    watch()
    if !Shortcut.register() { said = "Another app already uses Option+Space, so use the menu bar icon to call me."; show() }
  }

  /// Sleeps until the next reminder is due, then says it. Starts over whenever a reminder changes or the Mac wakes.
  private func watch() {
    watching?.cancel()
    watching = Task {
      // Access is asked for with your first reminder, not at start-up; until then, look now and then whether it is there.
      while EKEventStore.authorizationStatus(for: .reminder) != .fullAccess { try? await Task.sleep(for: .seconds(60)); if Task.isCancelled { return } }
      while !Task.isCancelled {
        let now = Date(), told = UserDefaults.standard.object(forKey: "told") as? Date ?? now // what came due while the Mac slept is told on waking
        guard let all = try? await planner.plans(until: now.addingTimeInterval(86400), events: false), !Task.isCancelled else { try? await Task.sleep(for: .seconds(60)); continue }
        let due = all.filter { $0.date.map { $0 > max(told, now.addingTimeInterval(-43200)) && $0 <= now } ?? false }
        UserDefaults.standard.set(now, forKey: "told")
        for p in due { await tell(p) }
        let next = all.compactMap(\.date).filter { $0 > now }.min() ?? now.addingTimeInterval(3600)
        try? await Task.sleep(for: .seconds(max(0.5, min(3600, next.timeIntervalSince(Date()) + 0.3))))
      }
    }
  }
  /// Something he says on his own. Never over a question: your "okay" would answer that.
  private func speakUp(_ r: Reply) async {
    while mood != .waiting && mood != .speaking { try? await Task.sleep(for: .seconds(1)) }
    turn += 1; let mine = turn; heard = ""; said = r.shown; yesNo = false; be(.speaking); show(keys: false)
    if Self.mayTalk { await voice.say(r.spoken, r.lang) }; if turn == mine { mood = .waiting; leaveSoon(4) }
  }
  private func tell(_ p: Plan) async {
    while mood != .waiting && mood != .speaking && !Task.isCancelled { try? await Task.sleep(for: .seconds(1)) } // not into the middle of something
    let lang = language(of: p.title), mine = turn, late = Date().timeIntervalSince(p.date!) > 300
    seed += 1; heard = lang == .english ? (late ? "Reminder from " + When.say(p.date!, .english) : "Reminder") : (late ? "Yaad dilana tha, " + roman(When.say(p.date!, .hinglish)) : "Yaad dila raha hoon")
    said = p.title; yesNo = false; be(.speaking); show(keys: false)
    defer { if turn == mine { mood = .waiting; leaveSoon(55) } } // a reminder stays up for a good minute
    guard Self.mayTalk else { return }
    let title = await brain.title(p.title, lang)
    if turn == mine { await voice.say(lang == .english ? "Hey, reminder: \(title)" : "सुन, याद दिला रहा हूँ: \(title)", lang) }
  }
  /// Not aloud while the screen is locked or another app is using the microphone (a call).
  private static var mayTalk: Bool {
    if (CGSessionCopyCurrentDictionary() as? [String: Any])?["CGSSessionScreenIsLocked"] as? Bool == true { return false }
    var mic = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size), busy: UInt32 = 0
    var which = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultInputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &which, 0, nil, &size, &mic)
    which.mSelector = kAudioDevicePropertyDeviceIsRunningSomewhere; size = 4
    AudioObjectGetPropertyData(mic, &which, 0, nil, &size, &busy)
    return busy == 0
  }

  /// Forty people first, then sites, repositories and apps, then everyone else.
  private func earNames() async -> [String] { let p = await post.names(); return p.prefix(40) + Order.known + brain.repoNames + hands.spoken() + p.dropFirst(40) }
  private func be(_ m: Mood) { mood = m; since = Date() }
  /// keys: whether it takes the keyboard. A reminder must not: you may be typing somewhere else.
  private func show(keys: Bool = true) {
    defer { panel.orderFrontRegardless(); if keys { panel.makeKey() } }
    if let wukong { wukong.talking = true; return follow() }
    guard !placed, let s = NSScreen.main?.visibleFrame else { return } // after that it stays where you drag it
    placed = true
    panel.layoutIfNeeded(); panel.setFrameTopLeftPoint(NSPoint(x: s.maxX - FloorView.side - 12, y: s.maxY - 8))
  }

  // MARK: Wukong
  private var wantsWukong: Bool { UserDefaults.standard.object(forKey: "wukong") as? Bool ?? true }
  private func wake() {
    wukong = Wukong(Wukong.shelf); wukong?.lang = { [weak self] in self?.lastLang ?? .hinglish }; wukong?.onCall = { [weak self] in self?.call() }; wukong?.onMove = { [weak self] in self?.follow() }
    panel.isMovableByWindowBackground = wukong == nil
  }
  @objc private func toggleWukong(_ i: NSMenuItem) {
    let on = !wantsWukong; UserDefaults.standard.set(on, forKey: "wukong"); i.state = on ? .on : .off; dismiss(); placed = false
    if on { wake() } else { wukong?.leave(); wukong = nil; panel.isMovableByWindowBackground = true }
  }
  /// What he says stays with him: over his head, or on his free side while he points or when there is no room above.
  private func follow() {
    guard let wukong, wukong.talking else { return }
    let f = wukong.feet, z = panel.frame.size, s = (NSScreen.screens.first { $0.frame.contains(f) } ?? NSScreen.main)?.visibleFrame ?? .zero
    var o = CGPoint(x: f.x - z.width / 2, y: f.y + 126)
    if let side = wukong.pointing ?? (o.y + z.height > s.maxY ? (f.x < s.midX ? 1 : -1) : nil) { o = CGPoint(x: side > 0 ? f.x + 52 : f.x - 52 - z.width, y: f.y + 8) }
    if o.x + z.width > s.maxX || o.x < s.minX, wukong.pointing != nil { o = CGPoint(x: f.x - z.width / 2, y: f.y - z.height - 22) } // no room beside him: below his cloud
    panel.setFrameOrigin(CGPoint(x: min(s.maxX - z.width - 6, max(s.minX + 6, o.x)), y: min(s.maxY - z.height - 4, max(s.minY + 4, o.y))))
  }

  /// The shortcut: call him; press again to finish talking, or to interrupt him and talk.
  @objc func call() {
    if mood == .listening || opening { return ear.stop() }
    let asking = mood == .asking // what he asked stays in sight while you answer
    opening = true; brain.interrupt(); ear.calm = brain.wantsWords
    turn += 1; let mine = turn
    stay(); voice.stop(); show(); heard = ""; if !asking { said = ""; yesNo = false }; be(.working)
    Task { await talker.warm(); await talker.getReady(lastLang) }; Task { try? await ear.hear.load() }; voice.warm() // all of it while you speak
    Task {
      do {
        let text = try await ear.listen(open: { self.opening = false; if self.turn == mine { self.be(.listening) } else { self.ear.stop() } }, level: { self.level = $0 }, heard: { if self.turn == mine { self.heard = $0 } }, complete: { Order.readAll($0) != nil || HubAsk.read($0, self.brain.repoNames) != nil || GuardAsk.read($0, []) != nil || Brain.isNo($0) }, early: { t in if self.turn == mine, Brain.quick(t) == nil, HubAsk.read(t, self.brain.repoNames) == nil { Task { _ = await self.talker.grasp(Letter.clean(t)) } } })
        opening = false; guard turn == mine else { return }
        if text.isEmpty { typed.isEmpty ? asking ? be(.asking) : dismiss() : be(.waiting) } else { await respond(text, aloud: true) }
      } catch {
        opening = false; guard turn == mine else { return }
        be(.waiting); said = (error as? Ear.Trouble) == .noMicrophone ? "I can't use the microphone. Allow Ultron in System Settings, Privacy & Security, Microphone." : "I couldn't start listening. You can still type to me."
        print("ear: \(error)")
      }
    }
  }

  func stopListening() { if mood == .listening { turn += 1; ear.stop(); be(.waiting); heard = "" } }
  func sendTyped() {
    let text = typed.trimmingCharacters(in: .whitespacesAndNewlines); guard !text.isEmpty else { return }
    typed = ""; stay(); turn += 1; voice.stop(); heard = text; said = ""; Task { await respond(text, aloud: false) }
  }
  /// Tucks itself away a few seconds after answering, longer for a long answer; not while you type, point at it, or owe him an answer.
  func leaveSoon(_ extra: Double = 0) {
    stay()
    guard mood == .waiting, panel?.isVisible == true, typed.isEmpty, !yesNo else { return }
    leaving = Task { try? await Task.sleep(for: .seconds(5 + extra + Double(said.count) / 22)); if !Task.isCancelled, mood == .waiting { dismiss() } }
  }
  func stay() { leaving?.cancel() }
  func dismiss() { brain.interrupt(closing: true); stay(); turn += 1; ear.stop(); voice.stop(); be(.waiting); panel.orderOut(nil); wukong?.talking = false }

  private func respond(_ text: String, aloud: Bool) async {
    let mine = turn; heard = text; said = ""; yesNo = false; seed += 1; be(.working)
    let reply = await brain.answer(text); lastLang = reply.lang
    watch() // the first reminder also gives permission to look at them
    guard turn == mine else { return }
    heard = text; said = reply.shown; yesNo = reply.yesNo; be(reply.asking ? .asking : .speaking)
    if aloud { await voice.say(reply.spoken, reply.lang) } else if !reply.asking { try? await Task.sleep(for: .seconds(1.3)) }
    if turn == mine, !reply.asking { mood = .waiting; leaveSoon() }
    if turn == mine { await brain.reflect(on: text); ear.people = await earNames(); brain.names = post.known } // for next time, never while you are about to speak
  }
}

/// Option+Space anywhere, without needing Accessibility permission.
enum Shortcut {
  nonisolated(unsafe) static var onPress: @MainActor () -> Void = {}
  static func register() -> Bool {
    var kind = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)), ref: EventHotKeyRef?
    InstallEventHandler(GetApplicationEventTarget(), { _, _, _ in MainActor.assumeIsolated { Shortcut.onPress() }; return noErr }, 1, &kind, nil, nil)
    return RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), EventHotKeyID(signature: 0x4A525653, id: 1), GetApplicationEventTarget(), 0, &ref) == noErr
  }
}

MainActor.assumeIsolated {
  setbuf(stdout, nil) // so a log shows trouble when it happens
  if CommandLine.arguments.contains("--check") { Check.run(); exit(0) }
  if CommandLine.arguments.dropFirst().first == "--dry" { Task { await Check.dry(Array(CommandLine.arguments.dropFirst(2))); exit(0) }; NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run() }
  if CommandLine.arguments.dropFirst().first == "--hard" { Task { await Check.hard(Int(CommandLine.arguments[2])!); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--follow" { Task { await Check.follow(); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--plans" { Task { await Check.plans(); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--where" { Task { await Check.whereTo(); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--smart" { Task { await Check.smart(); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--live" { Task { await Check.live(Array(CommandLine.arguments.dropFirst(2))); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--ear" { Task { await Check.ear(Array(CommandLine.arguments.dropFirst(2))); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--mend" { Task { await Check.mend(Array(CommandLine.arguments.dropFirst(2))); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--dice" { Task { await Check.dice(UInt64(CommandLine.arguments[2])!); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--flow" { Task { await Check.flow(); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--route" { Task { await Check.route(Int(CommandLine.arguments[2])!); exit(0) }; dispatchMain() }
  if CommandLine.arguments.dropFirst().first == "--chat" { Task { await Check.chat(Array(CommandLine.arguments.dropFirst(2))); exit(0) }; NSApplication.shared.setActivationPolicy(.accessory); NSApplication.shared.run() }
  let app = NSApplication.shared, ultron = Ultron()
  app.delegate = ultron
  app.setActivationPolicy(.accessory)
  withExtendedLifetime(ultron) { app.run() }
}
