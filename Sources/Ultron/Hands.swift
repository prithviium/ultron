import AppKit
import AudioToolbox
import IOKit.ps

/// Something he could not do, in words for you.
struct Cannot: Error { let en: String, hi: String }

/// What touches the Mac. The brain only sees this, so its tests change nothing on a real one.
@MainActor protocol Hands: AnyObject {
  func apps() -> [String: URL]
  func running() -> [String]
  func open(_ url: URL) async throws
  /// A page in the browser you named; nil = your usual one.
  func open(_ url: URL, with app: URL?) async throws
  /// false when it is still open a moment later, probably asking to save something.
  func quit(_ name: String) async -> Bool
  /// Does a switch or a level; gives back the new level or the percentage asked for.
  func turn(_ o: Order) async throws -> Int
  func find(_ name: String) async throws -> [URL]
  func newest(screenshot: Bool) async -> URL?
  func fetch(_ url: URL) async throws -> Data
  /// A real web search, when you gave him a (free) key for one; nil without a key or when the month's searches are used up.
  /// fresh: only pages of the last week, for prices, scores and the like.
  func search(_ query: String, fresh: Bool) async -> [String]?
}

@MainActor final class MacHands: Hands {
  /// For Wukong: which page he opened, and that he changed something on the Mac.
  var opened: (URL) -> Void = { _ in }, turned: () -> Void = {}
  private static func function<T>(_ path: String, _ name: String, _: T.Type) -> T? { dlopen(path, RTLD_LAZY).flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: T.self) } }
  private static let display = "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", sky = "/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight"

  func apps() -> [String: URL] {
    var out = ["Finder": URL(fileURLWithPath: "/System/Library/CoreServices/Finder.app")]
    for dir in ["/System/Applications", "/System/Applications/Utilities", "/Applications", "/Applications/Utilities", NSHomeDirectory() + "/Applications"] {
      for u in (try? FileManager.default.contentsOfDirectory(at: URL(fileURLWithPath: dir), includingPropertiesForKeys: nil)) ?? [] where u.pathExtension == "app" { out[u.deletingPathExtension().lastPathComponent] = u }
    }
    if FileManager.default.fileExists(atPath: "/Applications/Safari.app") { out["Safari"] = URL(fileURLWithPath: "/Applications/Safari.app") } // hidden from the list on new systems
    return out
  }
  /// Names to listen for: "Chrome", not "Google Chrome", or every "Microsoft" would turn into "Microsoft Teams".
  func spoken() -> [String] { apps().keys.map { $0.replacing(#/^(?:Google|Microsoft|Adobe|Apple) | (?:Browser|Desktop|\d+)$/#, with: "") }.filter { $0.count > 3 && $0.split(separator: " ").count < 3 }.sorted() }
  private var visible: [NSRunningApplication] { NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular } }
  private func name(_ a: NSRunningApplication) -> String { a.bundleURL?.deletingPathExtension().lastPathComponent ?? a.localizedName ?? "" }
  func running() -> [String] { visible.map(name) }

  func open(_ url: URL) async throws {
    guard url.pathExtension == "app" else { if !NSWorkspace.shared.open(url) { throw Cannot(en: "The Mac wouldn't open that.", hi: "Mac ने वो खोला नहीं।") }; opened(url); return }
    let how = NSWorkspace.OpenConfiguration(); how.activates = true
    _ = try await NSWorkspace.shared.openApplication(at: Self.copy(url), configuration: how)
  }
  func open(_ url: URL, with app: URL?) async throws {
    guard let app else { return try await open(url) }
    let how = NSWorkspace.OpenConfiguration(); how.activates = true; _ = try await NSWorkspace.shared.open([url], withApplicationAt: app, configuration: how); opened(url)
  }
  /// The same app can be installed twice (WhatsApp and WhatsApp 2): take the one that is running, else the one used last.
  static func copy(_ url: URL) -> URL {
    guard let id = Bundle(url: url)?.bundleIdentifier else { return url }
    if let r = NSWorkspace.shared.runningApplications.first(where: { $0.bundleIdentifier == id })?.bundleURL { return r }
    return lastUsed(NSWorkspace.shared.urlsForApplications(withBundleIdentifier: id)) ?? url
  }
  nonisolated static func used(_ u: URL) -> Date { MDItemCreateWithURL(nil, u as CFURL).flatMap { MDItemCopyAttribute($0, kMDItemLastUsedDate) ?? MDItemCopyAttribute($0, kMDItemFSContentChangeDate) } as? Date ?? .distantPast }
  nonisolated static func lastUsed(_ all: [URL]) -> URL? { all.max { used($0) < used($1) } }

  func quit(_ n: String) async -> Bool {
    guard let a = visible.first(where: { name($0) == n }) else { return true } // already gone
    a.terminate() // like Cmd+Q: the app may still ask to save
    for _ in 0..<15 { if a.isTerminated { return true }; try? await Task.sleep(for: .milliseconds(200)) }
    return a.isTerminated
  }

  func turn(_ o: Order) async throws -> Int {
    switch o { case .volume, .mute, .brightness, .wifi, .bluetooth, .battery: turned(); default: break }
    switch o {
    case .volume(let l): let now = try sound(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(0)); let to = Self.level(l, Double(now)); _ = try sound(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, Float32(0), set: Float32(to)); if to > 0 { _ = try? sound(kAudioDevicePropertyMute, UInt32(0), set: 0) }; return Int((to * 100).rounded())
    case .mute(let on): _ = try sound(kAudioDevicePropertyMute, UInt32(0), set: on ? 1 : 0)
    case .brightness(let l):
      var now: Float = 0
      guard let get = Self.function(Self.display, "DisplayServicesGetBrightness", (@convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32).self), let set = Self.function(Self.display, "DisplayServicesSetBrightness", (@convention(c) (CGDirectDisplayID, Float) -> Int32).self),
        get(CGMainDisplayID(), &now) == 0 else { throw Cannot(en: "I can't change this screen's brightness.", hi: "इस screen की brightness मैं नहीं बदल सकता।") }
      let to = max(0.05, Self.level(l, Double(now))) // never a black screen
      _ = set(CGMainDisplayID(), Float(to)); return Int((to * 100).rounded())
    case .dark(let on):
      guard let set = Self.function(Self.sky, "SLSSetAppearanceThemeLegacy", (@convention(c) (Bool) -> Void).self) else { throw Cannot(en: "I couldn't change the look of the Mac.", hi: "Mac का look बदल नहीं पाया।") }
      set(on)
    case .wifi(let on):
      let ports = await run("/usr/sbin/networksetup", ["-listallhardwareports"]).out
      guard let dev = ports.firstMatch(of: #/Hardware Port: Wi-Fi\s*\nDevice: (\S+)/#)?.1, await run("/usr/sbin/networksetup", ["-setairportpower", String(dev), on ? "on" : "off"]).ok else { throw Cannot(en: "I couldn't switch the Wi-Fi.", hi: "Wi-Fi बदल नहीं पाया।") }
    case .bluetooth(let on):
      guard let set = Self.function("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", "IOBluetoothPreferenceSetControllerPowerState", (@convention(c) (Int32) -> Void).self), let get = Self.function("/System/Library/Frameworks/IOBluetooth.framework/IOBluetooth", "IOBluetoothPreferenceGetControllerPowerState", (@convention(c) () -> Int32).self) else { throw Cannot(en: "I couldn't switch Bluetooth.", hi: "Bluetooth बदल नहीं पाया।") }
      set(on ? 1 : 0)
      for _ in 0..<20 { if (get() == 1) == on { return 0 }; try await Task.sleep(for: .milliseconds(150)) }
      throw Cannot(en: "Bluetooth didn't change. Try it in Control Center.", hi: "Bluetooth बदला नहीं। Control Center से कर ले।")
    case .media(let m):
      let code: Int32 = switch m { case .play: 0; case .pause: 1; case .next: 4; case .previous: 5 }
let nothing = Cannot(en: "Nothing is playing that I can control.", hi: "कुछ चल नहीं रहा जो मैं control कर सकूँ।")
      guard let send = Self.function("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", "MRMediaRemoteSendCommand", (@convention(c) (Int32, CFDictionary?) -> Bool).self), await playing() != nil, send(code, nil) else { throw nothing }
      guard m == .play || m == .pause else { break }
      for _ in 0..<6 { try await Task.sleep(for: .milliseconds(250)); if await playing() == (m == .play) { return 0 } } // the command always says yes, so look
      throw Cannot(en: m == .play ? "It didn't start playing." : "It's still playing. That app doesn't listen to me.", hi: m == .play ? "चला नहीं।" : "अभी भी चल रहा है। वो app मेरी सुनता नहीं।")
    case .screenshot:
      guard CGPreflightScreenCaptureAccess() || CGRequestScreenCaptureAccess() else { throw Cannot(en: "I need Screen Recording for that. Turn Ultron on in System Settings, Privacy & Security, Screen Recording.", hi: "इसके लिए Screen Recording चाहिए। System Settings, Privacy & Security, Screen Recording में Ultron को on कर दे।") }
      let f = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day().dateTimeSeparator(.space).time(includingFractionalSeconds: false)).replacingOccurrences(of: ":", with: ".")
      let file = Self.shots.appending(path: "Screenshot \(f).png")
      guard await run("/usr/sbin/screencapture", ["-x", file.path]).ok, FileManager.default.fileExists(atPath: file.path) else { throw Cannot(en: "The screenshot didn't work.", hi: "Screenshot हुआ नहीं।") }
    case .battery:
      let all = IOPSCopyPowerSourcesInfo().takeRetainedValue(), list = IOPSCopyPowerSourcesList(all).takeRetainedValue() as [CFTypeRef]
      guard let d = list.first.flatMap({ IOPSGetPowerSourceDescription(all, $0)?.takeUnretainedValue() as? [String: Any] }), let now = d[kIOPSCurrentCapacityKey] as? Int else { throw Cannot(en: "This Mac has no battery I can read.", hi: "Battery पढ़ नहीं पाया।") }
      return d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue ? -now : now // below zero: plugged in
    case .lock: later { Self.function("/System/Library/PrivateFrameworks/login.framework/login", "SACLockScreenImmediate", (@convention(c) () -> Int32).self).map { _ = $0() } }
    case .sleep: later { [self] in _ = await run("/usr/bin/pmset", ["sleepnow"]) }
    case .restart, .shutDown: later { [self] in _ = await run("/usr/bin/osascript", ["-e", "tell application \"System Events\" to \(o == .restart ? "restart" : "shut down")"]) }
    default: break
    }
    return 0
  }
  /// Is music or a video playing? nil when no app has any. macOS tells this only to its own tools, so one of them is asked.
  private func playing() async -> Bool? {
    let r = await run("/usr/bin/osascript", ["-l", "JavaScript", "-e", "ObjC.import('Foundation'); $.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load; const R = $.NSClassFromString('MRNowPlayingRequest'); const p = R.localNowPlayingPlayerPath; p.isNil() || p.client.isNil() ? 'none' : String(R.localIsPlaying)"])
    return r.out.contains("true") ? true : r.out.contains("false") ? false : nil
  }
  /// After he has finished speaking.
  private func later(_ act: @escaping @MainActor () async -> Void) { Task { try? await Task.sleep(for: .seconds(2.5)); await act() } }
  static func level(_ l: Level, _ now: Double) -> Double { switch l { case .to(let n): min(1, max(0, Double(n) / 100)); case .by(let n): min(1, max(0, now + Double(n) / 100)) } }

  private func sound<T>(_ what: AudioObjectPropertySelector, _ empty: T, set: T? = nil) throws -> T {
    var dev = AudioDeviceID(0), size = UInt32(MemoryLayout<AudioDeviceID>.size), at = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyDefaultOutputDevice, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &at, 0, nil, &size, &dev)
    at = AudioObjectPropertyAddress(mSelector: what, mScope: kAudioDevicePropertyScopeOutput, mElement: kAudioObjectPropertyElementMain); size = UInt32(MemoryLayout<T>.size)
    var v = set ?? empty
    guard (set == nil ? AudioObjectGetPropertyData(dev, &at, 0, nil, &size, &v) : AudioObjectSetPropertyData(dev, &at, 0, nil, size, &v)) == noErr else { throw Cannot(en: "This speaker's volume can't be changed from the Mac.", hi: "इस speaker की volume Mac से नहीं बदलती।") }
    return v
  }

  private static var shots: URL { (UserDefaults(suiteName: "com.apple.screencapture")?.string(forKey: "location")).map { URL(fileURLWithPath: ($0 as NSString).expandingTildeInPath) } ?? URL.desktopDirectory }
  func newest(screenshot: Bool) async -> URL? {
    if screenshot, let hit = Self.lastUsed(await spotlight("kMDItemIsScreenCapture == 1")) { return hit }
    let all = (try? FileManager.default.contentsOfDirectory(at: screenshot ? Self.shots : .downloadsDirectory, includingPropertiesForKeys: [.addedToDirectoryDateKey], options: .skipsHiddenFiles)) ?? []
    func added(_ u: URL) -> Date { (try? u.resourceValues(forKeys: [.addedToDirectoryDateKey]))?.addedToDirectoryDate ?? .distantPast }
    return all.filter { !["crdownload", "download", "part"].contains($0.pathExtension) && (!screenshot || $0.lastPathComponent.hasPrefix("Screen")) }.max { added($0) < added($1) }
  }
  /// By name, through Spotlight. Newest first, without the insides of code projects and apps.
  func find(_ name: String) async throws -> [URL] {
    // macOS hides what is in these from Spotlight, without a word, until you allow them: looking inside makes it ask.
    let shut = [URL.downloadsDirectory, .documentsDirectory, .desktopDirectory].filter { (try? FileManager.default.contentsOfDirectory(atPath: $0.path)) == nil }.map(\.lastPathComponent)
    var words = name.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init), folder = false
    words.removeAll { w in if ["folder", "folders"].contains(w) { folder = true }; return ["folder", "folders", "file", "files", "document", "documents", "photo", "photos", "image", "images", "picture", "pictures", "pic", "video", "videos", "ka", "ki", "ke", "wala", "wali", "of", "the", "my", "mera", "meri", "presentation", "spreadsheet", "excel"].contains(w) }
    guard !words.isEmpty else { return [] }
    let hits = await spotlight(words.map { "kMDItemFSName == \"*\($0)*\"cd" }.joined(separator: " && ") + (folder ? " && kMDItemContentType == \"public.folder\"" : ""))
    if hits.isEmpty, !shut.isEmpty { throw Cannot(en: "I'm not allowed to look in \(shut.joined(separator: ", ")). Turn it on for Ultron in System Settings, Privacy & Security, Files & Folders.", hi: "मुझे \(shut.joined(separator: ", ")) देखने की permission नहीं है। System Settings, Privacy & Security, Files & Folders में Ultron को on कर दे।") }
    return hits.map { ($0, Self.used($0)) }.sorted { $0.1 > $1.1 }.map(\.0)
  }
  private func spotlight(_ query: String) async -> [URL] {
    let lines = await run("/usr/bin/mdfind", ["-onlyin", NSHomeDirectory(), query]).out.split(separator: "\n")
    return Array(lines.lazy.filter { p in !p.contains(#/\/Library\/|\/node_modules\/|\/\.|\.app\/|\.xcodeproj|\/build\/|\/dist\/|\/site-packages\//#) }.prefix(200).map { URL(fileURLWithPath: String($0)) })
  }
  func run(_ tool: String, _ args: [String]) async -> (ok: Bool, out: String) {
    await Task.detached {
      let p = Process(), pipe = Pipe(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.standardOutput = pipe; p.standardError = FileHandle.nullDevice
      guard (try? p.run()) != nil else { return (false, "") }
      let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); return (p.terminationStatus == 0, String(decoding: d, as: UTF8.self))
    }.value
  }

  func fetch(_ url: URL) async throws -> Data {
    var r = URLRequest(url: url, timeoutInterval: 8); r.setValue("Mozilla/5.0 (Macintosh)", forHTTPHeaderField: "User-Agent"); r.setValue("en-IN,en", forHTTPHeaderField: "Accept-Language")
    guard let (d, a) = try? await Self.net.data(for: r), (a as? HTTPURLResponse)?.statusCode == 200 else { throw Cannot(en: "I couldn't reach the internet for that. Everything else still works.", hi: "Internet तक पहुँच नहीं पाया। बाकी सब चल रहा है।") }
    return d
  }
  /// Tavily: 1,000 searches a month for nothing. Only the search words go there. The key is read from a file only you can open (./searchkey.sh).
  func search(_ query: String, fresh: Bool) async -> [String]? {
    guard let key = try? String(contentsOf: .applicationSupportDirectory.appending(path: "Jarvis/search.key"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines), !key.isEmpty else { return nil }
    var r = URLRequest(url: URL(string: "https://api.tavily.com/search")!, timeoutInterval: 8); r.httpMethod = "POST"
    r.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization"); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
    var ask: [String: Any] = ["query": query, "max_results": 6, "search_depth": "basic", "include_published_date": true]; if fresh { ask["time_range"] = "week" }
    r.httpBody = try? JSONSerialization.data(withJSONObject: ask)
    guard let (d, a) = try? await Self.net.data(for: r), let code = (a as? HTTPURLResponse)?.statusCode else { return nil }
    if code != 200 { print("search: answered \(code)"); return nil }
    return Web.results(d)
  }
  private static let net = URLSession(configuration: .ephemeral) // keeps no cookies and no history
}
