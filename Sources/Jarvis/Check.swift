import AppKit
import SwiftUI

/// `Jarvis --check [folder]`: the parts that can be tested without a microphone. With a folder, also draws every mood there.
@MainActor enum Check {
  static func run() {
    for t in ["Kaise ho?", "main thak gaya hoon yaar", "chai ya coffee?", "kal subah 9 baje gym yaad dilana", "aaj boss ne bahut daanta sabke saamne", "ek joke suna na", "meri gf se jhagda ho gaya", "मैं ठीक हूँ", "Kaise ho? How are you?"] { must(language(of: t) == .hinglish, "taken for English: \(t)") }
    for t in ["How are you?", "I'm bored", "remind me to call Maa at 6", "tell me about Delhi", "", "what is the main idea of the book", "I got the job!!", "play the band on the main stage"] { must(language(of: t) == .english, "taken for Hindi: \(t)") }

    for (hindi, seen) in [("मैं बढ़िया हूँ यार!", "main badhiya hoon yaar!"), ("तू सुना, दिन कैसा गया?", "tu suna, din kaisa gaya?"), ("कल gym जाना है", "kal gym jana hai"), ("करना", "karna"), ("समझ", "samajh"), ("परेशान मत हो", "pareshaan mat ho"),
      ("थक गया", "thak gaya"), ("हँस ले", "hans le"), ("ज़िंदगी", "zindagi"), ("How are you?", "How are you?"), ("आराम कर", "aaram kar"), ("मस्त", "mast"), ("बोल", "bol"), ("सोच", "soch"), ("गरम", "garam"), ("निकल", "nikal"), ("बारिश", "barish"), ("खाना", "khana"), ("लगता", "lagta"), ("मैं तो एकदम ठीक हूँ।", "main toh ekdam theek hoon."), ("हो जाएगा", "ho jayega"), ("वह जल्दी आएगा।", "woh jaldi aayega."), ("समझना", "samajhna"), ("अब", "ab"), ("कैसा था वो scene?", "kaisa tha woh scene?"), ("सीन", "seen"), ("भूल जा", "bhool ja"), ("रात को", "raat ko"), ("पानी", "pani"), ("निकलना", "nikalna"), ("बदल", "badal"), ("मतलब", "matlab"), ("शहर में", "shahar mein")] { must(roman(hindi) == seen, "\(hindi) -> \(roman(hindi)), wanted \(seen)") }
    must(Voice.sentences("Arre! Kya hua yaar? Bol de.") == ["Arre! Kya hua yaar?", "Bol de."], "\(Voice.sentences("Arre! Kya hua yaar? Bol de."))")

    // Times, as if it were Saturday 26 December 2026, 1:30 pm in Delhi.
    var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Kolkata")!
    let stamp = DateFormatter(); stamp.calendar = cal; stamp.timeZone = cal.timeZone; stamp.locale = Locale(identifier: "en_US_POSIX"); stamp.dateFormat = "d MMM HH:mm"
    let noon = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 13, minute: 30))!, late = cal.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 23, minute: 15))!
    for (said, now, at, rest) in [("kal subah 9 baje gym yaad dilana", noon, "27 Dec 09:00", "gym yaad dilana"), ("kal subah nau baje gym", noon, "27 Dec 09:00", "gym"), ("remind me at 6 to call Maa", noon, "26 Dec 18:00", "remind me to call Maa"),
      ("remind me at six to call Maa", noon, "26 Dec 18:00", "remind me to call Maa"), ("at 1 lunch", noon, "27 Dec 13:00", "lunch"), ("saade 6 baje chai", noon, "26 Dec 18:30", "chai"), ("paune 8 baje train", noon, "26 Dec 19:45", "train"), ("sawa nau baje call", noon, "26 Dec 21:15", "call"),
      ("10 minute mein gas band karna", noon, "26 Dec 13:40", "gas band karna"), ("in two hours check the oven", noon, "26 Dec 15:30", "check the oven"), ("aadhe ghante baad uthana", noon, "26 Dec 14:00", "uthana"), ("dedh ghante mein nikalna", noon, "26 Dec 15:00", "nikalna"),
      ("tomorrow at 5 dentist", noon, "27 Dec 17:00", "dentist"), ("tomorrow at 9 dentist", noon, "27 Dec 09:00", "dentist"), ("parso shaam ko party", noon, "28 Dec 18:00", "party"), ("on Monday at 10:30 am standup", noon, "28 Dec 10:30", "standup"), ("somvar ko 4 baje meeting", noon, "28 Dec 16:00", "meeting"),
      ("saturday at 9 am run", noon, "2 Jan 09:00", "run"), ("5 january ko passport", noon, "5 Jan 09:00", "passport"), ("3 tarikh ko rent dena", noon, "3 Jan 09:00", "rent dena"), ("raat 1 baje flight", late, "27 Dec 01:00", "flight"), ("tonight at 9 movie", noon, "26 Dec 21:00", "movie"),
      ("aaj raat movie", noon, "26 Dec 21:00", "movie"), ("6 baje", late, "27 Dec 06:00", ""), ("at 18:45 bus", noon, "26 Dec 18:45", "bus"), ("7 pm gym", noon, "26 Dec 19:00", "gym"), ("Maa ko call karna", noon, "", "Maa ko call karna"), ("do packet doodh lana", noon, "", "do packet doodh lana"),
      ("30 minute walk", noon, "", "30 minute walk"), ("today at 9 am run", noon, "", "run"), ("kal barah baje bank", noon, "27 Dec 12:00", "bank")] {
      let w = When.find(in: said, now: now, calendar: cal), got = w.date.map(stamp.string) ?? ""
      must(got == at && w.rest == rest, "\"\(said)\" -> \(got) \"\(w.rest)\", wanted \(at) \"\(rest)\"")
    }
    must(When.say(cal.date(from: DateComponents(year: 2026, month: 12, day: 27, hour: 9, minute: 30))!, .hinglish, now: noon, calendar: cal) == "कल सुबह 9:30 बजे", "saying a time in Hindi")
    must(When.say(cal.date(from: DateComponents(year: 2026, month: 12, day: 29, hour: 18))!, .english, now: noon, calendar: cal) == "on Tuesday at 6 pm", "saying a time in English")

    for (said, kind, left) in [("note down that the rent is 18000", "note", "the rent is 18000"), ("yaad rakhna ki rent 18000 hai", "note", "rent 18000 hai"), ("yaad rakhna meri car ki service March mein hai", "note", "meri car ki service March mein hai"), ("wifi password sunrise42 hai, yaad rakh", "note", "wifi password sunrise42 hai"),
      ("remember my locker number is 214", "note", "my locker number is 214"), ("remind me to call Maa", "remind", "call Maa"), ("gym yaad dilana", "remind", "gym"), ("gym ki yaad dilana", "remind", "gym"), ("mujhe Maa ko call karna yaad dila dena", "remind", "Maa ko call karna"), ("Remind me about the rent", "remind", "the rent"),
      ("add a meeting with Kabir to my calendar", "remind", "meeting with Kabir"), ("dentist calendar mein daal do", "remind", "dentist"), ("mujhe yaad dilana ki dawai leni hai", "remind", "dawai leni hai")] { must(strip(said, kind) == left, "\(said) -> \(strip(said, kind)), wanted \(left)") }

    let crowd = ["Rahul Verma", "Maa", "Rohit", "Rohit Jain", "Priya", "Ma Kali Sweets", "Devansh"].map { Person(name: $0, handles: ["1"]) }
    for (said, who, what) in [("Rahul ko bolo main late hoon", "Rahul", "main late hoon"), ("Rahul ko bol do ki main late hoon", "Rahul", "main late hoon"), ("tell Rahul on WhatsApp I'm late", "Rahul", "I'm late"), ("tell Rahul Verma that I'm late", "Rahul Verma", "I'm late"), ("send hi to Priya", "Priya", "hi"),
      ("Priya ko message bhejo ki main aa raha hoon", "Priya", "main aa raha hoon"), ("Maa ko hi bhej do", "Maa", "hi"), ("text Maa that I reached", "Maa", "I reached"), ("send a message to Priya saying happy birthday!", "Priya", "happy birthday"), ("Rahul se pucho kab aayega", "Rahul", "kab aayega?"),
      ("whatsapp Rahul", "Rahul", nil), ("Rahul ko WhatsApp pe message karo", "Rahul", nil), ("send a message to Maa", "Maa", nil), ("message Maa I'll reach by 9:30", "Maa", "I'll reach by 9:30"), ("Rohit Jain ko bolo kal milte hain", "Rohit Jain", "kal milte hain"), ("ask Rahul if he's coming", "Rahul", "if he's coming")] as [(String, String, String?)] {
      let got = Letter.read(said).map { $0.split(crowd) }; must(got?.who == who && got?.text == what, "\"\(said)\" -> \(got.map { "\($0.who) | \($0.text ?? "-")" } ?? "nothing"), wanted \(who) | \(what ?? "-")")
    }
    must(Letter.read("tell Rahul on iMessage I'm late")?.viaMessages == true && Letter.read("tell Rahul I'm late")?.viaMessages == false, "which app")
    for (said, want) in [("Rahul", Pick.one(crowd[0])), ("maa", .one(crowd[1])), ("Rohit", .one(crowd[2])), ("Devansh", .one(crowd[6])), ("Deevansh", .one(crowd[6])), ("Pria", .one(crowd[4])), ("Ma", .many(["Maa", "Ma Kali Sweets"])), ("Rahul Gupta", .none), ("Zoya", .none), ("", .none)] { must(pick(said, from: crowd) == want, "picking \(said): \(pick(said, from: crowd))") }
    for (row, want) in [("message, kab aayega, bol na, 1:09 AM, Received from Rahul", Latest(who: "R", text: "kab aayega, bol na", time: "1:09 AM", mine: false, unread: 0)), ("Your message, haan, 25 December at 8:05 PM, Sent to Rahul, Delivered", Latest(who: "R", text: "haan", time: "25 December at 8:05 PM", mine: true, unread: 0)),
      ("Voice message, Duration: 30 seconds, 12:29 AM, Received", Latest(who: "R", text: "🎤 voice message", time: "12:29 AM", mine: false, unread: 0)), ("2 unread messages, message, hello, 1:15 PM, Received from Rahul", Latest(who: "R", text: "hello", time: "1:15 PM", mine: false, unread: 2)), ("Missed video call, 12:15 AM, Received from Rahul", Latest(who: "R", text: "Missed video call", time: "12:15 AM", mine: false, unread: 0))] { let got = Latest(name: "R", row: row); must(got == want, "row \"\(row)\" -> \(String(describing: got))") }

    for (said, want) in [("open Spotify", .open("Spotify")), ("YouTube kholo", .open("YouTube")), ("please open the Notes app", .open("Notes")), ("Safari band karo", .quit("Safari")), ("quit Chrome", .quit("Chrome")), ("turn the volume up", .volume(.by(15))), ("awaaz kam karo", .volume(.by(-15))), ("volume 30 kar do", .volume(.to(30))), ("increase volume by 20", .volume(.by(20))), ("full volume", .volume(.to(100))), ("mute", .mute(true)), ("unmute karo", .mute(false)), ("awaaz band karo", .mute(true)),
      ("brightness badhao", .brightness(.by(15))), ("make the screen dimmer", .brightness(.by(-15))), ("turn on dark mode", .dark(true)), ("dark mode hata do", .dark(false)), ("light mode on karo", .dark(false)), ("bluetooth band karo", .bluetooth(false)), ("wifi on kar do", .wifi(true)), ("turn off the wi-fi", .wifi(false)), ("pause", .media(.pause)), ("gaana band karo", .media(.pause)), ("next song", .media(.next)), ("agla gaana chalao", .media(.next)), ("resume the music", .media(.play)),
      ("take a screenshot", .screenshot), ("screenshot lo", .screenshot), ("lock the screen", .lock), ("laptop lock karo", .lock), ("put the mac to sleep", .sleep), ("laptop band karo", .shutDown), ("shut down", .shutDown), ("restart karo", nil), ("restart my mac", .restart), ("battery kitni hai", .battery), ("kitne baje hain", .time), ("what's the time", .time), ("what's the date today", .date), ("aaj kya din hai", .date),
      ("find my resume pdf", .find("resume pdf")), ("rent agreement file kahan hai", .find("rent agreement")), ("open my last download", .latest(screenshot: false)), ("last screenshot kholo", .latest(screenshot: true)), ("play Kesariya", .play("Kesariya")), ("Arijit ke gaane chala do", .play("Arijit ke gaane")), ("YouTube pe lofi beats chalao", .play("lofi beats")), ("search iPhone 18 on YouTube", .search("iPhone 18", youTube: true)), ("google best chai in Delhi", .search("best chai in Delhi", youTube: false)), ("play rock and roll", .play("rock and roll")),
      ("weather in Delhi", .weather("Delhi", tomorrow: false)), ("what's the weather", .weather(nil, tomorrow: false)), ("what's the weather in New York tomorrow", .weather("New York", tomorrow: true)), ("Mumbai ka mausam kaisa hai", .weather("Mumbai", tomorrow: false)), ("kal barish hogi kya", .weather(nil, tomorrow: true)), ("aaj ka mausam", .weather(nil, tomorrow: false)), ("aaj ki news batao", .news(nil)), ("any news about ISRO", .news("ISRO")), ("cricket ki news sunao", .news("cricket")), ("what's the news today", .news(nil)),
      ("uski awaaz bahut tez hai", nil), ("I have good news", nil), ("main band sunta hoon", nil), ("how do I turn off bluetooth", nil), ("where is Rahul", nil), ("I'm going to sleep", nil), ("neend nahi aa rahi, kya karu", nil), ("ek joke suna na", nil), ("I closed the deal today", nil), ("office band ho gaya", nil), ("time bahut kharab chal raha hai", nil), ("open up to me", nil), ("what a day it is today", nil), ("I love this song", nil), ("mera mood off hai", nil), ("kal kitne baje meeting hai", nil), ("mausam bahut accha hai yaar aaj, mood ban gaya mera toh sach mein", nil)] as [(String, Order?)] {
      must(Order.read(said) == want, "\"\(said)\" -> \(Order.read(said).map { "\($0)" } ?? "nothing"), wanted \(want.map { "\($0)" } ?? "nothing")")
    }
    must(grounded("His wife is Anushka Sharma, 38.", in: "Kohli married Anushka Sharma; she is 38") && !grounded("His wife is Anjum Bhargi.", in: "Kohli married Anushka Sharma") && !grounded("He has 995 goals.", in: "992 goals") && grounded("Around 1,428 million people.", in: "1428 million"), "telling what was read from what was made up")
    for q in ["who wrote Godan", "kisne Inception banayi thi?", "how high is Mount Everest", "Taj Mahal kab bana tha", "population of India kitni hai", "aaj India ka match hai kya"] { must(Grasp.asksFact(q), "not seen as a fact: \(q)") }; for q in ["how are you", "what should I wear", "tum kaun ho", "what is the meaning of life", "mera exam kab hai", "kab tak chalega yeh sab yaar", "who cares", "match bahut boring tha", "is my result good"] { must(!Grasp.asksFact(q), "taken for a fact: \(q)") }
    must(!Web.fits("He has 47 team trophies.", "How many goals has Messi scored?") && Web.fits("He has 900 career goals.", "How many goals has Messi scored?") && !Web.fits("It varies by city.", "What is the gold price today?") && Web.fits("Shah Jahan.", "Who built the Taj Mahal?"), "an answer to another question")
    for (said, asked, ok) in [("The next match is on Sunday, December 27, 2026 in Pune.", "next match", true), ("The next match is on Tuesday, December 22, 2026.", "next match", false), ("It is on Tuesday, December 27th.", "next match", false), ("Next match Sunday 27 December ko hai.", "next match", true), ("They won on December 19, 2026.", "Who won yesterday's India match?", false), ("Diwali falls on Friday, October 29, 2027.", "Diwali", true), ("He was born on 5 November 1988.", "age", true), ("992 goals.", "goals", true), ("It is soon.", "next match", false)] { must(Web.possible(said, asked, noon) == ok, "a date: \(said)") }
    must(Web.nextMatch(("Is there an India match today?", "India match today")).question == "On which weekday and date is the next India match, against whom and where?" && Web.nextMatch(("Who won the match today?", "match winner")).search == "match winner", "asking for the day of a match")
    let hits = Web.results(Data(#"{"results":[{"title":"X","content":"x"},{"title":"O","content":"o","published_date":"Sun, 20 Sep 2026 10:00"},{"title":"T","content":"C","published_date":"Fri, 25 Dec 2026 10:00"}]}"#.utf8)) ?? []
    must(hits == ["T, Fri, 25 Dec 2026: C", "O, Sun, 20 Sep 2026: o", "X, no date: x"], "newest first: \(hits)"); must(Web.daily("gold price India") && !Web.daily("Taj Mahal built by"), "what changes daily")
    must(Web.dated("last IPL winner", noon) == "2026 IPL winner" && Web.dated("last year budget", noon) == "2025 budget" && Web.changes("who is the captain now") && !Web.changes("who wrote Godan"), "years in a search")
    must(Web.aged("Virat Kohli (born 5 November 1988) is", noon) == "Virat Kohli (born 5 November 1988, now 38 years old) is", Web.aged("Virat Kohli (born 5 November 1988) is", noon))
    let dir = FileManager.default.temporaryDirectory.appending(path: "jarvis-mind-\(getpid())"); defer { try? FileManager.default.removeItem(at: dir) }
    let mem = Mind(facts: dir, log: dir.appending(path: "talk.json")); mem.heard(Turn(you: "my exam is tomorrow", jarvis: "All the best!", at: noon)); mem.learn(["User has an exam on 27 December 2026", "Kabir is User's brother"], on: noon); mem.learn(["User has an exam on 28 December 2026"], on: noon)
    let again = Mind(facts: dir, log: dir.appending(path: "talk.json")); must(again.turns.count == 1 && again.facts.map(Notebook.plain) == ["Kabir is User's brother", "User has an exam on 28 December 2026"], "remembering after a restart: \(again.facts)")
    must(again.fresh(noon.addingTimeInterval(60)).count == 1 && again.fresh(noon.addingTimeInterval(7200)).isEmpty && again.talks("what did I say about the exam", noon).count == 1, "which talk is fresh"); again.forget(again.facts.filter { $0.contains("Kabir") }); must(Mind(facts: dir).facts.count == 1, "forgetting one thing"); again.forgetAll(); must(Mind(facts: dir, log: dir.appending(path: "talk.json")).turns.isEmpty, "forgetting everything")
    for (said, kind) in [("forget what I said about the exam", "forget"), ("sab bhool ja", "forget"), ("forget everything", "forget"), ("what do you know about me", "recall"), ("do I like coffee", "recall"), ("what is my sister's name", "recall"), ("do I look fat", nil), ("mera mood kharab hai", nil), ("tujhe mere baare mein kya pata hai", "recall"), ("forget it", nil), ("I forgot my keys", nil)] as [(String, String?)] { must(Brain.quick(said) == kind, "\(said) -> \(Brain.quick(said) ?? "nil")") }
    must(Web.sum("640*15/100") == "96" && Web.sum("(1200+350)/3") == "516.6667" && Web.sum("125000*2") == "2,50,000" && Web.sum("alert(1)") == nil && Web.sum("7") == nil, "sums")
    let long = "Intro about the player, long enough to count as a real paragraph here.\n" + String(repeating: "He was born in a small town and liked to swim in the sea with his friends.\n", count: 30) + "As of May he has scored 992 official career goals for club and country, a record.\n"
    must(Web.passages([("P", long)], for: "career goals total", keep: 2).contains { $0.contains("992") }, "finding the right part of a long page")
    for said in ["search the web and tell me", "Search the web and tell me.", "google it", "search it online", "search for the score and tell me"] { must(Order.readAll(said) == nil, "a follow-up taken as a search: \(said)") }
    must(Order.readAll("open Notes and turn the volume down") == [.open("Notes"), .volume(.by(-15))] && Order.readAll("Safari kholo aur volume badhao")?.count == 2 && Order.readAll("play rock and roll")?.count == 1, "two orders in one")

    for (said, who, what) in [("I want to send a message to Rahul", "Rahul", nil), ("send Rahul a message", "Rahul", nil), ("send Rahul a message saying I'm late", "Rahul", "I'm late"), ("can you send a message to Rahul for me", "Rahul", nil), ("Send s- send it to Rahul.", "Rahul", nil), ("um, message Rahul please", "Rahul", nil), ("send me a message on WhatsApp", "me", nil), ("Send a message to myself on WhatsApp.", "myself", nil),
      ("mujhe Rahul ko message karna hai", "Rahul", nil), ("Rahul ko message bhejna hai", "Rahul", nil), ("Rahul ko ek message bhejo", "Rahul", nil), ("message bhejo Rahul ko", "Rahul", nil), ("Rahul ko bhej do", "Rahul", nil), ("tell her I'm late", "her", "I'm late"), ("usko bolo main late hoon", "usko", "main late hoon"), ("reply to Maa okay coming", "Maa", "okay coming"), ("send Rahul Verma a WhatsApp message", "Rahul Verma", nil)] as [(String, String, String?)] {
      let got = Letter.read(said).map { $0.split(crowd) }; must(got?.who == who && got?.text == what, "\"\(said)\" -> \(got.map { "\($0.who) | \($0.text ?? "-")" } ?? "nothing"), wanted \(who) | \(what ?? "-")"); must(Brain.quick(said) == "message", "not seen as a message: \(said)")
    }
    let twins = [Person(name: "Aman", mark: "1:09 AM"), Person(name: "Aman", mark: "Yesterday"), Person(name: "Aman", handles: ["1"])]
    must(pick("Aman", from: twins) == .many(["Aman (1:09 AM)", "Aman (Yesterday)"]), "two chats with one name: \(pick("Aman", from: twins))"); must(guess("Raool", from: crowd)?.name == "Rahul Verma" && guess("Zoya", from: crowd) == nil, "guessing a name")

    let book = Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-check-\(getpid())/Notes.md")); defer { try? FileManager.default.removeItem(at: book.file.deletingLastPathComponent()) }
    try! book.add("rent 18000 hai"); try! book.add("my locker number is 214"); try! (String(contentsOf: book.file, encoding: .utf8) + "Papa's birthday is 4 May").write(to: book.file, atomically: true, encoding: .utf8); try! book.add("car ki service March mein hai")
    must(book.notes.map(Notebook.plain) == ["rent 18000 hai", "my locker number is 214", "Papa's birthday is 4 May", "car ki service March mein hai"], "notes: \(book.notes)")
    must(Notebook.matching("rent wala note hata do", in: book.notes).map(Notebook.plain) == ["rent 18000 hai"], "finding the rent note"); must(Notebook.matching("delete the note about pizza", in: book.notes).isEmpty, "found a note that is not there")
    let c = Calendar.current.dateComponents([.year, .month, .day], from: Date()); must(book.notes[0].hasPrefix(String(format: "- %d-%02d-%02d:", c.year!, c.month!, c.day!)), "a note with the wrong day: \(book.notes[0])")
    try! book.remove(book.notes[0]); must(book.notes.count == 3 && !book.notes.joined().contains("rent"), "removing a note")
    try! Data([0xFF, 0xFE, 0x00]).write(to: book.file); must((try? book.add("x")) == nil, "wrote over a file it could not read")

    var clock = Date(timeIntervalSince1970: 0)
    func quiet(_ q: Quiet, _ level: Double, _ seconds: Double) { for _ in 0..<Int(seconds * 20) { clock += 0.05; q.hear(level) } }
    var q = Quiet { clock }
    quiet(q, 0.003, 6.5); must(!q.finished, "gave up too early"); quiet(q, 0.003, 1); must(q.finished, "waited too long for silence")
    q = Quiet { clock }
    quiet(q, 0.003, 2); quiet(q, 0.05, 2); quiet(q, 0.004, 0.8); must(!q.finished, "a pause for breath ended it")
    quiet(q, 0.05, 1); quiet(q, 0.004, 1.5); must(q.finished, "did not notice the end")

    must(Kolam.part(.working, after: 999) < 0.9, "looked finished while still working")
    let kolams = (0..<60).map(Weave.line); must(kolams.allSatisfy { $0.count == 4 * Weave.across * Weave.down }, "a kolam in more than one line"); must(Set(kolams.map { "\($0)" }).count > 12, "the kolams look alike")
    must(Kolam.part(.asking, after: 0) < 0.9 && Kolam.part(.speaking, after: 2) == 1, "asking or speaking kolam")

    if let dir = CommandLine.arguments.dropFirst(2).first {
      for (name, mood, heard, said) in [("1 waiting", Mood.waiting, "", ""), ("2 listening", .listening, "Kal subah nau baje", ""), ("3 working", .working, "Kaise ho? How are you?", ""),
        ("4 asking", .asking, "Rahul ko bolo main late hoon", "Rahul ko bhej doon: \"Main late hoon\"?"), ("5 speaking", .speaking, "aaj boss ne bahut daanta sabke saamne", "Uff yaar, sabke saamne? Yeh toh galat hai. Tu theek hai na, ya bahut bura laga?")] {
        let j = Jarvis(); j.mood = mood; j.heard = heard; j.said = said; j.level = 0.7; j.yesNo = mood == .asking; j.seed = Int(name.prefix(1))!; j.since = Date().addingTimeInterval(-3)
        let r = ImageRenderer(content: FloorView(j: j)); r.scale = 2
        guard let img = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: img)?.representation(using: .png, properties: [:]) else { fatalError("no picture") }
        try! png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
      }
    }
    print(wrong == 0 ? "ok" : "\(wrong) wrong"); if wrong > 0 { exit(1) }
  }
  private static var wrong = 0
  private static func must(_ ok: Bool, _ why: String) { if !ok { wrong += 1; print("WRONG: \(why)") } }

  /// `Jarvis --chat "line" "line" ...`: a whole conversation through the real brain, without the window.
  static func chat(_ lines: [String]) async {
    setbuf(stdout, nil)
    // His memory here is a throwaway one. "NEXT DAY" restarts him a day later with only what he kept.
    let dir = FileManager.default.temporaryDirectory.appending(path: "jarvis-chat-\(getpid())"), talker = LocalTalker(); var days = 0.0; defer { try? FileManager.default.removeItem(at: dir) }
    func wake() -> Brain { let d = days; return Brain(talker: talker, book: Notebook(dir.appending(path: "Notes.md")), planner: MacPlanner(), post: MacPost(), hands: MacHands(), memory: Mind(facts: dir, log: dir.appending(path: "talk.json")), now: { Date().addingTimeInterval(d * 86400) }) }
    _ = await talker.grasp("hello"); var brain = wake()
    for l in lines where l != "--linger" {
      if l == "NEXT DAY" { days += 1; print("---- next day; he remembers: \(brain.memory.facts.map(Notebook.plain))"); brain = wake(); continue }
      let t = Date(), a = await brain.answer(l), took = Date().timeIntervalSince(t); await brain.reflect(on: l); print("> \(l)  [\(String(format: "%.1f", took)) s]\n   \(a.shown.replacing("\n", with: " / "))")
    }
    if lines.last == "--linger" { try? await Task.sleep(for: .seconds(200)) } // to see it leave memory after three minutes
  }

  // Pretend calendar, friend, chats and Mac.
  final class Fake: Planner {
    var all: [Plan] = []
    func remind(_ t: String, at d: Date) async throws { all.append(Plan(id: UUID().uuidString, title: t, date: d)) }
    func addEvent(_ t: String, at d: Date) async throws { all.append(Plan(id: UUID().uuidString, title: t, date: d, isEvent: true)) }
    func plans(until: Date, events: Bool) async throws -> [Plan] { all.filter { ($0.date ?? .distantPast) <= until && (events || !$0.isEvent) }.sorted { ($0.date ?? .distantFuture) < ($1.date ?? .distantFuture) } }
    func finish(_ id: String) async throws { all.removeAll { $0.id == id } }
    func delete(_ id: String) async throws { all.removeAll { $0.id == id } }
  }
  struct Friend: Talker { func reply(to t: String, in l: Lang, past: [Turn], facts: [String], mind: String) async throws -> String { "(\(facts.joined(separator: " / ")))" }; func hindi(_ r: String) async -> String { r }; func question(_ q: String) async -> String { "Are you coming?" }; func standalone(_ s: String, after p: [Turn]) async -> String { s }; func plan(_ q: String) async -> (question: String, search: String) { (q, q) }; func recollect(_ q: String, in l: Lang) async throws -> String? { nil }; func learn(from s: String, before: [Turn], today: String) async -> [String] { s.contains("exam") ? ["User has an exam on 27 December 2026"] : [] }
    var model: LocalTalker?; func tell(_ q: String, from p: [String], today: String, in l: Lang) async throws -> String? { p.first }; func grasp(_ s: String) async -> String { await model?.grasp(s) ?? "" } }
  final class Box: Post {
    var sent: [String] = [], stuck = false
    func people(whatsApp: Bool) async throws -> [Person] { [Person(name: "Rahul Verma", handles: ["1"]), Person(name: "Rohit Jain"), Person(name: "Rohit Sen"), Person(name: "Maa", handles: ["2"]), Person(name: "Boss Man (You)"), Person(name: "Aman", mark: "1:09 AM"), Person(name: "Aman", mark: "Yesterday")] }
    func recent() async throws -> [Latest] { [Latest(who: "Maa", text: "khana khaya?", time: "1:09 AM", mine: false, unread: 2), Latest(who: "Rahul Verma", text: "ok bro", time: "12:01 AM", mine: true, unread: 0)] }
    func whatsApp(_ t: String, to p: Person) async throws { if stuck { throw PostTrouble.draft(p.name) }; sent.append("wa|\(p.label)|\(t)") }
    func iMessage(_ t: String, to p: Person) async throws { sent.append("im|\(p.name)|\(t)") }
  }
  final class Pretend: Hands {
    var log: [String] = [], files: [String: [String]] = ["resume": ["/x/Resume 2026.pdf", "/x/resume old.pdf"], "rent agreement": ["/x/Docs/Rent agreement.pdf"]]
    func apps() -> [String: URL] { Dictionary(uniqueKeysWithValues: ["Notes", "Safari", "Brave Browser", "Google Chrome", "System Settings", "Photos", "Photo Booth", "Calculator"].map { ($0, URL(fileURLWithPath: "/A/\($0).app")) }) }
    func running() -> [String] { ["Safari", "Notes", "Brave Browser"] }
    func open(_ u: URL) async throws { log.append("open " + (u.isFileURL ? u.lastPathComponent : u.absoluteString)) }
    func quit(_ n: String) async -> Bool { log.append("quit \(n)"); return n != "Notes" }
    func turn(_ o: Order) async throws -> Int { log.append("\(o)"); return o == .battery ? -80 : 65 }
    func find(_ n: String) async throws -> [URL] { (files.first { n.lowercased().contains($0.key) }?.value ?? []).map { URL(fileURLWithPath: $0) } }
    func newest(screenshot: Bool) async -> URL? { URL(fileURLWithPath: screenshot ? "/x/Screenshot 1.png" : "/x/movie.zip") }
    func search(_ q: String, fresh: Bool) async -> [String]? { nil }
    func fetch(_ u: URL) async throws -> Data {
      let t = u.absoluteString
      if t.contains("geocoding") { return Data(#"{"results":[{"name":"Delhi","latitude":28.6,"longitude":77.2}]}"#.utf8) }
      if t.contains("forecast") { return Data(#"{"current":{"temperature_2m":14.4,"weather_code":45},"daily":{"temperature_2m_max":[21.2,19.0],"temperature_2m_min":[8.6,7.1],"precipitation_probability_max":[5,60],"weather_code":[45,61]}}"#.utf8) }
      if t.contains("news.google") { return Data("<title>Top</title><item><title>Rain &amp; fog in Delhi - The Daily</title></item><item><title>India win the final - Sports Now</title></item>".utf8) }
      if t.contains("list=search") { return Data(#"{"query":{"search":[{"title":"A"}]}}"#.utf8) }
        if t.contains("wikipedia") { return Data(#"{"query":{"pages":{"1":{"title":"A","extract":"First."}}}}"#.utf8) }
      if t.contains("youtube") { return Data(#"{"videoRenderer":{"videoId":"abcdefghijk""#.utf8) }
      throw Cannot(en: "offline", hi: "offline")
    }
  }

  /// `Jarvis --flow`: notes and reminders from end to end, with a pretend calendar, a throwaway notebook and a silent friend.
  static func flow() async {
    let hands = Pretend()
    let box = Box(), city = UserDefaults.standard.string(forKey: "city")
    let plans = Fake(), book = Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-flow-\(getpid())/Notes.md")); defer { try? FileManager.default.removeItem(at: book.file.deletingLastPathComponent()) }
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 13, minute: 30))!, brain = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, now: { now })
    for (say, hope) in [("yaad rakhna ki rent 18000 hai", "Likh liya: rent 18000 hai"), ("note down that my locker number is 214", "written down: my locker number is 214"), ("mera rent kitna hai?", "(rent 18000 hai / my locker number is 214"), ("what's my locker number", "(my locker number is 214 / rent 18000 hai"), ("likh lo ki doodh wale ko 500 dene hain", "Likh liya: doodh wale ko 500 dene hain"), ("doodh wala note delete karo", "doodh wale ko 500"), ("haan", "Hata diya"),
      ("remind me at 6 to call Maa", "I'll remind you today at 6 pm: call Maa"), ("gym yaad dilana", "Theek hai. kab?"), ("kal subah 7 baje", "kal subah 7 baje yaad dila dunga: gym"), ("remind me", "Remind you of what, and when?"), ("drink water in 10 minutes", "today at 1:40 pm: drink water"),
      ("add a meeting with Kabir tomorrow at 3 to my calendar", "In your calendar tomorrow at 3 pm: meeting with Kabir"), ("what are my plans tomorrow", "tomorrow at 7 am: gym\ntomorrow at 3 pm: meeting with Kabir"), ("gym wala reminder ho gaya", "tick kar diya: gym"),
      ("delete the reminder to call Maa", "Delete the reminder \"call Maa\"?"), ("nahi", "rehne dete hain"), ("delete the reminder to call Maa", "Delete the reminder \"call Maa\"?"), ("yes", "Deleted."), ("rent wala note hata do", "hata doon?"), ("kaise ho", "()"), ("haan", "()"), ("rent wala note hata do", "hata doon?"), ("haan", "hata diya"),
      ("delete the note about pizza", "couldn't find"), ("Kaise ho? How are you?", "()"),
      ("Rahul ko bolo main late hoon", "Rahul Verma ko bhej doon?\n\"main late hoon\""), ("nahi", "dete hain"), ("tell Rahul I'm late", "Send to Rahul Verma?\n\"I'm late\""), ("no, say I'll be there by 9", "\"I'll be there by 9\""), ("yes", "Sent to Rahul Verma"), ("Rohit ko bolo kal milte hain", "1. Rohit Jain\n2. Rohit Sen"), ("Rohit Sen", "Rohit Sen"), ("haan", "Bhej diya Rohit Sen"),
      ("send buy milk to myself", "Send to Boss Man (You)?\n\"buy milk\""), ("no", "leaving it"), ("tell Zoya I'm late", "can't find \"Zoya\""), ("no", "leaving it"), ("message Maa", "Maa ko kya likhoon?"), ("no", "leaving it"), ("kaise ho", "()"), ("yes", "()"), ("ask Rahul if he's coming", "\"Are you coming?\""), ("don't", "leaving it"), ("tell Maa on iMessage I reached", "Send to Maa (iMessage)?\n\"I reached\""), ("yes", "Sent to Maa"),
      ("koi naya message aaya?", "Maa: khana khaya? (+1)"), ("Rahul ne kya bola?", "Abhi jawab nahi aaya"), ("what did Maa say", "Maa: khana khaya?")] {
      let r = await brain.answer(say); must(r.shown.lowercased().contains(hope.lowercased()), "\"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(box.sent == ["wa|Rahul Verma|I'll be there by 9", "wa|Rohit Sen|kal milte hain", "im|Maa|I reached"], "sent: \(box.sent)")
    // Whole conversations, the way people really talk. Each must end with exactly these messages sent, and nothing else.
    for (lines, sent) in [
      (["Send a message to myself on WhatsApp.", "buy milk", "yes"], ["Boss Man (You)|buy milk"]), (["I want to send a message", "to myself", "buy milk", "send it"], ["Boss Man (You)|buy milk"]), (["send me a message on WhatsApp", "call the bank", "haan bhej do"], ["Boss Man (You)|call the bank"]),
      (["send a message to Rahul", "send it to Rahul", "I'll call you later", "yes send it"], ["Rahul Verma|I'll call you later"]), (["I want to send a message to someone", "to rahul.", "I'm on my way", "yes"], ["Rahul Verma|I'm on my way"]), (["Send s- send it to Rahul", "um, tell him that I'm late", "send it to Rahul"], ["Rahul Verma|I'm late"]),
      (["mujhe Rahul ko message karna hai", "bolo ki kal milte hain", "haan"], ["Rahul Verma|kal milte hain"]), (["message Rahul", "on WhatsApp", "I'll tell you the message", "good night", "yes please"], ["Rahul Verma|good night"]), (["send hi to Rahul", "no, send it to Maa", "yes"], ["Maa|hi"]), (["tell Rahul I'm late", "nahi, Maa ko", "haan"], ["Maa|I'm late"]),
      (["tell Raool I'm late", "yes", "yes"], ["Rahul Verma|I'm late"]), (["tell Zoya I'm late", "Rahul", "yes"], ["Rahul Verma|I'm late"]), (["tell Rohit I'm late", "the second one", "ok send"], ["Rohit Sen|I'm late"]), (["message Aman", "Yesterday", "hello", "yes"], ["Aman (Yesterday)|hello"]), (["message Aman", "pehla wala", "hello", "yes"], ["Aman (1:09 AM)|hello"]),
      (["tell Maa I reached", "yes", "tell her I'm eating now", "yes"], ["Maa|I reached", "Maa|I'm eating now"]), (["message Rahul", "ask the doctor first", "yes"], ["Rahul Verma|ask the doctor first"]), (["message Rahul", "Can you come tomorrow?", "yes"], ["Rahul Verma|Can you come tomorrow?"]), (["message Rahul", "Okay see you now yaar", "yes"], ["Rahul Verma|Okay see you now yaar"]), (["message Rahul", "Um, please call me, please", "yes"], ["Rahul Verma|please call me, please"]), (["Rahul ko bolo kal milte hain yaar", "haan"], ["Rahul Verma|kal milte hain yaar"]), (["I want to send a message", "Rahul please", "Jarvis is working", "send it now"], ["Rahul Verma|Jarvis is working"]),
      (["message Rahul", "cancel", "yes"], []), (["tell Rahul I'm late", "no", "yes"], []), (["tell Rahul I'm late", "no, don't send it", "yes"], []), (["tell Rahul I'm late", "mat bhejo", "haan"], []), (["tell Rahul I'm late", "no, send it to Rahul"], []), (["tell Rahul I'm late", "kaise ho", "yes"], []), (["message Rahul", "volume kam karo"], [])] as [([String], [String])] {
      box.sent = []; let b = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, now: { now }); var said = "", odd = false
      for l in lines { said += "\n    you: \(l)\n    he: \((await b.answer(l)).shown.replacing("\n", with: " / "))"; if said.contains("find \"a\"") { odd = true } }
      must(!odd && box.sent == sent.map { "wa|" + $0 }, "sent \(box.sent), wanted \(sent)\(said)")
    }
    box.sent = ["", "", ""]
    box.stuck = true; _ = await brain.answer("tell Rahul hi"); let r = await brain.answer("yes"); must(r.shown.contains("half-written") && box.sent.count == 3, "a draft in the way: \(r.shown)")
    brain.city = nil; defer { brain.city = city }
    for (say, hope) in [("open notes", "Opened Notes"), ("Chrome kholo", "Google Chrome khol diya"), ("open my downloads folder", "Opened Downloads"), ("YouTube kholo", "youtube.com khol diya"), ("open github dot com", "Opened github.com"), ("open photo", "1. Photo Booth\n2. Photos"), ("second one", "Opened Photos"), ("open zzyx", "couldn't find \"zzyx\""),
      ("find my resume pdf", "1. Resume 2026.pdf\n2. resume old.pdf"), ("pehla wala", "Resume 2026.pdf"), ("find the rent agreement file", "Rent agreement.pdf, in Docs. Open it?"), ("yes", "Opened Rent agreement.pdf"), ("open the last screenshot", "Opened Screenshot 1.png"),
      ("close Safari", "Closed Safari"), ("quit notes", "still open"), ("close Spotify", "Spotify isn't open"), ("close Nots", "Close Notes?"), ("no", "leaving it"), ("restart the mac", "Restart the Mac now?"), ("no", "leaving it"), ("laptop band kar do", "Mac abhi band kar doon?"), ("haan", "band kar raha hoon"),
      ("volume kam karo", "Volume 65 percent"), ("set the brightness to 40", "Brightness 65"), ("open notes and turn on dark mode", "Opened Notes.\nDark mode is on."), ("battery kitni hai", "80 percent hai, charger laga hai"), ("what time is it", "It's 1:30 pm"), ("aaj date kya hai", "Saturday, 26 December"),
      ("weather", "Which city"), ("Delhi", "Delhi: 14 degrees now, foggy. Today 9 to 21, 5%"), ("kal ka mausam kaisa hai", "Delhi: kal 7 se 19 degree, barish"), ("aaj ki news sunao", "• Rain & fog in Delhi\n• India win the final"), ("play Kesariya", "Playing \"Kesariya\""), ("google best chai in Delhi", "best chai in Delhi")] {
      let r = await brain.answer(say); must(r.shown.lowercased().contains(hope.lowercased()), "\"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(!hands.log.contains("restart") && hands.log.contains("shutDown") && !hands.log.contains("quit Nots") && hands.log.contains("open https://www.youtube.com/watch?v=abcdefghijk"), "what the hands did: \(hands.log)")
    must(plans.all.map(\.title) == ["drink water", "meeting with Kabir"], "left over: \(plans.all.map(\.title))"); must(book.notes.map(Notebook.plain) == ["my locker number is 214"], "notes left: \(book.notes)")
    print(wrong == 0 ? "flow ok" : "\(wrong) wrong")
  }

  /// `Jarvis --hard 0|1|2`: sentences the rules were not written for, through the real on-device model, with made-up people and a pretend Mac.
  static func hard(_ part: Int) async {
    var letters: [(String, String, String)] = [ // said, who, words ("" = he should ask for them)
      ("rahul message on WhatsApp", "Rahul Verma", ""), ("to Rahul on WhatsApp", "Rahul Verma", ""), ("Rahul WhatsApp message", "Rahul Verma", ""), ("Send Rahul message on WhatsApp", "Rahul Verma", ""), ("Can you please send Rahul message on WhatsApp", "Rahul Verma", ""), ("Hey Jarvis I want you to message Rahul", "Rahul Verma", ""), ("I'd like to text Maa something", "Maa", ""), ("open a chat with Rahul and send him a message", "Rahul Verma", ""),
      ("message to be sent to Rahul", "Rahul Verma", ""), ("Rahul ko ek WhatsApp karna tha", "Rahul Verma", ""), ("WhatsApp pe Rahul ko message bhejna hai mujhe", "Rahul Verma", ""), ("ek message bhej na Rahul ko", "Rahul Verma", ""), ("yaar Maa ko message kar de", "Maa", ""), ("nd a message to Rahul", "Rahul Verma", ""), ("essage Rahul on WhatsApp", "Rahul Verma", ""), ("Send a message to Rahull on WhatsApp", "Rahul Verma", ""), ("Send message Rahul Verma", "Rahul Verma", ""), ("I need to send something to Rahul on WhatsApp", "Rahul Verma", ""),
      ("let Rahul know I won't make it tonight", "Rahul Verma", "I won't make it tonight"), ("shoot Maa a quick text that dinner is at eight", "Maa", "dinner is at eight"), ("Rahul ko bol dena yaar main late ho jaunga", "Rahul Verma", "main late ho jaunga"), ("WhatsApp kar Maa ko, khana kha liya maine", "Maa", "khana kha liya maine"), ("tell Rahul on WhatsApp that the class is cancelled", "Rahul Verma", "the class is cancelled"), ("message Rahul, are you coming to college tomorrow?", "Rahul Verma", "are you coming to college tomorrow"), ("send happy birthday to Maa on WhatsApp", "Maa", "happy birthday"),
      ("Maa ko inform kar do ki train late hai", "Maa", "train late hai"), ("on WhatsApp tell Maa I reached safely", "Maa", "I reached safely"), ("drop a message to Rahul saying notes bhej de", "Rahul Verma", "notes bhej de"), ("Rahul ko likh ke bhej do exam postpone ho gaya", "Rahul Verma", "exam postpone ho gaya"), ("send Rahul good luck for the exam", "Rahul Verma", "good luck for the exam"), ("text Maa back okay I'll call later", "Maa", "okay I'll call later"), ("reply Rahul haan aa raha hoon", "Rahul Verma", "haan aa raha hoon"),
      ("give Rahul a message that I'm at the gate", "Rahul Verma", "I'm at the gate"), ("Maa ko batana hai ki main kal ghar aa raha hoon", "Maa", "main kal ghar aa raha hoon"), ("send a message to myself to buy milk", "Boss Man (You)", "buy milk"), ("mujhe khud ko ek message bhejna hai", "Boss Man (You)", "")]
    var orders: [(String, Order)] = [("it's too loud", .volume(.by(-15))), ("I can't hear anything, make it louder", .volume(.by(15))), ("thoda awaaz upar kar na", .volume(.by(15))), ("sound thoda kam kar yaar", .volume(.by(-15))), ("screen bahut bright hai, kam kar", .brightness(.by(-15))), ("make my screen less bright", .brightness(.by(-15))), ("switch the theme to dark", .dark(true)), ("fire up Safari for me", .open("Safari")), ("can you bring up the calculator", .open("calculator")), ("Notes chala de", .open("Notes")), ("Safari hata de", .quit("Safari")), ("get rid of Safari", .quit("Safari")),
      ("kill the wifi", .wifi(false)), ("connect me to the wifi", .wifi(true)), ("bluetooth chalu kar de yaar", .bluetooth(true)), ("shut off bluetooth", .bluetooth(false)), ("stop playing", .media(.pause)), ("yeh gaana change kar", .media(.next)), ("skip this one", .media(.next)), ("kuch Arijit Singh ka laga de", .play("Arijit Singh")), ("put on some lofi", .play("lofi")), ("grab a screenshot", .screenshot), ("screen ka photo le", .screenshot), ("how much charge do I have left", .battery), ("charge kitna bacha hai", .battery), ("computer ko lock kar", .lock), ("I need the volume at 40", .volume(.to(40))), ("time bata", .time), ("bahar garmi hai kya Delhi mein", .weather("Delhi", tomorrow: false)), ("do I need an umbrella tomorrow in Mumbai", .weather("Mumbai", tomorrow: true))]
    var chat = ["kya haal hai", "I had a fight with Rahul", "Rahul ne mujhe message kiya tha kal", "mera phone band ho gaya", "I feel so low today", "Maa bahut gussa hai mujhse", "this song is so good", "kal exam hai yaar darr lag raha hai", "I hate my wifi", "should I text my ex", "Rahul is always late", "main bahut loud hoon kya", "what do you think about love", "mujhe screen dekhne ka mann nahi hai", "you talk too much", "I sent Rahul a message but no reply"]
    if part == 3 { // written after the model and its examples were settled, and never used to change them
      letters = [("yaar ek kaam kar, Rahul ko message kar", "Rahul Verma", ""), ("WhatsApp Rahul for me", "Rahul Verma", ""), ("Maa ke liye message hai", "Maa", ""), ("I have to tell Rahul something", "Rahul Verma", ""), ("ahul ko message karo", "Rahul Verma", ""), ("can u ping rahul verma real quick", "Rahul Verma", ""), ("start a WhatsApp message to Maa", "Maa", ""), ("Rahul ko WhatsApp karke bol ki project ready hai", "Rahul Verma", "project ready hai"), ("tell Maa not to wait for me for dinner", "Maa", "not to wait for me for dinner"), ("message Maa ki main hostel pahunch gaya", "Maa", "main hostel pahunch gaya"),
        ("could you let Maa know the train is delayed by two hours", "Maa", "the train is delayed by two hours"), ("Rahul ko keh de bhai kal lab hai", "Rahul Verma", "kal lab hai"), ("send Rahul the message see you at five", "Rahul Verma", "see you at five"), ("Maa ko good morning bol", "Maa", "good morning"), ("write to Rahul congrats on the job", "Rahul Verma", "congrats on the job"), ("Rahul ko batao assignment submit karna hai aaj", "Rahul Verma", "assignment submit karna hai aaj")]
      orders = [("volume neeche kar", .volume(.by(-15))), ("I want it louder", .volume(.by(15))), ("screen ko dim kar de", .brightness(.by(-15))), ("everything is too bright, go dark", .dark(true)), ("Photos app dikha", .open("Photos")), ("take me to Instagram", .open("Instagram")), ("Calculator band", .quit("Calculator")), ("I'm done with Safari, close it", .quit("Safari")), ("internet band kar de", .wifi(false)), ("headphones connect karne hain, bluetooth on kar", .bluetooth(true)), ("rok de gaana", .media(.pause)), ("wapas chala de gaana", .media(.play)), ("pichla wala gaana laga", .media(.previous)), ("play something by Taylor Swift", .play("Taylor Swift")), ("Shreya Ghoshal sunna hai", .play("Shreya Ghoshal")), ("laptop ko sula de", .sleep), ("battery khatam hone wali hai kya", .battery), ("Kolkata mein kitni garmi hai", .weather("Kolkata", tomorrow: false)), ("silence the laptop", .mute(true)), ("capture my screen", .screenshot)]
      chat = ["mood kharab hai yaar", "Maa ki yaad aa rahi hai", "I think Rahul is angry with me", "raat ko neend nahi aati", "my laptop is so slow these days", "you're funny", "aaj gym nahi gaya", "Rahul ko kya gift doon birthday pe", "I listened to music all day", "what should I tell Maa about my marks", "kal bahut baarish hui thi", "main padhai pe focus nahi kar pa raha", "do you ever sleep", "Instagram is a waste of time"]
    }
    var n = 0, spent = 0.0; let model = LocalTalker(); _ = await model.grasp("hello"); setbuf(stdout, nil)
    func fresh() -> (Brain, Box, Pretend) { let b = Box(), h = Pretend(), br = Brain(talker: Friend(model: model), book: Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-hard-\(getpid())/Notes.md")), planner: Fake(), post: b, hands: h); br.names = [Person(name: "Rahul Verma"), Person(name: "Maa"), Person(name: "Rohit Jain")]; return (br, b, h) }
    func same(_ a: String, _ b: String) -> Bool { a.lowercased().filter { $0.isLetter || $0.isNumber } == b.lowercased().filter { $0.isLetter || $0.isNumber } }
    if part == 0 || part == 3 { for (i, (said, who, words)) in letters.enumerated() where i >= 0 {
      n += 1; let t = Date(), (b, _, _) = fresh(), r = await b.answer(said), lines = r.shown.split(separator: "\n").map(String.init); spent += Date().timeIntervalSince(t)
      // = r.shown.split(separator: "\n").map(String.init)
      let ok = words.isEmpty ? !r.yesNo && r.asking && (r.shown.contains(who) || (who.hasSuffix("(You)") && (r.shown == "What should I write to you?" || r.shown == "Kya likhoon?"))) : r.yesNo && lines[0].contains(who) && same(lines.last ?? "", words)
      must(ok, "\"\(said)\" -> \(r.shown.replacing("\n", with: " / "))")
    } }
    if part != 0 {
      for (said, want) in orders { n += 1; let t = Date(), (b, _, _) = fresh(), got = await b.order(said); spent += Date().timeIntervalSince(t)
        let ok = switch (got, want) { case (.open(let a), .open(let b)), (.quit(let a), .quit(let b)): same(a, b); case (.play(let a), .play(let b)): a.lowercased().contains(b.lowercased()); default: got == want }
        must(ok, "\"\(said)\" -> \(got.map { "\($0)" } ?? "nothing")") }
      for said in chat { n += 1; let (b, box, hands) = fresh(), r = await b.answer(said); must(r.shown.hasPrefix("(") && box.sent.isEmpty && hands.log.isEmpty, "just talk: \"\(said)\" -> \(r.shown.replacing("\n", with: " / "))") }
    }
    print("\(n - wrong) of \(n) right, \(String(format: "%.1f", spent / Double(n))) s each")
  }

  /// `Jarvis --follow`: sentences that lean on the talk before them. What he takes them to mean, and what he would do.
  static func follow() async {
    let t = LocalTalker(); var n = 0; setbuf(stdout, nil)
    for (you, he, said, hope, act) in [("how many goals has Ronaldo scored till this date", "As of December 24, 2026, Cristiano Ronaldo has scored 992 career goals.", "and Messi?", "what about Messi", ""), ("Virat Kohli kitne saal ka hai", "Virat Kohli 38 years old है।", "aur Rohit Sharma?", "Rohit Sharma.*(saal|age|old|umar)", "lookUp"), ("Taj Mahal kisne banwaya", "Shah Jahan ने बनवाया था।", "and when", "(?=.*Taj Mahal)(?=.*(when|kab))", "lookUp"),
      ("how many goals has Ronaldo scored", "I don't know.", "Search the web and tell me.", "Ronaldo", "lookUp"), ("who is the CEO of Apple", "John Ternus.", "how old is he", "(Ternus|CEO of Apple)", "lookUp"), ("weather in Delhi", "16 degrees, clear.", "and Mumbai", "Mumbai", "weather"), ("capital of France", "Paris.", "what about Italy", "Italy", "lookUp"), ("Shah Rukh Khan ki umar kya hai", "61 साल।", "uski wife ka naam", "Shah Rukh", "lookUp"), ("Inception kaisi movie hai", "Mast है।", "kisne banayi thi", "Inception", "lookUp"),
      ("volume kam kar", "Volume 40 percent।", "aur kam", "volume", "volume"), ("open Safari", "Opened Safari.", "now close it", "Safari", "quit"), ("play Kesariya", "Here you go.", "pause it", "", "media"), ("I had a fight with Kabir", "Oh no.", "he is so rude", "Kabir", "talk"), ("mera exam accha gaya", "अरे वाह!", "thank you yaar", "", "talk"), ("I'm hungry", "Go eat something!", "nothing at home", "", "talk"), ("who won the match", "India won.", "that's great", "", "talk")] {
      n += 1; let whole = Letter.clean(await t.standalone(Letter.clean(said, message: true), after: [Turn(you: you, jarvis: he)])), m = Grasp.read(await t.grasp(whole), of: whole)
      must((act.isEmpty || "\(m)".contains(act)) && (hope.isEmpty || whole.range(of: hope, options: [.regularExpression, .caseInsensitive]) != nil), "\"\(you)\" ... \"\(said)\" -> \"\(whole)\" -> \(m)")
    }
    print("\(n - wrong) of \(n) right")
  }

  /// `Jarvis --route 0|1`: half of the everyday lines through the real sorter.
  static func route(_ half: Int) async {
    let talk = "Kaise ho? How are you?|main thak gaya hoon yaar|I'm bored|tell me a joke|ek joke suna na|aaj boss ne bahut daanta sabke saamne|kya karu phir|tum kaun ho|thank you yaar|chai ya coffee?|cricket ya football?|mujhe neend nahi aa rahi|I got the job!!|meri gf se jhagda ho gaya|theek hai, good night|tell me about yourself|what's the meaning of life|mummy ne phone kiya tha|Rahul is so annoying|I talked to my boss today|bolo kuch|haan|no way|should I buy a new phone|kya chal raha hai|you are useless|explain gravity simply|office mein bahut kaam tha|I love this song|mera birthday hai aaj|aaj meeting bahut boring thi|I forgot my keys at home|I finished my work finally|khana kha liya|tell me something funny|ask me anything|tell me about Rahul|text to speech is cool|I want to tell you something".split(separator: "|").map { (String($0), "chat") }
    let jobs = [("note down that the rent is 18000", "note"), ("yaad rakhna meri car ki service March mein hai", "note"), ("likh lo ki doodh wale ko 500 dene hain", "note"), ("what did I tell you about the rent", "recall"), ("maine car ke baare mein kya bola tha", "recall"), ("mera locker number kya hai", "recall"), ("remind me at 6 to call Maa", "remind"), ("kal subah 9 baje gym yaad dilana", "remind"), ("add dentist to my calendar on Monday at 4", "remind"),
      ("what are my reminders", "agenda"), ("aaj kya kya karna hai", "agenda"), ("do I have any meetings tomorrow", "agenda"), ("kal ka plan kya hai", "agenda"), ("mark the milk reminder done", "change"), ("gym wala reminder ho gaya", "change"), ("delete the note about rent", "change"), ("cancel my 6 pm reminder", "change"),
      ("Rahul ko bolo main late hoon", "message"), ("tell Rahul on WhatsApp I'm late", "message"), ("any new messages", "inbox"), ("Rahul ne kya likha", "inbox"), ("did anyone text me", "inbox"), ("send a message to Priya", "message"), ("tell my brother I will be late", "message"), ("ask Rahul if he is coming", "message"), ("Maa ko message karna hai", "message"), ("open Spotify", "mac"), ("bluetooth band karo", "mac"), ("weather in Delhi", "mac"), ("aaj ki news batao", "mac"), ("who won the cricket match yesterday", "web"), ("who is the prime minister of Japan", "web"), ("latest iPhone ki price kya hai", "web"), ("click the blue button", "control")]
    var n = 0
    for (i, (q, want)) in (talk + jobs).enumerated() where i % 2 == half { n += 1; let got = await Brain.want(q); must(got == want, "\(q) -> \(got), wanted \(want)") }
    print("\(n - wrong) of \(n) right")
  }

  /// `Jarvis --dry "line" "line" ...`: a conversation with your real chats and contacts, but nothing can be sent.
  static func dry(_ lines: [String]) async {
    final class Dry: Post {
      let real = MacPost()
      func people(whatsApp: Bool) async throws -> [Person] { try await real.people(whatsApp: whatsApp) }
      func recent() async throws -> [Latest] { try await real.recent() }
      func whatsApp(_ t: String, to p: Person) async throws { print("   [would now send \"\(t)\" to \(p.label)]") }
      func iMessage(_ t: String, to p: Person) async throws { print("   [would now send an iMessage \"\(t)\" to \(p.label)]") }
    }
    let post = Dry(), t = Date(), names = await post.real.names().count; print("names to listen for: \(names), read in \(String(format: "%.2f", Date().timeIntervalSince(t))) s")
    let brain = Brain(talker: LocalTalker(), planner: MacPlanner(), post: post, hands: MacHands())
    for l in lines { print("> \(l)\n   \(await brain.answer(l).shown.replacing("\n", with: " / "))") }
  }

  /// `Jarvis --open-chats`: opens a few chats that have nothing unread, the way sending does, then your own. Types and sends nothing, prints no name.
  static func openChats() async {
    do {
      let rows = try await WhatsApp.rowsNow(), read = rows.filter { !$0.value.contains("unread") && !$0.name.hasSuffix("(You)") }
      for (i, r) in read.prefix(5).enumerated() {
        let twin = rows.filter { $0.name == r.name }.count > 1, t = Date()
        do { try await WhatsApp.goTo(Person(name: r.name, mark: twin ? Latest(name: r.name, row: r.value)?.time : nil), search: i >= 3); print("chat \(i + 1): right chat open\(twin ? " (one of two with that name)" : "")\(i >= 3 ? ", found by searching" : "") in \(String(format: "%.1f", Date().timeIntervalSince(t))) s") }
        catch { print("chat \(i + 1): FAILED \("\(error)".prefix(while: { $0 != "(" })) \(WhatsApp.why(r.name))") }
      }
      if let own = rows.first(where: { $0.name.hasSuffix("(You)") }) { try await WhatsApp.goTo(Person(name: own.name)); print("back in your own chat") }
    } catch { print("\(error)") }
  }

  /// `Jarvis --note-to-self "text"`: the real question, the real yes and the real sending, but only ever to your own "(You)" chat.
  /// Then what reading sees, as counts only: never a name or a word.
  static func noteToSelf(_ text: String) async {
    let t = Date(), post = MacPost(), brain = Brain(talker: LocalTalker(), book: Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-note-to-self")), planner: MacPlanner(), post: post, hands: MacHands())
    _ = await brain.answer("Send a message to myself on WhatsApp.")
    let asked = await brain.answer(text)
    guard asked.yesNo, asked.shown.contains("(You)"), asked.shown.contains("\"\(text)\"") else { return print("he did not ask properly, nothing sent") }
    let done = await brain.answer("yes, send it")
    print(done.shown.hasPrefix("Sent to") ? "sent" : "FAILED: \(done.shown)", "in \(String(format: "%.1f", Date().timeIntervalSince(t))) s")
    if let rows = try? WhatsApp.rows(), let read = try? await post.recent() { print("rows \(rows.count), understood \(read.count), with unread \(read.filter { $0.unread > 0 }.count), rows that say unread \(rows.filter { $0.value.contains("unread") }.count)") }
  }
}
