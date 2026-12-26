import CryptoKit
import Foundation

/// One thing that is wrong. A leaked key is never in here, only where it is: the scanner hides it before Ultron sees anything.
struct Risk: Sendable, Equatable {
  enum Kind: String, Sendable { case key, package, mac }
  var kind: Kind, level: Double, project: String, what: (en: String, hi: String), why: (en: String, hi: String), fix: (en: String, hi: String), link: String, mark: String
  static func == (a: Risk, b: Risk) -> Bool { a.mark == b.mark }
}

@MainActor protocol Sentry: AnyObject {
  /// Your own projects: git folders with commits by you.
  func projects() async -> [String: URL]
  /// broken: a scanner that could not do its work, in words. Never counted as safe.
  func check(_ name: String, _ dir: URL) async -> (risks: [Risk], broken: String?)
  func mac() async -> [Risk]
}

/// What the scanners write, read into risks. Apart from the running, so that it can be tested.
enum Report {
  struct Leak: Decodable { var RuleID: String, Description: String, StartLine: Int, StartColumn: Int?, File: String, Commit: String, Date: String, Fingerprint: String }
  struct Osv: Decodable {
    struct Result: Decodable { var source: Source, packages: [Package] }
    struct Source: Decodable { var path: String }
    struct Name: Decodable { var name: String, version: String, ecosystem: String }
    struct Group: Decodable { var ids: [String], max_severity: String? }
    struct Package: Decodable { var package: Name, dependency_groups: [String]?, groups: [Group]?, vulnerabilities: [Hole]? }
    struct Hole: Decodable { var id: String, summary: String?, affected: [Affected]? }
    struct Affected: Decodable { var package: Name2?, ranges: [Range]? }
    struct Name2: Decodable { var name: String }
    struct Range: Decodable { var events: [[String: String]] }
    var results: [Result]?
  }

