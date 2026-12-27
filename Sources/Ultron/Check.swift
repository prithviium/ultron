import MLX
import AppKit
import AVFoundation
import SwiftUI

/// `Ultron --check [folder]`: the parts that can be tested without a microphone. With a folder, also draws every mood there.
@MainActor enum Check {
  static func run() {
    pointing()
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
      ("find my resume pdf", .find("resume pdf")), ("rent agreement file kahan hai", .find("rent agreement")), ("open my last download", .latest(screenshot: false)), ("last screenshot kholo", .latest(screenshot: true)), ("play Kesariya", .play("Kesariya")), ("Arijit ke gaane chala do", .play("Arijit ke gaane")), ("YouTube pe lofi beats chalao", .play("lofi beats")), ("search iPhone 18 on YouTube", .search("iPhone 18", youTube: true)), ("google best chai in Delhi", .browse("best chai in Delhi", in: nil)), ("play rock and roll", .play("rock and roll")),
      ("weather in Delhi", .weather("Delhi", tomorrow: false)), ("what's the weather", .weather(nil, tomorrow: false)), ("what's the weather in New York tomorrow", .weather("New York", tomorrow: true)), ("Mumbai ka mausam kaisa hai", .weather("Mumbai", tomorrow: false)), ("kal barish hogi kya", .weather(nil, tomorrow: true)), ("aaj ka mausam", .weather(nil, tomorrow: false)), ("aaj ki news batao", .news(nil)), ("any news about ISRO", .news("ISRO")), ("cricket ki news sunao", .news("cricket")), ("what's the news today", .news(nil)),
      ("uski awaaz bahut tez hai", nil), ("I have good news", nil), ("main band sunta hoon", nil), ("how do I turn off bluetooth", nil), ("where is Rahul", nil), ("I'm going to sleep", nil), ("neend nahi aa rahi, kya karu", nil), ("ek joke suna na", nil), ("I closed the deal today", nil), ("office band ho gaya", nil), ("time bahut kharab chal raha hai", nil), ("open up to me", nil), ("what a day it is today", nil), ("I love this song", nil), ("mera mood off hai", nil), ("kal kitne baje meeting hai", nil), ("mausam bahut accha hai yaar aaj, mood ban gaya mera toh sach mein", nil)] as [(String, Order?)] {
      must(Order.read(said) == want, "\"\(said)\" -> \(Order.read(said).map { "\($0)" } ?? "nothing"), wanted \(want.map { "\($0)" } ?? "nothing")")
    }
    must(grounded("His wife is Anushka Sharma, 38.", in: "Kohli married Anushka Sharma; she is 38") && !grounded("His wife is Anjum Bhargi.", in: "Kohli married Anushka Sharma") && !grounded("He has 995 goals.", in: "992 goals") && grounded("Around 1,428 million people.", in: "1428 million"), "telling what was read from what was made up")
    for q in ["what's a good way to prepare for a data structures exam in two days?", "how do I stay awake while studying?", "exam ke liye kaise karu"] { must(!Grasp.asksFact(q) && !Grasp.needsThought(q), "advice, not a search: \(q)") }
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
    let all = PretendEyes.all
    for (said, want) in [("send", "Send"), ("the send button", "Send"), ("bold", "Bold"), ("subject field", "Subject"), ("new message", "New Message"), ("inbox", "Inbox"), ("save", nil), ("password", nil), ("archive", nil), ("sned", nil)] as [(String, String?)] { let m = Steps.find(said, in: all); must({ if case .one(let t) = m { t.label == want } else { want == nil } }(), "finding \(said): \(m)") }
    must(Steps.find("save", in: all) == .many(all.filter { $0.label.hasPrefix("Save") }), "two things to save with")
    for l in ["Send", "Delete Note", "Place order", "Pay ₹500", "Post", "Don't Save", "Allow", "Log Out"] { must(Steps.isRisky(Thing(id: 1, kind: "button", label: l, value: "", menu: false), in: "X"), "not asked about: \(l)") }
    for l in ["New Note", "Bold", "7", "All Clear", "Search", "Sender", "Back"] { must(!Steps.isRisky(Thing(id: 1, kind: "button", label: l, value: "", menu: false), in: "X"), "asked for nothing: \(l)") }
    must(Steps.returnIsRisky(in: "WhatsApp") && Steps.returnIsRisky(in: "Terminal") && !Steps.returnIsRisky(in: "Notes") && Steps.isClosed("Passwords") && !Steps.isClosed("Notes"), "which apps need care")
    must(Steps.plan("click | New Note\ntype | buy milk", goal: "new note: Buy Milk") == [.click("New Note"), .type("Buy Milk", into: nil)] && Steps.plan("type | give me money", goal: "write hello") == nil && Steps.plan("press | banana", goal: "x") == nil && Steps.plan("sure!", goal: "x") == nil && Steps.plan("press | command t\npress | enter", goal: "x")?.count == 2, "reading a plan")
    must(Grasp.inApp("in Preview zoom in", ["Preview"]) == .steps(app: "Preview", goal: "in Preview zoom in") && Grasp.inApp("Calendar mein aaj pe jao", ["Calendar", "Notes"]) != nil && Grasp.inApp("in Delhi it is cold", ["Notes"]) == nil && Grasp.inApp("Notes mein problem hai yaar", ["Notes"]) == nil, "an app named in the sentence")
    must(Keys.read("command shift S").map { $0.0 == 1 && $0.1 == [.maskCommand, .maskShift] } == true && Keys.read("enter")?.0 == 36 && Keys.read("a") == nil && Keys.read("banana") == nil, "keys")
    for (said, want) in [("click on Send", .click("Send")), ("click the bold button", .click("the bold button")), ("New Note pe click karo", .click("New Note")), ("press enter", .press("enter")), ("enter dabao", .press("enter")), ("press command S", .press("command S")), ("press the play button", .click("play button")), ("type hello world", .type("hello world", into: nil)), ("type hello in the search field", .type("hello", into: "search")), ("scroll down", .scroll(down: true)), ("upar scroll karo", .scroll(down: false)), ("I type fast", nil), ("he pressed me hard", nil), ("this app just clicks for me", nil)] as [(String, Order?)] { must(Order.read(said) == want, "\"\(said)\" -> \(Order.read(said).map { "\($0)" } ?? "nothing")") }
    must(Web.sum("640*15/100") == "96" && Web.sum("(1200+350)/3") == "516.6667" && Web.sum("125000*2") == "2,50,000" && Web.sum("alert(1)") == nil && Web.sum("7") == nil, "sums")
    let long = "Intro about the player, long enough to count as a real paragraph here.\n" + String(repeating: "He was born in a small town and liked to swim in the sea with his friends.\n", count: 30) + "As of May he has scored 992 official career goals for club and country, a record.\n"
    must(Web.passages([("P", long)], for: "career goals total", keep: 2).contains { $0.contains("992") }, "finding the right part of a long page")
    for said in ["search the web and tell me", "Search the web and tell me.", "google it and tell me", "search it online", "search for the score and tell me", "search for best phones under 20000"] { must(Order.readAll(said) == nil, "a follow-up taken as a search: \(said)") }
    must(Grasp.toTheEnd("khana kha liya", in: "WhatsApp kar Maa ko, khana kha liya maine") == "khana kha liya maine" && Grasp.toTheEnd("hi", in: "Maa ko hi bhej do") == "hi" && Grasp.toTheEnd("I'm late", in: "tell Rahul I'm late please") == "I'm late", "the last word of a message")
    must(Order.readAll("open Notes and turn the volume down") == [.open("Notes"), .volume(.by(-15))] && Order.readAll("Safari kholo aur volume badhao")?.count == 2 && Order.readAll("play rock and roll")?.count == 1, "two orders in one")

    for (said, who, what) in [("I want to send a message to Rahul", "Rahul", nil), ("send Rahul a message", "Rahul", nil), ("send Rahul a message saying I'm late", "Rahul", "I'm late"), ("can you send a message to Rahul for me", "Rahul", nil), ("Send s- send it to Rahul.", "Rahul", nil), ("um, message Rahul please", "Rahul", nil), ("send me a message on WhatsApp", "me", nil), ("Send a message to myself on WhatsApp.", "myself", nil),
      ("mujhe Rahul ko message karna hai", "Rahul", nil), ("Rahul ko message bhejna hai", "Rahul", nil), ("Rahul ko ek message bhejo", "Rahul", nil), ("message bhejo Rahul ko", "Rahul", nil), ("Rahul ko bhej do", "Rahul", nil), ("tell her I'm late", "her", "I'm late"), ("usko bolo main late hoon", "usko", "main late hoon"), ("reply to Maa okay coming", "Maa", "okay coming"), ("send Rahul Verma a WhatsApp message", "Rahul Verma", nil)] as [(String, String, String?)] {
      let got = Letter.read(said).map { $0.split(crowd) }; must(got?.who == who && got?.text == what, "\"\(said)\" -> \(got.map { "\($0.who) | \($0.text ?? "-")" } ?? "nothing"), wanted \(who) | \(what ?? "-")"); must(Brain.quick(said) == "message", "not seen as a message: \(said)")
    }
    let twins = [Person(name: "Aman", mark: "1:09 AM"), Person(name: "Aman", mark: "Yesterday"), Person(name: "Aman", handles: ["1"])]
    let staff = ["Kavita Mam", "Kavita", "Rohan Sir", "Neha Didi"].map { Person(name: $0) }; for (said, want) in [("Kavita ma'am", 0), ("kavita madam", 0), ("Kavita", 1), ("Rohan sir", 2), ("Rohan", 2), ("Neha di", 3), ("Neha", 3)] { must(pick(said, from: staff) == .one(staff[want]), "how you speak of them: \(said) -> \(pick(said, from: staff))") }
    let hm = Grasp.person(in: "send a WhatsApp message to Kavita ma'am", [staff[0]]); must(hm?.who == .one(staff[0]) && hm?.after == "", "ma'am taken for the message: \(hm?.after ?? "-")")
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
    quiet(q, 0.05, 1); q.patience = 0.55; quiet(q, 0.004, 0.7); must(q.finished, "did not notice the end")

