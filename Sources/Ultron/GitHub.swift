import Foundation

/// Your GitHub, looked at through GitHub's own command line tool (gh). He only ever reads: there is no call in here that changes anything.
@MainActor protocol Octo: AnyObject {
  /// nil: the tool is not there. false: not signed in.
  func signedIn() async -> Bool?
  /// Signs in on GitHub's own page. `code` gets the short code to type there; he never sees a password.
  func signIn(_ code: @escaping @MainActor (String) -> Void) async -> Bool
  func everything() async throws -> Hub
  func repo(_ full: String) async throws -> Hub.Repo
}

private struct Whole<U: Decodable>: Decodable { var data: U }
struct Hub: Decodable, Sendable {
  struct Count: Decodable, Sendable { var totalCount: Int }
  struct Person: Decodable, Sendable { var login: String? ; var name: String? }
  struct Place: Decodable, Sendable { var name: String, nameWithOwner: String }
  struct Item: Decodable, Sendable { var number: Int, title: String, url: String, createdAt: Date, author: Person?, repository: Place? }
  struct Items: Decodable, Sendable { var totalCount: Int, nodes: [Item]? }
  struct Found: Decodable, Sendable { var issueCount: Int, nodes: [Item] }
  struct Rollup: Decodable, Sendable { var state: String }
  struct Commit: Decodable, Sendable { var messageHeadline: String?, committedDate: Date?, url: String?, author: Person?, statusCheckRollup: Rollup?, history: History? }
  struct History: Decodable, Sendable { var nodes: [Commit] }
  struct Branch: Decodable, Sendable { var target: Commit? }
  struct Release: Decodable, Sendable { var tagName: String, publishedAt: Date? }
  struct Repo: Decodable, Sendable { var name: String, nameWithOwner: String, url: String, pushedAt: Date?, stargazerCount: Int, issues: Items, pullRequests: Items, latestRelease: Release?, defaultBranchRef: Branch? }
  struct Repos: Decodable, Sendable { var totalCount: Int, nodes: [Repo] }
  struct Day: Decodable, Sendable { var date: String, contributionCount: Int }
  struct Week: Decodable, Sendable { var contributionDays: [Day] }
  struct Calendar: Decodable, Sendable { var weeks: [Week] }
  struct Year: Decodable, Sendable { var contributionCalendar: Calendar }
  struct ByRepo: Decodable, Sendable { var repository: Place, contributions: Count }
  struct Today: Decodable, Sendable { var commitContributionsByRepository: [ByRepo] }
  struct Viewer: Decodable, Sendable { var login: String, repositories: Repos, contributionsCollection: Year, today: Today }
  var viewer: Viewer, mine: Found, assigned: Found, pulls: Found, review: Found
  struct Notice: Decodable, Sendable { var title: String, repo: String }
  var notices: [Notice]?

  static func read<T: Decodable>(_ d: Data, _: T.Type) throws -> T {
    let j = JSONDecoder(); j.dateDecodingStrategy = .iso8601; return try j.decode(Whole<T>.self, from: d).data
  }
}