  /// home: the page of the repository, when it has one. here: whether the file is still there.
  static func leaks(_ json: Data, _ project: String, _ dir: URL, home: String?, here: (String) -> Bool) -> [Risk]? {
    guard let all = try? JSONDecoder().decode([Leak].self, from: json) else { return nil }
    var seen = Set<String>()
    return all.filter { seen.insert($0.File + $0.RuleID).inserted }.map { l in
      let sure = !l.RuleID.contains("generic"), practice = l.File.lowercased().contains(#/(?:^|\/|[._-])(?:tests?|specs?|examples?|samples?|fixtures?|mocks?|docs?|demo)(?:$|\/|[._-])|\.md$/#), packed = (l.StartColumn ?? 0) > 400 || l.File.contains(#/(?:^|\/)(?:vendor|dist|build|node_modules)\/|\.min\.js$/#), file = (l.File as NSString).lastPathComponent, now = here(l.File)
      let name = l.RuleID.replacing(#/-(?:pat|token|key|api-key|access-token|secret)$/#, with: "").replacingOccurrences(of: "-", with: " ").capitalized.replacingOccurrences(of: "Github", with: "GitHub").replacingOccurrences(of: "Aws", with: "AWS").replacingOccurrences(of: "Gcp", with: "Google Cloud")
      let thing = sure ? "\(name.contains(#/^[AEIOU]/#) ? "an" : "a") \(name) key" : "something that looks like a key"
      return Risk(kind: .key, level: (sure ? (home == nil ? 8 : 9.5) : 6) - (practice ? 3 : 0) - (packed && !sure ? 4 : 0), project: project,
        what: ("\(thing) in \(file), line \(l.StartLine)\(now ? "" : ", in an old version")", "\(file) की line \(l.StartLine) में \(sure ? "\(name) key" : "key जैसा कुछ")\(now ? "" : ", पुराने version में")"),
        why: ("Anyone who can see this code can use it.\(now ? "" : " The file is gone now, but git keeps every old version.")\(practice ? " It's in a test or example file, so it may be a fake one." : packed ? " It's inside a packed library file, so it's most likely a false alarm." : sure ? "" : " It may be a false alarm; have a look.")", "जो भी यह code देख सकता है वो इसे use कर सकता है।\(now ? "" : " File हट चुकी है, पर git पुराने version रखता है।")\(practice ? " Test या example file में है, तो नकली भी हो सकती है।" : packed ? " किसी packed library file के अंदर है, तो शायद गलत alarm है।" : sure ? "" : " गलत alarm भी हो सकता है, एक बार देख ले।")"),
        fix: ("Make a new key where you got it, and switch the old one off. Deleting the line is not enough. Keep the new one in a .env file that git ignores.", "जहाँ से key ली थी वहाँ नई बना और पुरानी बंद कर दे। सिर्फ़ line हटाना काफ़ी नहीं है। नई को .env file में रख, जो git में न जाए।"),
        link: now ? dir.appending(path: l.File).absoluteString : home.map { "\($0)/commit/\(l.Commit)" } ?? dir.absoluteString, mark: stamp(project + l.Fingerprint))
    }
  }

  static func packages(_ json: Data, _ project: String) -> [Risk]? {
    guard let o = try? JSONDecoder().decode(Osv.self, from: json) else { return nil }
    var out: [String: Risk] = [:]
    for r in o.results ?? [] { for p in r.packages {
      let holes = p.vulnerabilities ?? [], n = p.package, worst = (p.groups ?? []).compactMap { Double($0.max_severity ?? "") }.max() ?? 5, dev = p.dependency_groups?.contains { ["dev", "test"].contains($0) } == true
      guard !holes.isEmpty else { continue }
      // The version that closes all of them: for each hole the nearest fix above yours, then the highest of those.
      let fixes = holes.map { h in (h.affected ?? []).filter { $0.package?.name == n.name }.flatMap { $0.ranges ?? [] }.flatMap(\.events).compactMap { $0["fixed"] }.filter { newer($0, than: n.version) }.min { newer($1, than: $0) } }, to = fixes.contains(nil) ? nil : fixes.compactMap { $0 }.max { newer($1, than: $0) }
      let top = holes.first { h in p.groups?.first { Double($0.max_severity ?? "") == worst }?.ids.contains(h.id) == true } ?? holes[0], k = p.groups?.count ?? holes.count
      let how = to.map { v in ["npm": "npm install \(n.name)@\(v)", "PyPI": "pip install \(n.name)==\(v)", "Go": "go get \(n.name)@v\(v)", "crates.io": "cargo update -p \(n.name)"][n.ecosystem].map { "Update it to \(v): \($0)" } ?? "Update it to \(v)." }
      let risk = Risk(kind: .package, level: worst - (dev ? 3 : 0), project: project,
        what: ("\(n.name) \(n.version) has \(k) known hole\(k == 1 ? "" : "s")", "\(n.name) \(n.version) में \(k) known hole\(k == 1 ? " है" : "s हैं")"),
        why: ("The worst: \(top.summary ?? top.id).\(dev ? " It's only used while developing, so it's less urgent." : "")", "सबसे बुरा: \(top.summary ?? top.id)।\(dev ? " यह सिर्फ़ develop करते time use होता है, तो जल्दी नहीं है।" : "")"),
        fix: (how ?? "There's no fixed version for all of it yet. Look for another package, or watch for an update.", to.map { "इसे \($0) पर update कर दे।" } ?? "इसका पूरा fix अभी नहीं आया। कोई दूसरा package देख, या update का wait कर।"),
        link: "https://osv.dev/vulnerability/\(top.id)", mark: stamp(project + n.name + n.version + "\(k)"))
      if (out[n.name]?.level ?? -1) < risk.level { out[n.name] = risk }
    } }
    return Array(out.values)
  }
  static func newer(_ a: String, than b: String) -> Bool {
    func parts(_ v: String) -> [Int] { v.split(separator: "-")[0].split(separator: ".").map { Int($0.filter(\.isNumber)) ?? 0 } }
    guard !a.isEmpty, !b.isEmpty else { return false }; let x = parts(a), y = parts(b)
    for i in 0..<max(x.count, y.count) { let p = i < x.count ? x[i] : 0, q = i < y.count ? y[i] : 0; if p != q { return p > q } }; return false
  }
  static func stamp(_ s: String) -> String { SHA256.hash(data: Data(s.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined() }
}

@MainActor final class MacSentry: Sentry {
  private static let home = URL.applicationSupportDirectory.appending(path: "Jarvis")
  /// Runs at low priority and is stopped after two minutes.
  private nonisolated static func run(_ tool: String, _ args: [String], in dir: URL? = nil) async -> (code: Int32, out: Data, err: String) {
    await Task.detached(priority: .utility) {
      let p = Process(), pipe = Pipe(), log = URL.temporaryDirectory.appending(path: "jarvis-\(UUID().uuidString)"); FileManager.default.createFile(atPath: log.path, contents: nil); defer { try? FileManager.default.removeItem(at: log) }
      p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.currentDirectoryURL = dir; p.standardOutput = pipe; p.standardError = try? FileHandle(forWritingTo: log); p.standardInput = FileHandle.nullDevice; p.qualityOfService = .utility
      guard (try? p.run()) != nil else { return (-1, Data(), "") }
      let limit = DispatchWorkItem { if p.isRunning { p.terminate() } }; DispatchQueue.global().asyncAfter(deadline: .now() + 120, execute: limit)
      let d = pipe.fileHandleForReading.readDataToEndOfFile(); p.waitUntilExit(); limit.cancel(); return (p.terminationReason == .exit ? p.terminationStatus : -2, d, (try? String(contentsOf: log, encoding: .utf8)) ?? "")
    }.value
  }
  private nonisolated static func git(_ dir: URL, _ args: String...) async -> String { String(decoding: await run("/usr/bin/git", ["-C", dir.path] + args).out, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines) }

  func projects() async -> [String: URL] {
    let found = await Task.detached { () -> [URL] in
      var out: [URL] = []; let fm = FileManager.default, h = URL.homeDirectory
      func walk(_ d: URL, _ deep: Int) {
        if fm.fileExists(atPath: d.appending(path: ".git").path) { out.append(d); return }
        guard deep > 0, let all = try? fm.contentsOfDirectory(at: d, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: .skipsHiddenFiles) else { return }
        for u in all where !["node_modules", "Library", "Applications", "Pictures", "Music", "Movies", "Public"].contains(u.lastPathComponent) { let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]); if v?.isDirectory == true, v?.isSymbolicLink != true { walk(u, deep - 1) } }
      }
      walk(h, 4); return out
    }.value
    let me = await Self.git(.homeDirectory, "config", "--global", "user.email")
    return await withTaskGroup(of: (String, URL)?.self) { g in
      for d in found { g.addTask { let mail = await Self.git(d, "config", "user.email"), who = mail.isEmpty ? me : mail; guard !who.isEmpty, await !Self.git(d, "log", "--all", "-1", "--fixed-strings", "--author=" + who, "--format=%h").isEmpty else { return nil }; return (d.lastPathComponent, d) } }
      return await g.reduce(into: [:]) { if let (n, u) = $1 { $0[$0[n] == nil ? n : u.deletingLastPathComponent().lastPathComponent + "/" + n] = u } }
    }
  }

  func check(_ name: String, _ dir: URL) async -> (risks: [Risk], broken: String?) {
    let keys = Self.home.appending(path: "gitleaks").path, osv = Self.home.appending(path: "osv-scanner").path
    guard FileManager.default.isExecutableFile(atPath: keys), FileManager.default.isExecutableFile(atPath: osv) else { return ([], "the scanners are not there; run setup.sh once") }
    let from = await Self.git(dir, "remote", "get-url", "origin"), home = from.firstMatch(of: #/github\.com[:\/]([\w.-]+\/[\w.-]+?)(?:\.git)?$/#).map { "https://github.com/\($0.1)" }
    async let a = Self.run(keys, ["git", "--no-banner", "--redact", "--exit-code", "0", "--log-level", "error", "--report-format", "json", "--report-path", "-", "."], in: dir)
    async let b = Self.run(osv, ["scan", "source", "--recursive", "--format", "json", "--verbosity", "error", "--no-resolve", "--no-call-analysis", "go", "--no-call-analysis", "rust", "."], in: dir)
    let l = await a, o = await b; var risks: [Risk] = [], broken: [String] = []
    // It can stop halfway (a damaged repository) and still say 0: whatever it complained about means "not checked".
    let whole = l.code == 0 && !l.err.contains("ERR"); if !whole { broken.append(l.err.contains("unable to read") ? "a part of its history is damaged, so not everything could be searched for keys" : "the search for leaked keys") }
    if l.code == 0, let r = Report.leaks(l.out, name, dir, home: home, here: { FileManager.default.fileExists(atPath: dir.appending(path: $0).path) }) { risks += r } else if whole { broken.append("the search for leaked keys") }
    // 0: clean, 1: found something, 128: a project without packages.
    if o.code == 128 {} else if [0, 1].contains(o.code), let r = Report.packages(o.out, name) { risks += r } else { broken.append("the package check") }
    return (risks.sorted { $0.level > $1.level }, broken.isEmpty ? nil : broken.joined(separator: " and "))
  }

  func mac() async -> [Risk] {
    func ask(_ t: String, _ a: String...) async -> String { String(decoding: await Self.run(t, a).out, as: UTF8.self) }
    func risk(_ id: String, _ level: Double, _ what: (String, String), _ why: (String, String), _ fix: (String, String), _ pane: String) -> Risk { Risk(kind: .mac, level: level, project: "Mac", what: what, why: why, fix: fix, link: "x-apple.systempreferences:" + pane, mark: "mac-" + id) }
    var out: [Risk] = []
    if await ask("/usr/bin/fdesetup", "status").contains("FileVault is Off") { out.append(risk("disk", 8, ("disk encryption is off", "disk encryption बंद है"), ("Someone who takes your Mac can read everything on it.", "Mac किसी के हाथ लगा तो वो सब कुछ पढ़ सकता है।"), ("Turn on FileVault in System Settings, Privacy & Security. Keep the recovery key somewhere safe.", "System Settings, Privacy & Security में FileVault on कर। Recovery key संभाल के रख।"), "com.apple.preference.security?FileVault")) }
    if await ask("/usr/libexec/ApplicationFirewall/socketfilterfw", "--getglobalstate").contains("disabled") { out.append(risk("firewall", 5, ("the firewall is off", "firewall बंद है"), ("On shared Wi-Fi, like in a hostel or a cafe, other people can reach programs that are listening on your Mac.", "Hostel या cafe जैसे shared Wi-Fi पर दूसरे लोग तेरे Mac के खुले programs तक पहुँच सकते हैं।"), ("Turn it on in System Settings, Network, Firewall. It takes one click.", "System Settings, Network, Firewall में on कर दे। एक click का काम है।"), "com.apple.Network-Settings.extension?Firewall")) }
    if await ask("/usr/bin/csrutil", "status").contains("status: disabled") { out.append(risk("sip", 9, ("System Integrity Protection is off", "System Integrity Protection बंद है"), ("Bad software could change macOS itself.", "कोई खराब software macOS को ही बदल सकता है।"), ("Start in recovery mode and run csrutil enable.", "Recovery mode में जाकर csrutil enable चला।"), "com.apple.preference.security")) }
    if await ask("/usr/sbin/spctl", "--status").contains("disabled") { out.append(risk("apps", 7, ("apps are not checked before they open", "apps खुलने से पहले check नहीं हो रहे"), ("Gatekeeper is off, so a harmful download opens without a warning.", "Gatekeeper बंद है, तो खराब download बिना warning खुल जाएगा।"), ("Turn it back on in System Settings, Privacy & Security.", "System Settings, Privacy & Security में वापस on कर।"), "com.apple.preference.security")) }
    if UserDefaults(suiteName: "/Library/Preferences/com.apple.SoftwareUpdate")?.object(forKey: "CriticalUpdateInstall") as? Bool == false { out.append(risk("updates", 6, ("security updates don't install by themselves", "security updates अपने आप install नहीं होते"), ("Known holes stay open until you update by hand.", "जब तक खुद update नहीं करेगा, holes खुले रहेंगे।"), ("Turn it on in System Settings, General, Software Update, Automatic Updates.", "System Settings, General, Software Update, Automatic Updates में on कर।"), "com.apple.Software-Update-Settings.extension")) }
    return out.sorted { $0.level > $1.level }
  }
}

enum GuardAsk: Equatable { case all, mac, project(String), watch(Bool)
  /// "is my code safe", "check payday for security", "mera Mac safe hai kya", "guard mode on". names: your projects.
  static func read(_ said: String, _ names: [String]) -> GuardAsk? {
    let low = said.lowercased(), words = low.split(whereSeparator: { !$0.isLetter && !$0.isNumber && !"-_.".contains($0) }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".-")) }, line = " " + words.joined(separator: " ") + " "
    func has(_ p: String) -> Bool { line.range(of: " (?:\(p)) ", options: .regularExpression) != nil }
    if has("ultron mode|guard mode|security mode") || has("watch my (?:code|projects?|repos?)") { return .watch(!has("off|stop|band|bandh|disable|hata|hatao")) }
    let theme = has("security|secure|safe|surakshit|vulnerab\\w+|vulnerabilit\\w+|hacked|leaks?|leaked|holes?|unsafe|api keys?|secrets?"), scan = has("scan|audit")
    guard theme || scan, !has("search|google|drink|eat|food|love|relationship|travel|safe (?:to|journey|trip|side)|be safe|stay safe|feel|social security|guard|job|jobs|course|exam") else { return nil }
    let known = names.filter { let k = $0.lowercased(); return words.contains(k) || line.contains(" " + k.replacingOccurrences(of: "-", with: " ") + " ") || line.contains(" " + (k.split(separator: "/").last ?? "") + " ") }.max { $0.count < $1.count }
    if let known { return .project(known) }
    if has("mac|macbook|laptop|computer|system") { return .mac }
    if has("code|codebase|code base|projects?|repos?|repository|repositories|apps?|website|everything|sab|keys?|packages?") { return .all }
    return scan && has("my|mera|mere|please|do|run|karo|kar") ? .all : nil
  }
}