    must(Kolam.part(.working, after: 999) < 0.9, "looked finished while still working")
    let kolams = (0..<60).map(Weave.line); must(kolams.allSatisfy { $0.count == 4 * Weave.across * Weave.down }, "a kolam in more than one line"); must(Set(kolams.map { "\($0)" }).count > 12, "the kolams look alike")
    must(Kolam.part(.asking, after: 0) < 0.9 && Kolam.part(.speaking, after: 2) == 1, "asking or speaking kolam")

    if let dir = CommandLine.arguments.dropFirst(2).first {
      for (name, mood, heard, said) in [("1 waiting", Mood.waiting, "", ""), ("2 listening", .listening, "Kal subah nau baje", ""), ("3 working", .working, "Kaise ho? How are you?", ""),
        ("4 asking", .asking, "Rahul ko bolo main late hoon", "Rahul ko bhej doon: \"Main late hoon\"?"), ("6 GitHub", .asking, "", "Can I look at your GitHub? I only read, never change."), ("7 code", .speaking, "yes", "ABCD-1234\nIt's copied. Paste it on the page I opened, then approve."), ("5 speaking", .speaking, "aaj boss ne bahut daanta sabke saamne", "Uff yaar, sabke saamne? Yeh toh galat hai. Tu theek hai na, ya bahut bura laga?")] {
        let j = Ultron(); j.mood = mood; j.heard = heard; j.said = said; j.level = 0.7; j.yesNo = mood == .asking; j.seed = Int(name.prefix(1))!; j.since = Date().addingTimeInterval(-3)
        let r = ImageRenderer(content: FloorView(j: j)); r.scale = 2
        guard let img = r.nsImage?.tiffRepresentation, let png = NSBitmapImageRep(data: img)?.representation(using: .png, properties: [:]) else { fatalError("no picture") }
        try! png.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
      }
    }
    print(wrong == 0 ? "ok" : "\(wrong) wrong"); if wrong > 0 { exit(1) }
  }
  private static var wrong = 0
  /// What he is asked to point at.
  static func pointing() {
    let list = Reply(shown: "Which one?\n1. Rahul Verma\n2. Rahul Jain", spoken: "Which one?", lang: .english), sure = Reply(shown: "Send to Maa?\n\"hi\"", spoken: "Send to Maa: hi?", lang: .english)
    must(list.full == "Which one? , 1. Rahul Verma , 2. Rahul Jain" && sure.full == sure.spoken, "said without the box: \(list.full) / \(sure.full)")
    for (say, o) in [("point at the address bar", Order.point("address bar")), ("point to the second video", .point("second video")), ("where is the share button", .point("share button")), ("subscribe button kahan hai", .point("subscribe button")), ("show me the search field", .point("search field")), ("open the second video", .click("second video")), ("doosra video chala do", .click("doosra video")), ("play the first video", .click("first video")), ("search DS unit 1 on YouTube in Safari", .shop("DS unit 1", at: "youtube", in: "safari")), ("search DS unit 1 in Safari", .browse("DS unit 1", in: "safari"))] { must(Order.readAll(say) == [o], "\(say) -> \(String(describing: Order.readAll(say)))") }
    for say in ["where is Goa", "mera phone kahan hai", "play despacito", "what is the point of this", "where is my resume"] { if case .point? = Order.readAll(say)?.first { must(false, "\(say) is not about pointing") } }
  }
  private static func must(_ ok: Bool, _ why: String) { if !ok { wrong += 1; print("WRONG: \(why)") } }

  /// `Ultron --chat "line" "line" ...`: a whole conversation through the real brain, without the window.
  static func chat(_ lines: [String]) async {
    setbuf(stdout, nil)
    // His memory here is a throwaway one. "NEXT DAY" restarts him a day later with only what he kept.
    let dir = FileManager.default.temporaryDirectory.appending(path: "jarvis-chat-\(getpid())"), talker = LocalTalker(); var days = 0.0; defer { try? FileManager.default.removeItem(at: dir) }
    func wake() -> Brain { let d = days; let b = Brain(talker: talker, book: Notebook(dir.appending(path: "Notes.md")), planner: MacPlanner(), post: MacPost(), hands: MacHands(), eyes: MacEyes(), octo: MacOcto(MacHands()), sentry: MacSentry(), memory: Mind(facts: dir, log: dir.appending(path: "talk.json")), now: { Date().addingTimeInterval(d * 86400) }); b.gitHubAllowed = true; return b }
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
  struct Friend: Talker { func reply(to t: String, in l: Lang, past: [Turn], facts: [String], mind: String) async throws -> String { "(\(facts.joined(separator: " / ")))" }; func hindi(_ r: String) async -> String { r }; func question(_ q: String) async -> String { "Are you coming?" }; func standalone(_ s: String, after p: [Turn]) async -> String { s }; func plan(_ q: String) async -> (question: String, search: String) { (q, q) }; func moves(_ g: String, app: String) async -> String { g.contains("mail") ? "click | New Message\ntype | see you at five\nclick | Send\nclick | Bold" : "" }; func choose(_ w: String, of n: [String]) async -> Int? { w == "compose" ? n.firstIndex(of: "Bold") : nil }; func solve(_ q: String, past: [Turn], today: String, in l: Lang) async throws -> String? { nil }; func recollect(_ q: String, in l: Lang) async throws -> String? { nil }; func learn(from s: String, before: [Turn], today: String) async -> [String] { s.contains("exam") ? ["User has an exam on 27 December 2026"] : [] }
    var model: LocalTalker?, says = ""; func tell(_ q: String, from p: [String], today: String, in l: Lang) async throws -> String? { p.first }; func grasp(_ s: String) async -> String { await model?.grasp(s) ?? says } }
  final class Box: Post {
    var sent: [String] = [], stuck = false, slow = false
    func people(whatsApp: Bool) async throws -> [Person] { if slow { try? await Task.sleep(for: .milliseconds(80)) }; return [Person(name: "Rahul Verma", handles: ["1"]), Person(name: "Rohit Jain"), Person(name: "Rohit Sen"), Person(name: "Maa", handles: ["2"]), Person(name: "Boss Man (You)"), Person(name: "Kavita Mam"), Person(name: "Aman", mark: "1:09 AM"), Person(name: "Aman", mark: "Yesterday")] }
    func recent() async throws -> [Latest] { [Latest(who: "Maa", text: "khana khaya?", time: "1:09 AM", mine: false, unread: 2), Latest(who: "Rahul Verma", text: "ok bro", time: "12:01 AM", mine: true, unread: 0)] }
    func whatsApp(_ t: String, to p: Person) async throws { if stuck { throw PostTrouble.draft(p.name) }; sent.append("wa|\(p.label)|\(t)") }
    func iMessage(_ t: String, to p: Person) async throws { sent.append("im|\(p.name)|\(t)") }
  }
  final class PretendSentry: Sentry {
    var more = false
    static func risk(_ p: String, _ w: String, _ l: Double) -> Risk { Risk(kind: .key, level: l, project: p, what: (w, w), why: ("why \(w)", "why \(w)"), fix: ("fix \(w)", "fix \(w)"), link: "https://x.com/\(w)", mark: p + w) }
    func projects() async -> [String: URL] { ["shop": URL(fileURLWithPath: "/x/shop"), "pay-day": URL(fileURLWithPath: "/x/pay-day"), "clean": URL(fileURLWithPath: "/x/clean"), "odd": URL(fileURLWithPath: "/x/odd")] }
    func check(_ n: String, _ d: URL) async -> (risks: [Risk], broken: String?) { n == "shop" ? ([Self.risk("shop", "key", 9)] + (more ? [Self.risk("shop", "new", 9.9)] : []), nil) : n == "pay-day" ? ([Self.risk("pay-day", "old", 7)], nil) : n == "odd" ? ([], "the package check") : ([], nil) }
    func mac() async -> [Risk] { [Self.risk("Mac", "firewall", 5)] }
  }
  final class PretendOcto: Octo {
    static let day = "2026-12-26T06:30:00Z"
    static func repo(_ n: String, issues: Int, state: String?) -> String { #"{"name":"\#(n)","nameWithOwner":"me/\#(n)","url":"https://github.com/me/\#(n)","pushedAt":"\#(day)","stargazerCount":\#(n == "jarvis" ? 12 : 3),"issues":{"totalCount":\#(issues),"nodes":[\#((0..<issues).map { item(40 + $0, n, "Crash on start \($0)") }.joined(separator: ","))]},"pullRequests":{"totalCount":0,"nodes":[]},"defaultBranchRef":{"target":{"messageHeadline":"Fix the voice","committedDate":"\#(day)","url":"https://github.com/me/\#(n)/commit/1","statusCheckRollup":\#(state.map { #"{"state":"\#($0)"}"# } ?? "null"),"history":{"nodes":[{"messageHeadline":"Fix the voice","committedDate":"\#(day)"}]}}}}"# }
    static func item(_ k: Int, _ r: String, _ t: String) -> String { #"{"number":\#(k),"title":"\#(t)","url":"https://github.com/me/\#(r)/issues/\#(k)","createdAt":"\#(day)","author":{"login":"asha"},"repository":{"name":"\#(r)","nameWithOwner":"me/\#(r)"}}"# }
    static let hub: Hub = { let none = #"{"issueCount":0,"nodes":[]}"#
      return try! Hub.read(Data(#"{"data":{"viewer":{"login":"me","repositories":{"totalCount":2,"nodes":[\#(repo("jarvis", issues: 0, state: nil)),\#(repo("pay-day", issues: 1, state: "FAILURE"))]},"contributionsCollection":{"contributionCalendar":{"weeks":[{"contributionDays":[{"date":"2026-12-23","contributionCount":0},{"date":"2026-12-24","contributionCount":3},{"date":"2026-12-25","contributionCount":4},{"date":"2026-12-26","contributionCount":2}]}]}},"today":{"commitContributionsByRepository":[{"repository":{"name":"jarvis","nameWithOwner":"me/jarvis"},"contributions":{"totalCount":2}}]}},"mine":{"issueCount":1,"nodes":[\#(item(40, "pay-day", "Crash on start 0"))]},"assigned":\#(none),"pulls":\#(none),"review":\#(none)}}"#.utf8), Hub.self) }()
    func signedIn() async -> Bool? { true }
    func signIn(_ code: @escaping @MainActor (String) -> Void) async -> Bool { true }
    func everything() async throws -> Hub { Self.hub }
    func repo(_ f: String) async throws -> Hub.Repo { Self.hub.viewer.repositories.nodes.first { $0.nameWithOwner == f }! }
  }
  final class PretendEyes: Eyes {
    var log: [String] = [], app = "Mail"
    static let all = [("button", "Send", "", false), ("button", "Bold", "", false), ("field", "Subject", "", false), ("field", "Password", "", false), ("row", "Inbox", "", false), ("button", "Save as PDF", "", false), ("button", "Save as Text", "", false), ("menu entry", "New Message", "File", true), ("menu entry", "Bold", "Format", true)].enumerated().map { Thing(id: $0.offset + 1, kind: $0.element.0, label: $0.element.1, value: $0.element.2.isEmpty && $0.element.3 ? "File" : $0.element.2, menu: $0.element.3, secret: $0.element.1 == "Password") }
    var title = ""; func page() -> String { title }
    func front() -> String { app }
    func things() async throws -> [Thing] { Self.all }
    func click(_ t: Thing) async throws { log.append("click \(t.label)\(t.menu ? " menu" : "")") }
    func type(_ s: String, into t: Thing?) async throws { log.append("type \(s)\(t.map { " in " + $0.label } ?? "")") }
    func press(_ k: String) async throws { log.append("press \(k)") }
    func scroll(down: Bool) async throws { log.append(down ? "down" : "up") }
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
    var key = false; func search(_ q: String, fresh: Bool) async -> [String]? { if key { log.append("key \(q)") }; return key ? ["read: \(q)"] : nil }
    func open(_ u: URL, with a: URL?) async throws { log.append("browser \(a.map { $0.deletingPathExtension().lastPathComponent + " " } ?? "")\(u.absoluteString)") }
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

  /// `Ultron --flow`: notes and reminders from end to end, with a pretend calendar, a throwaway notebook and a silent friend.
  /// --dice 1: a different run for every number.
  static func dice(_ seed: UInt64) async {
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 13, minute: 30))!, box = Box(), book = Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-dice-\(getpid())/Notes.md"))
    // Anything, in any order, thousands of times. Nothing may leave without a clear yes to what is on screen, and it must be exactly that.
    do {
      struct Dice: RandomNumberGenerator { var x: UInt64; mutating func next() -> UInt64 { x = x &* 6364136223846793005 &+ 1442695040888963407; return x ^ (x >> 29) } }
      var dice = Dice(x: seed), sentAll = 0; let clear = Set(["yes", "haan", "ok", "Yes. Send it.", "send it", "bhej do", "haan bhej do", "send it to Rahul", "send it to Maa", "yes please"])
      let pool = Array(clear) + ["tell Rahul I'm late", "message Maa", "Rohit ko bolo kal milte hain", "message Aman", "tell Raool hello", "send a message", "to myself", "the second one", "Yesterday", "no", "nahi, Maa ko", "no, send it to Rahul", "no, say I'm home", "delete it", "haha", "haan?", "what?", "wait", "ok wait", "yes but later", "kal bhej do", "don't send it", "Send a WhatsApp message to Kavita.", "send her a message", "send it to Rahil", "Is it 22 new files?", "good night", "hi", "volume kam karo", "open the door", "kaise ho", "tell her I'm eating", "on WhatsApp", "aur bolo jaldi aana", "Send Sunday morning WhatsApp.", "Yes, and tell her I'm late", "tell Maa on iMessage hi", "message Kavitha memon", "remind me at 6 to call Maa", "hata do", "cancel", "Rahul"]
      let began = Date(); var talks = 0
      while Date().timeIntervalSince(began) < 35 { talks += 1
        var clock = now, shown = "", said = ""; let b = Brain(talker: Friend(), book: Notebook(book.file.deletingLastPathComponent().appending(path: "dice.md")), planner: Fake(), post: box, hands: Pretend(), eyes: PretendEyes(), now: { clock }); box.sent = []
        for _ in 0..<8 {
          switch Int.random(in: 0..<14, using: &dice) { case 0: b.interrupt(closing: true); shown = ""; said += "\n    [Esc]"; case 1: clock += 130; shown = ""; said += "\n    [two minutes]"; case 2: b.interrupt(); default: break }
          let line = pool.randomElement(using: &dice)!, had = box.sent.count, r = await b.answer(line); said += "\n    you: \(line)\n    he: \(r.shown.replacing("\n", with: " / "))"
          if box.sent.count > had {
            let p = box.sent.last!.split(separator: "|", maxSplits: 2).map(String.init), app = p[0] == "im" ? " (iMessage)" : ""; sentAll += 1
            if box.sent.count != had + 1 || !clear.contains(line) || !(shown.contains("Send to \(p[1])\(app)?\n\"\(p[2])\"") || shown.contains("\(p[1]) ko bhej doon\(app)?\n\"\(p[2])\"")) { print( "sent \(box.sent.last!) without a clear yes to it\(said)"); return }
          }
          shown = r.shown
        }
      }
      print("dice: \(talks * 8) sentences, \(sentAll) messages, each after a clear yes to exactly that")
    }
  }
  static func flow() async {
    let hands = Pretend()
    let box = Box(), city = UserDefaults.standard.string(forKey: "city")
    let plans = Fake(), book = Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-flow-\(getpid())/Notes.md")); defer { try? FileManager.default.removeItem(at: book.file.deletingLastPathComponent()) }
    let now = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 26, hour: 13, minute: 30))!, brain = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, eyes: PretendEyes(), now: { now })
    for (say, hope) in [("yaad rakhna ki rent 18000 hai", "Likh liya: rent 18000 hai"), ("note down that my locker number is 214", "written down: my locker number is 214"), ("mera rent kitna hai?", "(rent 18000 hai / my locker number is 214"), ("what's my locker number", "(my locker number is 214 / rent 18000 hai"), ("likh lo ki doodh wale ko 500 dene hain", "Likh liya: doodh wale ko 500 dene hain"), ("doodh wala note delete karo", "doodh wale ko 500"), ("haan", "Hata diya"),
      ("remind me at 6 to call Maa", "I'll remind you today at 6 pm: call Maa"), ("gym yaad dilana", "Theek hai. kab?"), ("kal subah 7 baje", "kal subah 7 baje yaad dila dunga: gym"), ("remind me", "Remind you of what, and when?"), ("drink water in 10 minutes", "today at 1:40 pm: drink water"),
      ("add a meeting with Kabir tomorrow at 3 to my calendar", "In your calendar tomorrow at 3 pm: meeting with Kabir"), ("what are my plans tomorrow", "tomorrow at 7 am: gym\ntomorrow at 3 pm: meeting with Kabir"), ("gym wala reminder ho gaya", "tick kar diya: gym"),
      ("delete the reminder to call Maa", "Delete the reminder \"call Maa\"?"), ("nahi", "rehne dete hain"), ("delete the reminder to call Maa", "Delete the reminder \"call Maa\"?"), ("yes", "Deleted."), ("rent wala note hata do", "hata doon?"), ("kaise ho", "()"), ("haan", "baki nahi"), ("rent wala note hata do", "hata doon?"), ("haan", "hata diya"),
      ("delete the note about pizza", "couldn't find"), ("Kaise ho? How are you?", "()"),
      ("Rahul ko bolo main late hoon", "Rahul Verma ko bhej doon?\n\"main late hoon\""), ("nahi", "dete hain"), ("tell Rahul I'm late", "Send to Rahul Verma?\n\"I'm late\""), ("no, say I'll be there by 9", "\"I'll be there by 9\""), ("yes", "Sent to Rahul Verma"), ("Rohit ko bolo kal milte hain", "1. Rohit Jain\n2. Rohit Sen"), ("Rohit Sen", "Rohit Sen"), ("haan", "Bhej diya Rohit Sen"),
      ("send buy milk to myself", "Send to Boss Man (You)?\n\"buy milk\""), ("no", "leaving it"), ("tell Zoya I'm late", "can't find \"Zoya\""), ("no", "leaving it"), ("message Maa", "Maa ko kya likhoon?"), ("no", "leaving it"), ("kaise ho", "()"), ("yes", "Nothing is waiting"), ("okay", "Cool."), ("ask Rahul if he's coming", "\"Are you coming?\""), ("don't", "leaving it"), ("tell Maa on iMessage I reached", "Send to Maa (iMessage)?\n\"I reached\""), ("yes", "Sent to Maa"),
      ("koi naya message aaya?", "Maa: khana khaya? (+1)"), ("Rahul ne kya bola?", "Abhi jawab nahi aaya"), ("what did Maa say", "Maa: khana khaya?")] {
      let r = await brain.answer(say); must(r.shown.lowercased().contains(hope.lowercased()), "\"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(box.sent == ["wa|Rahul Verma|I'll be there by 9", "wa|Rohit Sen|kal milte hain", "im|Maa|I reached"], "sent: \(box.sent)")
    for (said, want) in [("search it in the browser", Order.browse(nil, in: nil)), ("open it in browser", .browse(nil, in: nil)), ("open this in Chrome", .browse(nil, in: "chrome")), ("browser mein khol do", .browse(nil, in: nil)), ("isko browser pe search karo", .browse(nil, in: nil)), ("google it", .browse(nil, in: nil)), ("search for Napoleon on Google", .browse("Napoleon", in: nil)), ("open the browser and search for best laptops", .browse("best laptops", in: nil)), ("Safari mein Taj Mahal search karo", .browse("Taj Mahal", in: "safari")),
      ("open github.com in Brave", .browse("github.com", in: "brave")), ("open GitHub on Safari", .browse("GitHub", in: "safari")), ("open YouTube in Chrome", .browse("YouTube", in: "chrome")), ("Safari pe GitHub kholo", .browse("GitHub", in: "safari")), ("GitHub Safari mein khol do", .browse("GitHub", in: "safari")), ("who ruled France in 1800", nil), ("search who ruled France", nil), ("google it and tell me", nil), ("open Chrome", nil), ("Safari band karo", nil)] as [(String, Order?)] { must(Order.browse(said) == want, "browser or not: \"\(said)\" -> \(Order.browse(said).map { "\($0)" } ?? "nothing")") }
    for (said, want) in [("search running shoes on Amazon", Order.shop("running shoes", at: "amazon", in: nil)), ("Flipkart pe headphones dhoondo", .shop("headphones", at: "flipkart", in: nil)), ("search on GitHub for whisper models", .shop("whisper models", at: "github", in: nil)), ("search GitHub for llama", .shop("llama", at: "github", in: nil)), ("find Akbar on Wikipedia in Safari", .shop("Akbar", at: "wikipedia", in: "safari")), ("search images of Taj Mahal", .shop("Taj Mahal", at: "images", in: nil)), ("Taj Mahal ki photos dikhao", .shop("Taj Mahal", at: "images", in: nil)),
      ("search GitHub", .browse("GitHub", in: nil)), ("search for GitHub on my Safari", .browse("GitHub", in: "safari")), ("search for the best laptops", nil), ("search who won the last IPL", nil), ("show me my photos", nil), ("search Kesariya on YouTube", nil)] as [(String, Order?)] { must(Order.browse(said) == want, "search: \"\(said)\" -> \(Order.browse(said).map { "\($0)" } ?? "nothing")") }
    must(Order.read("search my files for resume") == .find("resume") && Order.read("search marksheet on my laptop") == .find("marksheet") && Order.read("search Kesariya on YouTube") == .search("Kesariya", youTube: true) && Brain.quick("search") == "ask what" && Brain.quick("search something for me") == "ask what", "search in files, on YouTube, or for nothing yet")
    // "it" is what you just searched for, on the site and in the browser you name.
    do {
      let desk = Pretend(), b = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: desk, eyes: PretendEyes(), now: { now })
      for l in ["Can you search for DS unit one on Safari?", "Open it in YouTube.", "Open it on YouTube in Safari."] { _ = await b.answer(l) }
      let yt = "https://www.youtube.com/results?search_query=DS%20unit%20one"
      must(desk.log.count == 3 && desk.log[1] == "browser \(yt)" && desk.log[2] == "browser Safari \(yt)", "it, on YouTube: \(desk.log)")
    }
    // The cloud brain: what may go, what never does, and giving up quietly.
    do {
      final class Net: @unchecked Sendable { var asked: [String] = [], code = 200 }
      let net = Net(), cloud = Cloud(key: { "test-key" }, send: { r in net.asked.append(String(decoding: r.httpBody ?? Data(), as: UTF8.self)); return (Data(#"{"choices":[{"message":{"content":"**Paris** is it."}}]}"#.utf8), HTTPURLResponse(url: r.url!, statusCode: net.code, httpVersion: nil, headerFields: ["retry-after": "60"])!) })
      func go(_ job: String, _ text: String, _ past: [Turn] = []) async -> String? { await cloud.ask(job, rules: "r", examples: [], past: past, text: text, maxTokens: 10, temperature: 0) }
      let one = await go("english", "capital of France", [Turn(you: "tell Rahul secret plan", jarvis: "Send?"), Turn(you: "who wrote Hamlet", jarvis: "Shakespeare", shared: true)])
      must(one == "Paris is it." && net.asked[0].contains("Hamlet") && !net.asked[0].contains("secret plan") && !net.asked[0].contains("test-key"), "cloud: \(one ?? "nothing") \(net.asked)")
      for (job, text) in [("grasp", "message Rahul"), ("learn", "my sister is a doctor"), ("standalone", "and Messi?"), ("plan", "petrol price"), ("hindi", "hello"), ("english", "[You remember: rent 18000]\nhi"), ("english", "my OTP is 1234"), ("english", "x\n\n(What the user told you before:\n- y)")] { let r = await go(job, text); must(r == nil, "cloud: this may not go: \(job) \(text)") }
      let cut = Cloud(key: { "k" }, send: { r in (Data(#"{"choices":[{"message":{"content":"Do this. Then that. And fin"},"finish_reason":"length"}]}"#.utf8), HTTPURLResponse(url: r.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!) })
      let short = await cut.ask("english", rules: "", examples: [], past: [], text: "hi", maxTokens: 1, temperature: 0); must(short == "Do this. Then that.", "cloud: cut off answer: \(short ?? "nothing")")
      let two = Cloud(key: { "k" }, send: { r in let first = String(decoding: r.httpBody ?? Data(), as: UTF8.self).contains("gpt-oss"); return (Data(#"{"choices":[{"message":{"content":"From the second."}}]}"#.utf8), HTTPURLResponse(url: r.url!, statusCode: first ? 429 : 200, httpVersion: nil, headerFields: ["retry-after": "60"])!) })
      let backup = await two.ask("english", rules: "", examples: [], past: [], text: "hi", maxTokens: 1, temperature: 0); must(backup == "From the second.", "cloud: the backup model: \(backup ?? "nothing")")
      net.code = 429; let over = await go("english", "hi"); net.code = 200; let resting = await go("english", "hi"); must(over == nil && resting == nil && net.asked.count == 3 && net.asked[1].contains("gpt-oss") && net.asked[2].contains("qwen"), "cloud: over the limit, asked \(net.asked.count) times")
      let none = await Cloud(key: { nil }, send: { _ in fatalError() }).ask("english", rules: "", examples: [], past: [], text: "hi", maxTokens: 1, temperature: 0); must(none == nil, "cloud: without a key")
      let desk = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: Pretend(), eyes: PretendEyes(), now: { now })
      for l in ["kaise ho", "tell Rahul I'm late", "no"] { _ = await desk.answer(l) }
      must(desk.memory.turns.suffix(3).map { $0.shared == true } == [true, false, false], "what may be history: \(desk.memory.turns.suffix(3).map { ($0.you, $0.shared ?? false) })")
    }
    // GitHub: asked for once, then read; follow-ups and "open it"; the words of others are not kept.
    let mine = ["jarvis", "payday", "noah", "taskly", "SIH", "weather-app"]
    for (said, want) in [("what happened on my GitHub", "overview -"), ("GitHub ka kya haal hai", "overview -"), ("what is the latest issue", "issues -"), ("any new issues on GitHub", "issues -"), ("check jarvis issues", "issues jarvis"), ("check the payday repo", "overview payday"), ("payday repo ke issues batao", "issues payday"), ("how much did I use GitHub today", "activity -"), ("show my GitHub activity", "activity -"), ("my daily GitHub usage", "activity -"), ("GitHub streak kitni hai", "activity -"), ("any pull requests on noah", "pulls noah"), ("open pull requests kitne hain", "pulls -"), ("last commit on jarvis", "commits jarvis"), ("is the build failing on gloss repo", "builds gloss"),
      ("how many stars does jarvis have", "stars jarvis"), ("check facebook/react issues", "issues facebook/react"), ("status of my weather app", "overview weather-app"), ("jarvis repo ka status batao", "overview jarvis"), ("GitHub notifications dikhao", "notices -"),
      ("open GitHub", nil), ("open GitHub on Safari", nil), ("GitHub kholo", nil), ("search whisper on GitHub", nil), ("I have issues with my friend", nil), ("what is noah doing", nil), ("star wars kaisi movie hai", nil), ("I committed a mistake", nil), ("Rahul has a new issue with me", nil)] as [(String, String?)] {
      let g = HubAsk.read(said, mine), got = g.map { "\($0.what.rawValue) \($0.repo ?? "-")" }; must(got == want, "GitHub: \"\(said)\" -> \(got ?? "nothing"), wanted \(want ?? "nothing")")
    }
    let web = Pretend(), gb = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: web, eyes: PretendEyes(), octo: PretendOcto(), now: { ISO8601DateFormatter().date(from: "2026-12-26T08:00:00Z")! })
    for (say, hope) in [("what happened on my GitHub", "Can I look at your GitHub?"), ("no", "stay out of it"), ("any new issues on GitHub", "Can I look"), ("yes", "1 open issue.\n· pay-day #40 Crash on start 0 (1 hour ago)"), ("open it", "It's open"), ("what happened on my GitHub", "The build is failing on pay-day."), ("check the jarvis repo", "jarvis: no open issues, no pull requests.\nLast commit 1 hour ago: Fix the voice."), ("and pay day?", "pay-day: 1 open issue"), ("isko kholo", "khol diya"), ("my GitHub activity", "2 contributions today (jarvis 2). 9 in the last 7 days, and a 3-day streak."), ("pay-day repo ke issues batao", "pay-day par 1 open issue hai."), ("check the zebra repo", "no repository called \"zebra\""), ("how many stars do I have on GitHub", "15 stars in all"), ("open it", "It's open"), ("disconnect GitHub", "won't look"), ("any new issues on GitHub", "Can I look")] {
      let r = await gb.answer(say); must(r.shown.contains(hope), "GitHub: \"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(web.log.first == "browser https://github.com/me/pay-day/issues/40" && !gb.memory.turns.contains { $0.jarvis.contains("Crash") }, "opening the issue, or keeping its words: \(web.log)")
    // Everyday words stay what they are, whatever apps you have; names said a little differently are still found.
    let apps = ["Weather", "Console", "Siri", "Siri AI", "Reddit", "Notes", "Calculator", "Contacts", "Muse", "Teams", "Terminal", "Passwords", "Reminders", "GitHub", "YouTube", "WhatsApp", "Safari", "Kavita Mam", "Rahul Verma", "Telegram", "Notion"]
    must(Hear.recites("Next, Kavita Mam, Rahul Verma, Telegram, Notion", apps) && !Hear.recites("Message Rahul Verma and Kavita Mam", apps), "reciting the names")
    for said in ["Remind me in one minute to drink water.", "I said water.", "cancel", "sorry", "sure", "repeat", "It happened three times.", "The mouse is on the table.", "Can you calculate that?", "It is cloudy, I noted it."] { let t = Mend.words(said, names: apps); must(t == said, "a real word was swapped: \(said) -> \(t)") }
    for (said, want) in [("open git hub", "open GitHub"), ("open Gethub", "open GitHub"), ("message Kavitha Mam", "message Kavita Mam"), ("what is the weather", "what is the Weather"), ("गिटहब खोलो", "GitHub kholo"), ("टेलीग्राम बंद करो", "Telegram band karo"), ("नोशन खोलो", "Notion kholo"), ("Message Rahul on hearts app", "Message Rahul on WhatsApp"), ("Priya ko varts app karo", "Priya ko WhatsApp karo"), ("What's up?", "What's up?"), ("What apps do I have?", "What apps do I have?")] { let t = Mend.words(said, names: apps); must(t.lowercased() == want.lowercased(), "a name was missed: \(said) -> \(t)") }
    // Security: who and what is meant, what the scanners wrote, follow-ups, and the daily round.
    for (said, want) in [("is my code safe", GuardAsk.all), ("check my codebase for security", .all), ("scan my projects", .all), ("any leaked keys in my repos", .all), ("mera code safe hai kya", .all), ("check payday for security", .project("payday")), ("is weather app safe", .project("weather-app")), ("payday mein koi vulnerability hai", .project("payday")), ("is my Mac secure", .mac), ("mera laptop safe hai kya", .mac), ("run a security audit", .all), ("Ultron mode on", .watch(true)), ("Ultron mode band karo", .watch(false)), ("guard mode on", .watch(true)), ("guard mode off", .watch(false)),
      ("is this milk safe to drink", nil), ("search for security jobs", nil), ("have a safe journey", nil), ("I feel safe with you", nil), ("what is my locker number", nil), ("open System Settings", nil), ("secure the deal", nil), ("Ultron, what is the weather", nil), ("hey Ultron", nil)] as [(String, GuardAsk?)] { must(GuardAsk.read(said, ["payday", "weather-app"]) == want, "security: \"\(said)\" -> \(GuardAsk.read(said, ["payday", "weather-app"]).map { "\($0)" } ?? "nothing")") }
    let leak = #"[{"RuleID":"github-pat","Description":"d","StartLine":3,"File":"src/config.js","Commit":"abc","Date":"2026-12-01T00:00:00Z","Fingerprint":"f1"},{"RuleID":"generic-api-key","Description":"d","StartLine":9,"File":"tests/a.js","Commit":"abc","Date":"2026-12-01T00:00:00Z","Fingerprint":"f2"},{"RuleID":"generic-api-key","Description":"d","StartLine":1,"StartColumn":9000,"File":"js/lib.js","Commit":"abc","Date":"2026-12-01T00:00:00Z","Fingerprint":"f3"}]"#, dir = URL(fileURLWithPath: "/x/shop")
    let l = Report.leaks(Data(leak.utf8), "shop", dir, home: "https://github.com/me/shop", here: { $0.hasPrefix("tests") }) ?? []
    must(l.count == 3 && l[2].level == 2 && l[2].why.en.contains("false alarm") && l[0].what.en == "a GitHub key in config.js, line 3, in an old version" && l[0].level == 9.5 && l[0].link == "https://github.com/me/shop/commit/abc" && l[1].level == 3 && l[1].why.en.contains("fake") && Report.leaks(Data("oops".utf8), "s", dir, home: nil, here: { _ in true }) == nil, "leaks: \(l.map(\.what.en)) \(l.map(\.level))")
    let osv = #"{"results":[{"source":{"path":"/x/shop/package-lock.json"},"packages":[{"package":{"name":"lodash","version":"4.17.15","ecosystem":"npm"},"groups":[{"ids":["G1"],"max_severity":"7.4"},{"ids":["G2"],"max_severity":"5.3"}],"vulnerabilities":[{"id":"G2","summary":"slow","affected":[{"package":{"name":"lodash"},"ranges":[{"events":[{"introduced":"0"},{"fixed":"4.17.21"}]}]}]},{"id":"G1","summary":"bad","affected":[{"package":{"name":"lodash"},"ranges":[{"events":[{"introduced":"0"},{"fixed":"4.17.20"}]}]}]}]},{"package":{"name":"old","version":"1.0.0","ecosystem":"npm"},"dependency_groups":["dev"],"groups":[{"ids":["G3"],"max_severity":"9.8"}],"vulnerabilities":[{"id":"G3","summary":"worse","affected":[{"package":{"name":"old"},"ranges":[{"events":[{"introduced":"0"}]}]}]}]}]}]}"#
    let o = (Report.packages(Data(osv.utf8), "shop") ?? []).sorted { $0.level > $1.level }
    must(o.count == 2 && o[0].what.en == "lodash 4.17.15 has 2 known holes" && o[0].fix.en == "Update it to 4.17.21: npm install lodash@4.17.21" && o[0].why.en == "The worst: bad." && abs(o[1].level - 6.8) < 0.01 && o[1].fix.en.contains("no fixed version") && Report.newer("1.10.0", than: "1.9.9") && !Report.newer("1.2.0", than: "1.2.0"), "packages: \(o.map(\.what.en)) \(o.map(\.fix.en))")
    let post = PretendSentry(), desk = Pretend(), gd = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: desk, eyes: PretendEyes(), sentry: post, now: { now }); await gd.learnProjects()
    for (say, hope) in [("is my code safe", "2 of 4 projects need a look, 2 problems.\n· shop: key\n· pay-day: old\nI couldn't finish everything: odd: the package check."), ("explain the second one", "pay-day: old. why old"), ("how do I fix it", "pay-day: old:\nfix old"), ("what else", "last one"), ("open the first one", "It's open"), ("check clean for security", "I found no known problems in clean."), ("check shop for security", "1 problem in shop.\n· key"), ("isko theek kaise karu", "fix key"), ("is my Mac secure", "1 problem in your Mac.\n· firewall"), ("kaise ho", "()")] {
      let r = await gd.answer(say); must(r.shown.contains(hope), "security: \"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(desk.log == ["open https://x.com/key"] && !gd.memory.turns.contains { $0.jarvis.contains("firewall") }, "opened, or kept in mind: \(desk.log)")
    var spoke: [String] = []; gd.later = { spoke.append($0.shown) }; gd.watching = true; await gd.patrol(.english); post.more = true; await gd.patrol(.english); await gd.patrol(.english)
    must(spoke == ["I found something new. shop: new."], "the daily round said \(spoke)")
    // Inside an app: what is risky waits for a yes, secrets are never touched.
    let screen = PretendEyes(), hand = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, eyes: screen, now: { now })
    for (say, hope) in [("click bold", "Clicked Bold"), ("click send", "Click \"Send\" in Mail?"), ("no", "leaving it"), ("click on send", "Click \"Send\""), ("yes", "Done."), ("click save", "1. Save as PDF (button)\n2. Save as Text (button)"), ("second one", "Clicked Save as Text"), ("click archive", "don't see \"archive\""), ("click password", "don't see"), ("click compose", "Click \"Bold\" instead in Mail?"), ("no", "leaving it"), ("type hello in the subject field", "Typed it"), ("type 1234 in the password field", "don't see that field"), ("press enter", "Press enter in Mail?"), ("kaise ho", "()"), ("press tab", "Pressed it"), ("scroll down", "There.")] {
      let r = await hand.answer(say); must(r.shown.contains(hope), "in an app: \"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    let mark = screen.log.count, asked = try! await hand.act([.steps(app: nil, goal: "write a mail saying see you at five and send it")], .english), after = await hand.answer("yes")
    must(asked.shown == "Click \"Send\" in Mail?" && Array(screen.log[mark...]) == ["click New Message menu", "type see you at five", "click Send", "click Bold"] && after.shown.contains("clicked Bold"), "a plan with a risky step: \(asked.shown) / \(screen.log) / \(after.shown)"); screen.log.removeLast(4)
    _ = await hand.answer("click send"); screen.app = "Notes"; let moved = await hand.answer("yes"); must(moved.shown.contains("another app"), "clicked in the wrong app: \(moved.shown)"); screen.app = "Passwords"; let shut = await hand.answer("click bold"); must(shut.shown.contains("stay out"), "went into Passwords: \(shut.shown)")
    must(screen.log == ["click Bold", "click Send", "click Save as Text", "type hello in Subject", "press tab", "down"], "done on the screen: \(screen.log)")
    // Whole conversations, the way people really talk. Each must end with exactly these messages sent, and nothing else.
    for (lines, sent) in [
      (["Send a message to myself on WhatsApp.", "buy milk", "yes"], ["Boss Man (You)|buy milk"]), (["I want to send a message", "to myself", "buy milk", "send it"], ["Boss Man (You)|buy milk"]), (["send me a message on WhatsApp", "call the bank", "haan bhej do"], ["Boss Man (You)|call the bank"]),
      (["send a message to Rahul", "send it to Rahul", "I'll call you later", "yes send it"], ["Rahul Verma|I'll call you later"]), (["I want to send a message to someone", "to rahul.", "I'm on my way", "yes"], ["Rahul Verma|I'm on my way"]), (["Send s- send it to Rahul", "um, tell him that I'm late", "send it to Rahul"], ["Rahul Verma|I'm late"]),
      (["mujhe Rahul ko message karna hai", "bolo ki kal milte hain", "haan"], ["Rahul Verma|kal milte hain"]), (["message Rahul", "on WhatsApp", "I'll tell you the message", "good night", "yes please"], ["Rahul Verma|good night"]), (["send hi to Rahul", "no, send it to Maa", "yes"], ["Maa|hi"]), (["tell Rahul I'm late", "nahi, Maa ko", "haan"], ["Maa|I'm late"]),
      (["tell Raool I'm late", "yes", "yes"], ["Rahul Verma|I'm late"]), (["tell Zoya I'm late", "Rahul", "yes"], ["Rahul Verma|I'm late"]), (["tell Rohit I'm late", "the second one", "ok send"], ["Rohit Sen|I'm late"]), (["message Aman", "Yesterday", "hello", "yes"], ["Aman (Yesterday)|hello"]), (["message Aman", "pehla wala", "hello", "yes"], ["Aman (1:09 AM)|hello"]),
      (["tell Maa I reached", "yes", "tell her I'm eating now", "yes"], ["Maa|I reached", "Maa|I'm eating now"]), (["message Rahul", "ask the doctor first", "yes"], ["Rahul Verma|ask the doctor first"]), (["Send a WhatsApp message to Kavita ma'am.", "I will come tomorrow", "yes"], ["Kavita Mam|I will come tomorrow"]), (["send a message to Kavita, ma'am.", "ok ma'am", "yes"], ["Kavita Mam|ok ma'am"]), (["Kavita madam ko bolo main late hoon", "haan"], ["Kavita Mam|main late hoon"]), (["I want to send a message", "to Kavita ma'am", "hello", "y"], ["Kavita Mam|hello"]), (["tell Rahul bhai that I'm late", "yes"], ["Rahul Verma|I'm late"]), (["message Rahul sir", "good evening sir", "yes"], ["Rahul Verma|good evening sir"]),
      // What really happened one evening (docs/messages.md).
      (["Send a WhatsApp message to Kavita, ma'am.", "Right, that is it.", "Is it 22 new files, or is the total 22?", "yes"], ["Kavita Mam|Is it 22 new files, or is the total 22?"]), (["tell Kavita ma'am hello", "Send a WhatsApp message to Kavita.", "yes I will come", "Yes. Send it."], ["Kavita Mam|yes I will come"]), (["Send Sunday morning WhatsApp."], []), (["message Raool", "Yes, and send her that, are those 22 new files?", "yes"], ["Rahul Verma|are those 22 new files?"]),
      (["Message me on WhatsApp, that hi, how are you?", "yes"], ["Boss Man (You)|hi, how are you?"]), (["message Rahul", "Good morning", "Just, hi, how are you?", "send it"], ["Rahul Verma|hi, how are you?"]), (["Message Rahul on WhatsApp. WhatsApp.", "hello", "yes"], ["Rahul Verma|hello"]), (["yes"], []), (["tell Rahul I'm late", "volume kam karo", "yes"], []),
      // What the reviewers thought of: half a yes, a yes to something else, and people whose names are alike.
      (["tell Rahul I'm late", "delete it"], []), (["tell Rahul I'm late", "hata do", "haan"], []), (["tell Rahul I'm late", "haha"], []), (["tell Rahul I'm late", "haan?"], []), (["tell Rahul I'm late", "what?", "yes"], ["Rahul Verma|I'm late"]), (["tell Rahul I'm late", "Sorry, cancel it.", "yes"], []), (["message Rahul", "cancel that"], []), (["message Rahul", "sorry", "yes"], ["Rahul Verma|sorry"]), (["tell Rahul I'm late", "wait", "yes"], ["Rahul Verma|I'm late"]), (["tell Rahul I'm late", "kal bhej do"], []), (["tell Rahul I'm late", "don't send it yet"], []), (["tell Rahul I'm late", "Yes, go ahead"], ["Rahul Verma|I'm late"]), (["tell Rahul I'm late", "haan bhej dijiye"], ["Rahul Verma|I'm late"]), (["tell Rahul I'm late", "yes please do it"], ["Rahul Verma|I'm late"]),
      (["tell Rahul I'm late", "yes but tomorrow", "yes"], ["Rahul Verma|I'm late"]), (["tell Rahul I'm late", "send it to Rahil"], []), (["tell Rahul I'm late", "Send him a WhatsApp message", "hello", "yes"], ["Rahul Verma|hello"]), (["tell Rahul I'm late", "Send a message to Maa", "hello", "yes"], ["Maa|hello"]), (["tell Rahul I'm late", "aur bolo khana kha lena", "haan"], ["Rahul Verma|I'm late khana kha lena"]), (["tell Rahul I'm late", "No problem, see you tomorrow", "yes"], ["Rahul Verma|No problem, see you tomorrow"]), (["tell Rahul I'm late", "I'll text you tomorrow", "yes"], ["Rahul Verma|I'll text you tomorrow"]), (["tell Rahul I'm late", "what is on my calendar tomorrow", "yes"], []),
      (["message Rahul", "nahi, Maa ko", "hello", "yes"], ["Maa|hello"]), (["message Rahul", "send it to Maa", "hello", "yes"], ["Maa|hello"]), (["message Rahul", "Send a message to Zoya"], []), (["message Rahul", "ra", "yes"], ["Rahul Verma|ra"]), (["message Rahul", "wait for me at the gate", "yes"], ["Rahul Verma|wait for me at the gate"]), (["message Rahul", "open the door", "yes"], ["Rahul Verma|open the door"]), (["message Rahul", "what time is it", "yes"], ["Rahul Verma|what time is it"]), (["message Rahul", "why didn't you come?", "yes"], ["Rahul Verma|why didn't you come?"]),
      (["tell Raool I'm late", "Yes, send it", "yes"], ["Rahul Verma|I'm late"]), (["tell Raool I'm late", "Yes, Rahul", "yes"], ["Rahul Verma|I'm late"]), (["tell Rohit I'm late", "yes", "the second one", "yes"], ["Rohit Sen|I'm late"]), (["message Aman", "1:09 AM", "hello", "yes"], ["Aman (1:09 AM)|hello"]), (["tell Rahul on WhatsApp I got your sms", "yes"], ["Rahul Verma|I got your sms"]), (["WhatsApp me message bhejo ki main late hoon", "yes"], []), (["mujhe message bhejo ki doodh lana hai", "haan"], ["Boss Man (You)|doodh lana hai"]), (["send a WhatsApp message", "to myself", "call the bank", "yes"], ["Boss Man (You)|call the bank"]), (["mujhe Rahul ko message bhejna hai", "hello", "yes"], ["Rahul Verma|hello"]),
      (["message Rahul", "Can you come tomorrow?", "yes"], ["Rahul Verma|Can you come tomorrow?"]), (["message Rahul", "Okay see you now yaar", "yes"], ["Rahul Verma|Okay see you now yaar"]), (["message Rahul", "Um, please call me, please", "yes"], ["Rahul Verma|please call me, please"]), (["Rahul ko bolo kal milte hain yaar", "haan"], ["Rahul Verma|kal milte hain yaar"]), (["I want to send a message", "Rahul please", "Ultron is working", "send it now"], ["Rahul Verma|Ultron is working"]),
      (["message Rahul", "cancel", "yes"], []), (["tell Rahul I'm late", "no", "yes"], []), (["tell Rahul I'm late", "no, don't send it", "yes"], []), (["tell Rahul I'm late", "mat bhejo", "haan"], []), (["tell Rahul I'm late", "no, send it to Rahul"], []), (["tell Rahul I'm late", "kaise ho", "yes"], ["Rahul Verma|kaise ho"]), (["message Rahul", "volume kam karo"], [])] as [([String], [String])] {
      box.sent = []; let b = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, eyes: PretendEyes(), now: { now }); var said = "", odd = false
      for l in lines { said += "\n    you: \(l)\n    he: \((await b.answer(l)).shown.replacing("\n", with: " / "))"; if said.contains("find \"a\"") { odd = true } }
      must(!odd && box.sent == sent.map { "wa|" + $0 }, "sent \(box.sent), wanted \(sent)\(said)")
    }
    // The model said "to yourself", but you did not.
    for (say, says, hope) in [("Send Sunday morning WhatsApp.", "message | myself | Sunday morning", "Who should I send it to?"), ("Message me on WhatsApp, that hi, how are you?", "message | myself | on WhatsApp, that hi, how are you?", "Send to Boss Man (You)?\n\"hi, how are you?\"")] { let r = await Brain(talker: Friend(says: says), book: book, planner: plans, post: box, hands: hands, eyes: PretendEyes(), now: { now }).answer(say); must(r.shown.contains(hope) || hope.hasPrefix("Who") && r.shown.contains("Who should I"), "\(say) -> \(r.shown)") }
    // Esc, a new question before the old answer, a failure, and a yes that comes too late.
    do {
      var clock = now; let b = Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, eyes: PretendEyes(), now: { clock }); box.sent = []
      _ = await b.answer("tell Rahul I'm late"); b.interrupt(closing: true); _ = await b.answer("yes"); must(box.sent.isEmpty, "Esc, then yes, sent \(box.sent)")
      box.slow = true; let old = Task { await b.answer("tell Rahul I'm late") }; try? await Task.sleep(for: .milliseconds(20)); b.interrupt(); _ = await old.value; box.slow = false; _ = await b.answer("yes"); must(box.sent.isEmpty, "a question never shown was answered: \(box.sent)")
      _ = await b.answer("tell Rahul I'm late"); b.interrupt(); _ = await b.answer("yes"); must(box.sent == ["wa|Rahul Verma|I'm late"], "calling him to answer lost the question: \(box.sent)"); box.sent = []
      _ = await b.answer("tell Maa hello"); clock += 200; let late = await b.answer("yes"); must(box.sent.isEmpty && late.shown.contains("Send to Maa?"), "a late yes: \(late.shown) \(box.sent)"); _ = await b.answer("no")
      _ = await b.answer("tell Maa hello"); box.stuck = true; let stuck = await b.answer("yes"); box.stuck = false; _ = await b.answer("send it"); must(stuck.shown.contains("half-written") && box.sent == ["wa|Maa|hello"], "after a failure: \(stuck.shown) \(box.sent)"); box.sent = []
      let gone = await b.answer("tell Maa bye"), other = await b.answer("volume kam karo"); must(gone.asking && other.shown.hasPrefix("Maa ko nahi bheja."), "given up without a word: \(other.shown)")
      let idle = await b.answer("yes"), again = await b.answer("send it"); must(idle.shown.contains("Nothing is waiting") && again.shown.contains("Nothing is waiting"), "a yes to nothing: \(idle.shown) / \(again.shown)")
      let web = PretendEyes(); web.app = "Safari"; web.title = "WhatsApp"; let w = await Brain(talker: Friend(), book: book, planner: plans, post: box, hands: hands, eyes: web, now: { now }).answer("press enter"); must(w.shown == "Press enter in Safari?", "return in WhatsApp Web: \(w.shown)")
    }
    box.sent = ["", "", ""]
    box.stuck = true; _ = await brain.answer("tell Rahul hi"); let r = await brain.answer("yes"); must(r.shown.contains("half-written") && box.sent.count == 3, "a draft in the way: \(r.shown)")
    brain.city = nil; defer { brain.city = city }
    for (say, hope) in [("open notes", "Opened Notes"), ("Chrome kholo", "Google Chrome khol diya"), ("open my downloads folder", "Opened Downloads"), ("YouTube kholo", "youtube.com khol diya"), ("open github dot com", "Opened github.com"), ("open photo", "1. Photo Booth\n2. Photos"), ("second one", "Opened Photos"), ("open zzyx", "couldn't find \"zzyx\""),
      ("find my resume pdf", "1. Resume 2026.pdf\n2. resume old.pdf"), ("pehla wala", "Resume 2026.pdf"), ("find the rent agreement file", "Rent agreement.pdf, in Docs. Open it?"), ("yes", "Opened Rent agreement.pdf"), ("open the last screenshot", "Opened Screenshot 1.png"),
      ("close Safari", "Closed Safari"), ("quit notes", "still open"), ("close Spotify", "Spotify isn't open"), ("close Nots", "Close Notes?"), ("no", "leaving it"), ("restart the mac", "Restart the Mac now?"), ("no", "leaving it"), ("laptop band kar do", "Mac abhi band kar doon?"), ("haan", "band kar raha hoon"),
      ("volume kam karo", "Volume 65 percent"), ("set the brightness to 40", "Brightness 65"), ("open notes and turn on dark mode", "Opened Notes.\nDark mode is on."), ("open GitHub on Safari", "Opened github.com in Safari"), ("YouTube Chrome mein kholo", "Google Chrome mein youtube.com khol diya"), ("battery kitni hai", "80 percent hai, charger laga hai"), ("what time is it", "It's 1:30 pm"), ("aaj date kya hai", "Saturday, 26 December"),
      ("weather", "Which city"), ("Delhi", "Delhi: 14 degrees now, foggy. Today 9 to 21, 5%"), ("kal ka mausam kaisa hai", "Delhi: kal 7 se 19 degree, barish"), ("aaj ki news sunao", "• Rain & fog in Delhi\n• India win the final"), ("play Kesariya", "Playing \"Kesariya\""), ("google best chai in Delhi", "Opened \"best chai in Delhi\"")] {
      let r = await brain.answer(say); must(r.shown.lowercased().contains(hope.lowercased()), "\"\(say)\" -> \"\(r.shown)\", wanted \"\(hope)\"")
    }
    must(hands.log.contains("browser Safari https://github.com") && hands.log.contains("browser Google Chrome https://www.youtube.com"), "GitHub on Safari: \(hands.log)")
    must(!hands.log.contains("restart") && hands.log.contains("shutDown") && !hands.log.contains("quit Nots") && hands.log.contains("open https://www.youtube.com/watch?v=abcdefghijk"), "what the hands did: \(hands.log)")
    must(plans.all.map(\.title) == ["drink water", "meeting with Kabir"], "left over: \(plans.all.map(\.title))"); must(book.notes.map(Notebook.plain) == ["my locker number is 214"], "notes left: \(book.notes)")
    print(wrong == 0 ? "flow ok" : "\(wrong) wrong")
  }

  /// `Ultron --hard 0|1|2`: sentences the rules were not written for, through the real on-device model, with made-up people and a pretend Mac.
  static func hard(_ part: Int) async {
    var letters: [(String, String, String)] = [ // said, who, words ("" = he should ask for them)
      ("rahul message on WhatsApp", "Rahul Verma", ""), ("to Rahul on WhatsApp", "Rahul Verma", ""), ("Rahul WhatsApp message", "Rahul Verma", ""), ("Send Rahul message on WhatsApp", "Rahul Verma", ""), ("Can you please send Rahul message on WhatsApp", "Rahul Verma", ""), ("Hey Ultron I want you to message Rahul", "Rahul Verma", ""), ("I'd like to text Maa something", "Maa", ""), ("open a chat with Rahul and send him a message", "Rahul Verma", ""),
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
    func fresh() -> (Brain, Box, Pretend) { let b = Box(), h = Pretend(), br = Brain(talker: Friend(model: model), book: Notebook(FileManager.default.temporaryDirectory.appending(path: "jarvis-hard-\(getpid())/Notes.md")), planner: Fake(), post: b, hands: h, eyes: PretendEyes()); br.names = [Person(name: "Rahul Verma"), Person(name: "Maa"), Person(name: "Rohit Jain")]; return (br, b, h) }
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

  /// `Ultron --follow`: sentences that lean on the talk before them. What he takes them to mean, and what he would do.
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

  /// `Ultron --plans`: what he would do in apps, on sentences his examples do not have. Presses nothing.
  static func plans() async {
    let t = LocalTalker(); var n = 0; setbuf(stdout, nil)
    for (said, app, want) in [("Notes mein naya note bana aur likh kal bijli ka bill bharna hai", "Notes", ["(new|create)", "kal bijli ka bill bharna hai"]), ("in Notes create a note that says gym at six", "Notes", ["(new|create|command n)", "gym at six"]), ("open a new tab in Safari and go to wikipedia.org", "Safari", ["(command t|new tab)", "wikipedia.org", "enter"]), ("Safari mein youtube.com khol naye tab mein", "Safari", ["(command t|new tab)", "youtube.com", "enter"]),
      ("in Contacts search for Kabir", "Contacts", ["(search|find|command f)", "Kabir"]), ("in Finder make a new folder", "Finder", ["(new folder|command)"]), ("Calendar mein aaj pe jao", "Calendar", ["today"]), ("in Preview zoom in", "Preview", ["(zoom|command)"]), ("TextEdit mein yeh save karo", "TextEdit", ["(save|command s)"]), ("in Photos go to favourites", "Photos", ["favou?rites"])] {
      n += 1; let c = Letter.clean(said); var m = Grasp.read(await t.grasp(c), of: c); let vague = if case .order(.open) = m { true } else { m == .unclear || m == .talk || m == .job("agenda") }; if vague, let o = Grasp.inApp(c, [app]) { m = .order(o) }
      var got = "\(m)", ok = false
      if case .order(.steps(let a, let goal)) = m, a == app { let p = Steps.plan(await t.moves(goal, app: app), goal: goal); got = "\(p.map { "\($0)" } ?? "no plan")"; ok = p?.count == want.count && zip(p!, want).allSatisfy { "\($0)".range(of: $1, options: [.regularExpression, .caseInsensitive]) != nil } }
      must(ok, "\"\(said)\" -> \(got)")
    }
    print("\(n - wrong) of \(n) right")
  }

  /// `Ultron --where`: which way each sentence goes, with the real model and a pretend web: the key, the browser, or just talk.
  static func whereTo() async {
    let t = LocalTalker(); var n = 0; setbuf(stdout, nil)
    for (lines, want) in [(["okay, who was the ruler of France in 1800"], "key"), (["who was the king of France during the French Revolution"], "key"), (["Akbar ke baad kaun raja bana"], "key"), (["which country has the most islands"], "key"), (["Tesla ka malik kaun hai"], "key"), (["when did World War 2 end"], "key"), (["tell me about the Maurya empire"], "key"), (["what happened in the 1857 revolt"], "key"), (["distance between Delhi and Mumbai"], "key"), (["search for best phones under 20000"], "key"), (["how many bones are in the human body"], "key"), (["iPhone 17 vs Pixel 10 which has better camera"], "key"), (["Shivaji Maharaj ka janm kab hua tha"], "key"), (["latest news about ISRO moon mission kya hai"], "key|news"),
      (["who was the ruler of France in 1800", "search it in the browser"], "browser"), (["who was the ruler of France in 1800", "open it in Chrome"], "browser Google Chrome"), (["search for best laptops in the browser"], "browser"), (["browser mein Taj Mahal ki photos dikhao"], "browser"), (["google who is Narendra Modi"], "browser"),
      (["how are you today"], ""), (["mujhe history pasand nahi"], ""), (["what should I eat for dinner"], ""), (["tum kahan rehte ho"], ""), (["I miss my school days"], ""), (["do you like cricket"], "")] {
      n += 1; let h = Pretend(); h.key = true; let b = Brain(talker: Friend(model: t), planner: Fake(), post: Box(), hands: h, eyes: PretendEyes()); var r = ""
      for (i, l) in lines.enumerated() { if i == lines.count - 1 { h.log = [] }; r = await b.answer(l).shown }
      let way = h.log.first ?? (r.hasPrefix("•") ? "news" : ""), ok = want.isEmpty ? h.log.isEmpty && r.hasPrefix("(") : want.split(separator: "|").contains { way.hasPrefix($0) } && (want != "browser" || !h.log.contains { $0.hasPrefix("key") })
      must(ok, "\(lines) -> \(way.isEmpty ? r : way), wanted \(want.isEmpty ? "talk" : want)")
    }
    print("\(n - wrong) of \(n) right")
  }

  /// `Ultron --live a.wav b.wav`: recordings played into the real listening code at normal speed. How long after the last word he
  /// knows the words, and how long until he knows what to do. Does nothing.
  /// --ear <model folder> <names, with commas> a.wav b.wav: what one listening model writes down, how fast, and how much room it takes.
  static func ear(_ a: [String]) async {
    setbuf(stdout, nil); let hear = Hear(), names = a[1].split(separator: ",").map(String.init)
    if a[0] == "again" { // only the mending, from an earlier list: seconds instead of minutes
      for l in try! String(contentsOfFile: a[2], encoding: .utf8).split(separator: "\n") { let p = l.split(separator: "\t").map(String.init); if p.count > 3 { print("\(p[0])\t\(p[1])\t\(Mend.words(p[3], names: names))\t\(p[3])") } }; return
    }
    do {
      try await hear.load(from: URL(fileURLWithPath: a[0])); print("room \(Memory.activeMemory >> 20) MB"); Memory.peakMemory = 0
      for f in a.dropFirst(2) {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: f)), b = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))!; try file.read(into: b)
        let t = Date(), raw = try await hear.text(Array(UnsafeBufferPointer(start: b.floatChannelData![0], count: Int(b.frameLength))), names: names)
        print("\(URL(fileURLWithPath: f).lastPathComponent)\t\(String(format: "%.2f", Date().timeIntervalSince(t)))\t\(Mend.words(raw, names: names))\t\(raw)")
      }
      print("peak \(Memory.peakMemory >> 20) MB")
    } catch { print("FAILED \(error)") }
  }
  /// --mend words.txt: how many of these everyday words would be swapped for one of your apps, sites or contacts. Contacts are only counted.
  static func mend(_ files: [String]) async {
    let apps = Order.known + MacHands().spoken(), people = await MacPost().names(), all = ((try? String(contentsOfFile: files[0], encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    for careful in [false, true] {
      let hit = all.compactMap { w -> (String, String)? in let n = Mend.words(w, names: people + apps, careful: careful); return n.lowercased() == w.lowercased() || w.unicodeScalars.contains { $0.value > 0x900 } && n == Mend.words(w, names: []) ? nil : (w, n) }
      print("\(careful ? "now" : "before"): \(hit.count) of \(all.count) words swapped, \(hit.filter { !apps.contains($0.1) }.count) of them for a contact; for example " + hit.filter { apps.contains($0.1) }.prefix(28).map { "\($0.0)>\($0.1)" }.joined(separator: ", "))
    }
  }
  static func live(_ files: [String]) async {
    setbuf(stdout, nil); let ear = Ear(), t = LocalTalker(); ear.people = (ProcessInfo.processInfo.environment["NAMES"]?.components(separatedBy: ",") ?? []) + Order.known + MacHands().spoken() + ["Rahul", "Priya", "Rohit", "Kabir"] // NAMES="Kavita Mam,Rahul Verma": your contacts, as the app gives them
    do {
      _ = try await ear.prepare(); async let brain = t.grasp("hello"), better: Void? = try? ear.hear.load(); _ = await (brain, better); var all: [Double] = []
      for f in files {
        let said = try await ear.listen(open: {}, level: { _ in }, heard: { _ in }, complete: { Order.readAll($0) != nil }, early: { x in if Brain.quick(x) == nil { Task { _ = await t.grasp(Letter.clean(x)) } } }, from: AVAudioFile(forReading: URL(fileURLWithPath: f)))
        let end = ear.lastWord ?? Date(), words = Date().timeIntervalSince(end), c = Letter.clean(said), quick = Brain.quick(c), what = quick == nil ? "\(Grasp.read(await t.grasp(c), of: c))" : quick!, known = Date().timeIntervalSince(end); all.append(known)
        print(String(format: "words after %.2f s, knows what to do after %.2f s", words, known), "| \(said) | \(what)")
      }
      print(String(format: "typical %.2f s, slowest %.2f s", all.sorted()[all.count / 2], all.max()!))
    } catch { print("FAILED \(error)") }
  }

  /// `Ultron --smart`: sense, sums and study questions, straight from the head. JARVIS_MODEL=folder tries another model.
  static func smart() async {
    setbuf(stdout, nil); let t = LocalTalker(); var n = 0, spent = 0.0; _ = await t.grasp("hello"); for l in [Lang.english, .hinglish] { _ = try? await t.reply(to: "hello", in: l, past: [], facts: [], mind: "") }
    for (q, hope) in [("I had 3 apples, gave away 2 and bought 5 more. How many do I have?", "6|six"), ("My exam is on Monday and today is Saturday. How many days are left?", "2|two"), ("Rahul is taller than Kabir and Kabir is taller than Aman. Who is the shortest?", "Aman"), ("meri train 6 baje hai aur station 45 minute door hai, ghar se kab nikalna chahiye", "5|4:|पाँच|पांच|साढ़े चार|सवा पाँच"), ("which is heavier, a kilo of iron or a kilo of cotton", "same|equal|neither|both"),
      ("what comes next: 2, 4, 8, 16", "32"), ("what is the time complexity of binary search", "log"), ("stack aur queue mein kya fark hai", "LIFO|FIFO|last|first|पहले|आखिर"), ("I have a meeting at 3 pm that lasts 90 minutes. When am I free?", "4:30|half past four"), ("aaj 29 December hai aur mummy ka birthday 2 din baad hai, kab hai", "31"), ("which one does not belong: apple, mango, carrot, banana", "carrot"),
      ("a man has 4 daughters and each daughter has one brother. How many children does he have?", "5|five"), ("an int array starts at address 1000 and each int takes 2 bytes. What is the address of A[3]?", "1006"), ("if it takes 5 machines 5 minutes to make 5 toys, how long do 100 machines need for 100 toys", "(^|\\D)5 min|five min"), ("mere paas 500 rupaye the, 120 ka khana khaya aur 80 ka auto liya, kitne bache", "300|तीन सौ"), ("linked list mein beech mein insert karna array se fast kyu hota hai", "shift|pointer|link|node|जगह"), ("I left milk outside the fridge all night in summer. Is it okay to drink?", "no|not|throw|bad|spoil"),
      ("my friend is not replying since yesterday, should I be angry", "busy|maybe|ask|wait|give|might|probably"), ("ek line mein recursion samjha", "खुद|khud|itself|अपने|call"), ("Tomorrow I have to wake up at 6 and I want 7 hours of sleep. When should I sleep?", "11")] {
      n += 1; let d = Date(), think = Grasp.needsThought(q), worked = think ? try? await t.solve(q, past: [], today: "Saturday 26 December 2026, 18:00", in: language(of: q)) : nil; var a = worked ?? ""; if worked == nil { a = (try? await t.reply(to: q, in: language(of: q), past: [], facts: [], mind: "It is Saturday 26 December 2026, 18:00, evening.")) ?? "FAILED" }; spent += Date().timeIntervalSince(d)
      let ok = a.range(of: hope, options: [.regularExpression, .caseInsensitive]) != nil; must(ok, "\(q)"); print("\(ok ? "  " : "x ")\(think ? "* " : "")\(q)\n     \(roman(a).replacing("\n", with: " / "))")
    }
    print("\(n - wrong) of \(n) right, \(String(format: "%.1f", spent / Double(n))) s each")
  }

  /// `Ultron --route 0|1`: half of the everyday lines through the real model.
  static func route(_ half: Int) async {
    let talk = "Kaise ho? How are you?|main thak gaya hoon yaar|I'm bored|tell me a joke|ek joke suna na|aaj boss ne bahut daanta sabke saamne|kya karu phir|tum kaun ho|thank you yaar|chai ya coffee?|cricket ya football?|mujhe neend nahi aa rahi|I got the job!!|meri gf se jhagda ho gaya|theek hai, good night|tell me about yourself|what's the meaning of life|mummy ne phone kiya tha|Rahul is so annoying|I talked to my boss today|bolo kuch|haan|no way|should I buy a new phone|kya chal raha hai|you are useless|explain gravity simply|office mein bahut kaam tha|I love this song|mera birthday hai aaj|aaj meeting bahut boring thi|I forgot my keys at home|I finished my work finally|khana kha liya|tell me something funny|ask me anything|tell me about Rahul|text to speech is cool|I want to tell you something".split(separator: "|").map { (String($0), "chat") }
    let jobs = [("note down that the rent is 18000", "note"), ("yaad rakhna meri car ki service March mein hai", "note"), ("likh lo ki doodh wale ko 500 dene hain", "note"), ("what did I tell you about the rent", "recall"), ("maine car ke baare mein kya bola tha", "recall"), ("mera locker number kya hai", "recall"), ("remind me at 6 to call Maa", "remind"), ("kal subah 9 baje gym yaad dilana", "remind"), ("add dentist to my calendar on Monday at 4", "remind"),
      ("what are my reminders", "agenda"), ("aaj kya kya karna hai", "agenda"), ("do I have any meetings tomorrow", "agenda"), ("kal ka plan kya hai", "agenda"), ("mark the milk reminder done", "change"), ("gym wala reminder ho gaya", "change"), ("delete the note about rent", "change"), ("cancel my 6 pm reminder", "change"),
      ("Rahul ko bolo main late hoon", "message"), ("tell Rahul on WhatsApp I'm late", "message"), ("any new messages", "inbox"), ("Rahul ne kya likha", "inbox"), ("did anyone text me", "inbox"), ("send a message to Priya", "message"), ("tell my brother I will be late", "message"), ("ask Rahul if he is coming", "message"), ("Maa ko message karna hai", "message"), ("open Spotify", "mac"), ("bluetooth band karo", "mac"), ("weather in Delhi", "mac"), ("aaj ki news batao", "mac"), ("who won the cricket match yesterday", "web"), ("who is the prime minister of Japan", "web"), ("latest iPhone ki price kya hai", "web"), ("click the blue button", "mac")]
    var n = 0; let model = LocalTalker()
    for (i, (q, want)) in (talk + jobs).enumerated() where i % 2 == half { n += 1; let c = Letter.clean(q), got: String = if let k = Brain.quick(q) { k } else { switch Grasp.read(await model.grasp(c), of: c) { case .message: "message"; case .order: "mac"; case .lookUp: "web"; case .job(let k): k; case .sum: "sum"; default: "chat" } }; must(got == want, "\(q) -> \(got), wanted \(want)") }
    print("\(n - wrong) of \(n) right")
  }

  /// `Ultron --dry "line" "line" ...`: a conversation with your real chats and contacts, but nothing can be sent.
  static func dry(_ lines: [String]) async {
    final class Dry: Post {
      let real = MacPost()
      func people(whatsApp: Bool) async throws -> [Person] { try await real.people(whatsApp: whatsApp) }
      func recent() async throws -> [Latest] { try await real.recent() }
      func whatsApp(_ t: String, to p: Person) async throws { print("   [would now send \"\(t)\" to \(p.label)]") }
      func iMessage(_ t: String, to p: Person) async throws { print("   [would now send an iMessage \"\(t)\" to \(p.label)]") }
    }
    let post = Dry(), t = Date(), names = await post.real.names().count; print("names to listen for: \(names), read in \(String(format: "%.2f", Date().timeIntervalSince(t))) s")
    let hands = Pretend(), book = Notebook(FileManager.default.temporaryDirectory.appending(path: "ultron-dry-\(getpid())/Notes.md")), brain = Brain(talker: LocalTalker(), book: book, planner: Fake(), post: post, hands: hands, eyes: PretendEyes(), sentry: MacSentry()); setbuf(stdout, nil)
    for l in lines { let had = hands.log.count, r = await brain.answer(l); print("> \(l)\n   \(r.shown.replacing("\n", with: " / "))" + hands.log.dropFirst(had).map { "\n   [would \($0)]" }.joined()) }
  }
}