@MainActor final class MacOcto: Octo {
  private let hands: MacHands
  init(_ h: MacHands) { hands = h }
  private var tool: String? { ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", URL.applicationSupportDirectory.appending(path: "Jarvis/gh").path].first(where: FileManager.default.isExecutableFile) }
  func signedIn() async -> Bool? { guard let tool else { return nil }; return await hands.run(tool, ["auth", "token", "--hostname", "github.com"]).ok }

  func signIn(_ code: @escaping @MainActor (String) -> Void) async -> Bool {
    guard let tool else { return false }
    let p = Process(), pipe = Pipe(); p.executableURL = URL(fileURLWithPath: tool); p.arguments = ["auth", "login", "--hostname", "github.com", "--git-protocol", "https", "--web", "--skip-ssh-key"]
    p.standardInput = FileHandle.nullDevice; p.standardOutput = pipe; p.standardError = pipe; p.environment = ProcessInfo.processInfo.environment.merging(["NO_COLOR": "1", "GH_BROWSER": "/usr/bin/true"]) { $1 } // he opens the page himself, once the code is on screen
    pipe.fileHandleForReading.readabilityHandler = { h in
      let t = String(decoding: h.availableData, as: UTF8.self); if t.isEmpty { h.readabilityHandler = nil }
      if let m = t.firstMatch(of: #/\b([A-Z0-9]{4}-[A-Z0-9]{4})\b/#) { let c = String(m.1); Task { @MainActor in code(c) } }
    }
    guard (try? p.run()) != nil else { return false }
    let limit = Task { try? await Task.sleep(for: .seconds(600)); if !Task.isCancelled, p.isRunning { p.terminate() } }
    await Task.detached { p.waitUntilExit() }.value; limit.cancel(); return p.terminationStatus == 0
  }

  private func ask(_ args: [String]) async throws -> Data {
    guard let tool else { throw Cannot(en: "GitHub's tool isn't on this Mac. Run setup.sh in Ultron's folder once.", hi: "GitHub का tool इस Mac पर नहीं है। Ultron के folder में setup.sh एक बार चला दे।") }
    let r = await hands.run(tool, ["api"] + args); guard r.ok else { throw Cannot(en: "GitHub didn't answer. Check the internet, or that you're still signed in.", hi: "GitHub ने जवाब नहीं दिया। Internet देख ले, या sign in टूट गया होगा।") }
    return Data(r.out.utf8)
  }
  private static let item = "number title url createdAt author { login } repository { name nameWithOwner }"
  func everything() async throws -> Hub {
    let day = Date().formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day()) // GitHub counts by the date alone; an hour of yesterday would bring all of yesterday
    let q = """
    { viewer { login
      repositories(first: 60, ownerAffiliations: [OWNER], orderBy: {field: PUSHED_AT, direction: DESC}) { totalCount nodes { name nameWithOwner url pushedAt stargazerCount issues(states: OPEN) { totalCount } pullRequests(states: OPEN) { totalCount } defaultBranchRef { target { ... on Commit { messageHeadline committedDate url statusCheckRollup { state } } } } } }
      contributionsCollection { contributionCalendar { weeks { contributionDays { date contributionCount } } } }
      today: contributionsCollection(from: "\(day)T00:00:00Z", to: "\(day)T23:59:59Z") { commitContributionsByRepository(maxRepositories: 5) { repository { name nameWithOwner } contributions { totalCount } } } }
      mine: search(query: "is:open is:issue archived:false user:@me sort:created-desc", type: ISSUE, first: 5) { issueCount nodes { ... on Issue { \(Self.item) } } }
      assigned: search(query: "is:open is:issue archived:false assignee:@me sort:updated-desc", type: ISSUE, first: 5) { issueCount nodes { ... on Issue { \(Self.item) } } }
      pulls: search(query: "is:open is:pr archived:false author:@me sort:updated-desc", type: ISSUE, first: 5) { issueCount nodes { ... on PullRequest { \(Self.item) } } }
      review: search(query: "is:open is:pr archived:false review-requested:@me", type: ISSUE, first: 5) { issueCount nodes { ... on PullRequest { \(Self.item) } } } }
    """
    async let all = ask(["graphql", "-f", "query=" + q]), bell = try? ask(["notifications", "--jq", "[.[] | {title: .subject.title, repo: .repository.name}]"])
    var h = try Hub.read(try await all, Hub.self); h.notices = (await bell).flatMap { try? JSONDecoder().decode([Hub.Notice].self, from: $0) }; return h
  }
  func repo(_ full: String) async throws -> Hub.Repo {
    let p = full.split(separator: "/").map(String.init); guard p.count == 2, full.wholeMatch(of: #/[\w.-]+\/[\w.-]+/#) != nil else { throw Cannot(en: "I need the repository's name.", hi: "Repository का नाम चाहिए।") }
    struct One: Decodable { var repository: Hub.Repo? }
    let list = "totalCount nodes { \(Self.item) }", q = """
    query($o: String!, $n: String!) { repository(owner: $o, name: $n) { name nameWithOwner url pushedAt stargazerCount latestRelease { tagName publishedAt }
      issues(first: 5, states: OPEN, orderBy: {field: CREATED_AT, direction: DESC}) { \(list) } pullRequests(first: 5, states: OPEN, orderBy: {field: CREATED_AT, direction: DESC}) { \(list) }
      defaultBranchRef { target { ... on Commit { messageHeadline committedDate url statusCheckRollup { state } history(first: 4) { nodes { messageHeadline committedDate url author { name } } } } } } } }
    """
    guard let r = try? Hub.read(try await ask(["graphql", "-f", "query=" + q, "-f", "o=" + p[0], "-f", "n=" + p[1]]), One.self).repository else { throw Cannot(en: "I can't find \(full) on GitHub, or I'm not allowed to see it.", hi: "\(full) GitHub पर नहीं मिला, या मुझे देखने की permission नहीं है।") }
    return r
  }
}

/// What you want to know about your GitHub.
enum HubAsk: String { case overview, issues, pulls, activity, commits, builds, stars, notices

  /// "what's the latest issue on jarvis", "GitHub ka kya haal hai". names: your repositories. nil when it is not about GitHub.
  static func read(_ said: String, _ names: [String]) -> (what: HubAsk, repo: String?)? {
    let low = said.lowercased().replacingOccurrences(of: "git hub", with: "github"), words = low.split(whereSeparator: { !$0.isLetter && !$0.isNumber && !"-_./".contains($0) }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ".,-/")) }
    func has(_ p: String) -> Bool { low.range(of: "(?<![\\w])(?:\(p))(?![\\w])", options: .regularExpression) != nil }
    // The site itself, or a search on it, is not a question about yours.
    if has("search|find|dhoondo|download|install|clone|push|pull (?:the|from|latest)|delete|create|make|banao|bana do") || has("open|kholo|khol do|khol de|khol|go to|launch") && !has("issues?|pull requests?|prs?|how many|kitn[ei]|any|koi") { return nil }
    let anchor = has("github|repos?|repository|repositories")
    let topic: HubAsk? = has("pull requests?|prs?|merge requests?") ? .pulls : has("issues?|bugs? report(?:ed|s)?") ? .issues : has("commits?|committed|pushed") ? .commits : has("builds?|ci|checks?(?= (?:pass|fail|status))|actions|tests? (?:pass|fail)\\w*|failing|broken|pipeline|workflows?") ? .builds : has("stars?|stargazers") ? .stars : has("notifications?") ? .notices
      : has("contributions?|activity|streak|usage|how much|kitna use|used|how active|kitna kaam|daily|every ?day|today'?s work") ? .activity : nil
    let whole = words.first { $0.wholeMatch(of: #/[\w.-]+\/[\w.-]+/#) != nil }
    let known = names.filter { n in let k = n.lowercased(); return words.contains(k) || " \(words.joined(separator: " ")) ".contains(" \(k.replacingOccurrences(of: "-", with: " ")) ") }.max { $0.count < $1.count }
    // "the payday repo", "repo called noah"
    let named = low.firstMatch(of: #/\b([\w.-]+) (?:repo|repository)\b/#).map { String($0.1) } ?? low.firstMatch(of: #/\b(?:repo|repository) (?:called |named )?([\w.-]+)/#).map { String($0.1) }
    let dull = Set("my the a this that github any all latest new every each which open mera mere meri mein ka ke ki ko particular private public is has are was with on in at for recent last other your first and how what me show check of se par pe hai status issues".split(separator: " ").map(String.init))
    let repo = whole ?? known ?? named.flatMap { dull.contains($0) ? nil : $0 }
    let asking = has("what|what's|whats|how|any|show|tell|check|latest|last|recent|new|status|update|updates|haal|happened|happening|hua|kya|kitn[aei]|koi|batao|bata|dikhao|dekh|dekho|list|open|give|read|do i have|are there|is|did|which|kaunsa|mere|my")
    if let topic, repo != nil || anchor || ([.issues, .pulls].contains(topic) && has("latest|open|how many|kitn[ei]|new|recent|naya|naye") && !has("issues? with|health|family")) { return asking || anchor ? (topic, repo) : nil }
    if topic == nil, anchor, asking { return (.overview, repo) }
    if topic == nil, known != nil || whole != nil, has("status|haal|update|updates") { return (.overview, repo) }
    return nil
  }
}

/// The answers, put together by code from GitHub's own numbers. No model is asked, so nothing can be made up.
extension Hub {
  struct Told { var shown: String, spoken: String, link: String }
  private static func ago(_ d: Date?, _ now: Date, _ en: Bool) -> String {
    guard let d else { return en ? "some time ago" : "कुछ time पहले" }; let m = max(0, Int(now.timeIntervalSince(d) / 60)), h = m / 60, days = h / 24
    if m < 60 { return en ? (m < 2 ? "just now" : "\(m) minutes ago") : (m < 2 ? "अभी" : "\(m) minute पहले") }
    if h < 24 { return en ? "\(h) hour\(h == 1 ? "" : "s") ago" : "\(h) घंटे पहले" }
    return en ? (days == 1 ? "yesterday" : "\(days) days ago") : (days == 1 ? "कल" : "\(days) दिन पहले")
  }
  private static func n(_ k: Int, _ one: String) -> String { "\(k == 0 ? "no" : "\(k)") \(one)\(k == 1 ? "" : "s")" }
  private static func line(_ i: Item, _ now: Date, _ en: Bool, repo: Bool) -> String { "\(repo ? (i.repository?.name ?? "") + " " : "")#\(i.number) \(i.title) (\(roman(ago(i.createdAt, now, en))))" }

  private static func list(_ all: [Item], _ count: Int, _ kind: String, _ place: String?, _ link: String, _ now: Date, _ en: Bool) -> Told {
    let where_ = place.map { en ? " on \($0)" : "\($0) पर " } ?? ""
    guard let f = all.first else { let t = en ? "No open \(kind)s\(where_)." : "\(where_)कोई open \(kind) नहीं है।"; return Told(shown: roman(t), spoken: t, link: link) }
    let head = en ? "\(count) open \(kind)\(count == 1 ? "" : "s")\(where_)." : "\(where_)\(count) open \(kind)\(count == 1 ? " है।" : "s हैं।")"
    let of = place == nil ? (f.repository?.name).map { en ? " on \($0)" : " \($0) पर" } ?? "" : "", by = f.author?.login.map { en ? ", by \($0)" : ", \($0) ने डाला" } ?? ""
    let last = en ? " The latest\(of): \(f.title), \(ago(f.createdAt, now, en))\(by)." : " सबसे नया\(of): \(f.title), \(ago(f.createdAt, now, en))\(by)।"
    return Told(shown: roman(head) + "\n" + all.prefix(4).map { "· " + line($0, now, en, repo: place == nil) }.joined(separator: "\n"), spoken: head + last, link: f.url)
  }
  private static func broken(_ s: String?) -> Bool { ["FAILURE", "ERROR"].contains(s ?? "") }
  private var days: [Day] { viewer.contributionsCollection.contributionCalendar.weeks.flatMap(\.contributionDays) }
  /// Days in a row with something done; a today that is still empty does not break it.
  var streak: Int { var d = days; if d.last?.contributionCount == 0 { d.removeLast() }; return d.reversed().prefix { $0.contributionCount > 0 }.count }

  func tell(_ what: HubAsk, _ lang: Lang, now: Date) -> Told {
    let en = lang == .english, me = "https://github.com/\(viewer.login)", repos = viewer.repositories.nodes, today = days.last?.contributionCount ?? 0, bad = repos.filter { Self.broken($0.defaultBranchRef?.target?.statusCheckRollup?.state) }
    func same(_ e: String, _ h: String, _ link: String) -> Told { let t = en ? e : h; return Told(shown: roman(t), spoken: t, link: link) }
    switch what {
    case .issues: return Self.list(mine.nodes, mine.issueCount, "issue", nil, "https://github.com/issues", now, en)
    case .pulls:
      var t = Self.list(pulls.nodes, pulls.issueCount, "pull request", nil, "https://github.com/pulls", now, en)
      if review.issueCount > 0 { let r = en ? "\(review.issueCount) waiting for your review. " : "\(review.issueCount) तेरे review का wait कर रहे हैं। "; t.shown = roman(r) + "\n" + t.shown; t.spoken = r + t.spoken }
      return t
    case .activity:
      let week = days.suffix(7).map(\.contributionCount).reduce(0, +), done = viewer.today.commitContributionsByRepository, by = done.map { d in "\(done.filter { $0.repository.name == d.repository.name }.count > 1 ? d.repository.nameWithOwner : d.repository.name) \(d.contributions.totalCount)" }.joined(separator: ", ")
      return same("\(today == 0 ? "Nothing yet today" : Self.n(today, "contribution") + " today")\(by.isEmpty ? "" : " (\(by))"). \(week) in the last 7 days, and a \(streak)-day streak.", "आज \(today) contributions\(by.isEmpty ? "" : " (\(by))")। पिछले 7 दिन में \(week), और \(streak) दिन की streak चल रही है।", me)
    case .commits:
      let r = repos.prefix(3); guard let f = r.first else { return same("No repositories yet.", "अभी कोई repository नहीं है।", me) }
      let t = f.defaultBranchRef?.target, h = en ? "Last push: \(f.name), \(Self.ago(f.pushedAt, now, en)): \(t?.messageHeadline ?? "")." : "Last push: \(f.name), \(Self.ago(f.pushedAt, now, en)): \(t?.messageHeadline ?? "")।"
      return Told(shown: r.map { "· \($0.name): \($0.defaultBranchRef?.target?.messageHeadline ?? "") (\(roman(Self.ago($0.pushedAt, now, en))))" }.joined(separator: "\n"), spoken: h, link: t?.url ?? f.url)
    case .builds: return bad.isEmpty ? same("No failing builds.", "कोई build fail नहीं है।", me) : same("Failing: \(bad.map(\.name).joined(separator: ", ")).", "\(bad.map(\.name).joined(separator: ", ")) की build fail है।", bad[0].url + "/actions")
    case .stars: let all = repos.map(\.stargazerCount).reduce(0, +), top = repos.max { $0.stargazerCount < $1.stargazerCount }; return same("\(Self.n(all, "star")) in all\(all > 0 ? ", most on \(top!.name) with \(top!.stargazerCount)" : "").", "कुल \(all) stars\(all > 0 ? ", सबसे ज़्यादा \(top!.name) पर, \(top!.stargazerCount)" : "")।", me + "?tab=repositories")
    case .notices:
      let all = notices ?? [], k = all.count; var t = same(k == 0 ? "No unread notifications." : "\(Self.n(k, "unread notification")).", k == 0 ? "कोई नया notification नहीं है।" : "\(k) नए notification हैं।", "https://github.com/notifications")
      if let f = all.first { t.shown += "\n" + all.prefix(4).map { "· \($0.repo): \($0.title)" }.joined(separator: "\n"); t.spoken += en ? " The newest is on \(f.repo): \(f.title)." : " सबसे नया \(f.repo) पर: \(f.title)।" }
      return t
    case .overview:
      var e: [String] = [], h: [String] = [] // what needs you comes first
      if !bad.isEmpty { let b = bad.prefix(3).map(\.name).joined(separator: ", "); e.append("The build is failing on \(b)."); h.append("\(b) की build fail है।") }
      if review.issueCount > 0 { e.append("\(Self.n(review.issueCount, "pull request")) waiting for your review."); h.append("\(review.issueCount) pull requests तेरे review का wait कर रहे हैं।") }
      if let f = mine.nodes.first { e.append("\(Self.n(mine.issueCount, "open issue")), the latest on \(f.repository?.name ?? "one"): \(f.title)."); h.append("\(mine.issueCount) open issues हैं, सबसे नया \(f.repository?.name ?? "") पर: \(f.title)।") } else { e.append("No open issues."); h.append("कोई open issue नहीं है।") }
      if pulls.issueCount > 0 { e.append("You have \(Self.n(pulls.issueCount, "pull request")) open."); h.append(pulls.issueCount == 1 ? "तेरा 1 pull request open है।" : "तेरे \(pulls.issueCount) pull requests open हैं।") }
      e.append(today == 0 ? "Nothing pushed yet today." : "\(Self.n(today, "contribution")) today."); h.append(today == 0 ? "आज अभी कुछ नहीं किया।" : "आज \(today) contributions।")
      if let f = repos.first { e.append("Last push: \(f.name), \(Self.ago(f.pushedAt, now, true))."); h.append("Last push \(f.name) पर, \(Self.ago(f.pushedAt, now, false))।") }
      if let k = notices?.count, k > 0 { e.append("\(Self.n(k, "unread notification"))."); h.append("\(k) नए notifications।") }
      let t = en ? e : h; return Told(shown: t.map(roman).joined(separator: "\n"), spoken: t.joined(separator: " "), link: bad.first.map { $0.url + "/actions" } ?? mine.nodes.first?.url ?? me)
    }
  }

  static func tell(_ r: Repo, _ what: HubAsk, _ lang: Lang, now: Date) -> Told {
    let en = lang == .english, c = r.defaultBranchRef?.target, state = c?.statusCheckRollup?.state
    func same(_ e: String, _ h: String, _ link: String) -> Told { let t = en ? e : h; return Told(shown: roman(t), spoken: t, link: link) }
    let build = broken(state) ? (en ? "The build is failing." : "Build fail है।") : state == "SUCCESS" ? (en ? "The build passes." : "Build ठीक है।") : state == nil ? "" : (en ? "A build is running." : "Build चल रही है।")
    switch what {
    case .issues: return list(r.issues.nodes ?? [], r.issues.totalCount, "issue", r.name, r.url + "/issues", now, en)
    case .pulls: return list(r.pullRequests.nodes ?? [], r.pullRequests.totalCount, "pull request", r.name, r.url + "/pulls", now, en)
    case .builds: return build.isEmpty ? same("\(r.name) has no automatic builds.", "\(r.name) में automatic builds नहीं हैं।", r.url + "/actions") : same("\(r.name): \(build)", "\(r.name): \(build)", r.url + "/actions")
    case .stars: return same("\(r.name) has \(n(r.stargazerCount, "star")).", "\(r.name) पर \(r.stargazerCount) stars हैं।", r.url + "/stargazers")
    case .commits, .activity:
      let all = c?.history?.nodes ?? []; guard let f = all.first else { return same("No commits on \(r.name) yet.", "\(r.name) पर अभी कोई commit नहीं है।", r.url) }
      return Told(shown: "\(r.name):\n" + all.prefix(4).map { "· \($0.messageHeadline ?? "") (\(roman(ago($0.committedDate, now, en))))" }.joined(separator: "\n"), spoken: en ? "The last commit on \(r.name) was \(ago(f.committedDate, now, en)): \(f.messageHeadline ?? "")." : "\(r.name) पर last commit \(ago(f.committedDate, now, en)): \(f.messageHeadline ?? "")।", link: f.url ?? r.url)
    case .overview, .notices:
      let i = r.issues.nodes?.first, e = ["\(r.name): \(n(r.issues.totalCount, "open issue")), \(n(r.pullRequests.totalCount, "pull request")).", i.map { "Latest issue: \($0.title)." } ?? "", "Last commit \(ago(c?.committedDate, now, true)): \(c?.messageHeadline ?? "none").", build, r.latestRelease.map { "Latest release \($0.tagName)." } ?? "", "\(n(r.stargazerCount, "star"))."]
      let h = ["\(r.name): \(r.issues.totalCount) open issues, \(r.pullRequests.totalCount) pull requests।", i.map { "सबसे नया issue: \($0.title)।" } ?? "", "Last commit \(ago(c?.committedDate, now, false)): \(c?.messageHeadline ?? "")।", build, r.latestRelease.map { "Latest release \($0.tagName)।" } ?? "", "\(r.stargazerCount) stars।"]
      let t = (en ? e : h).filter { !$0.isEmpty }; return Told(shown: t.map(roman).joined(separator: "\n"), spoken: t.joined(separator: " ").replacing(#/ no stars\.$/#, with: ""), link: r.url)
    }
  }
}
