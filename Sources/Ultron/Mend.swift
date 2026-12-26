import AppKit

/// The ear writes "यूट्यूब पे सॉन्ग चलाओ" and "git hub". This writes "YouTube pe song chalao" and "GitHub": English words in English, names as you know them.
enum Mend {
  /// English words Hindi speakers use, as they sound in Hindi letters.
  private static let loans: [(key: String, word: String)] = "वॉल्यूम volume,ब्राइटनेस brightness,जिम gym,मैसेज message,मेसेज message,नोट note,नोट्स notes,सर्च search,सॉन्ग song,सांग song,संग song,लेट late,बीट्स beats,लोफाई lofi,लोफी lofi,लैपटॉप laptop,फोन phone,मीटिंग meeting,क्लास class,एग्जाम exam,प्रोजेक्ट project,स्क्रीन screen,स्क्रीनशॉट screenshot,डार्क dark,लाइट light,मोड mode,ब्लूटूथ bluetooth,वाईफाई wifi,बैटरी battery,म्यूजिक music,वीडियो video,फोटो photo,फोटोज photos,फाइल file,फोल्डर folder,डॉक्यूमेंट document,ऐप app,एप app,ब्राउज़र browser,इंटरनेट internet,गूगल Google,यूट्यूब YouTube,व्हाट्सएप WhatsApp,व्हाट्सऐप WhatsApp,वॉट्सऐप WhatsApp,गिटहब GitHub,सफारी Safari,क्रोम Chrome,डिस्कॉर्ड Discord,डिस्कॉट Discord,इंस्टाग्राम Instagram,स्पॉटिफाई Spotify,नेटफ्लिक्स Netflix,कर्सर Cursor,ओपन open,क्लोज close,प्ले play,पॉज pause,नेक्स्ट next,स्टॉप stop,स्टार्ट start,लॉक lock,रीस्टार्ट restart,शटडाउन shutdown,रिमाइंडर reminder,कैलेंडर calendar,कॉल call,ईमेल email,ऑफिस office,कॉलेज college,स्कूल school,बॉस boss,डॉक्टर doctor,हॉस्पिटल hospital,ट्रेन train,फ्लाइट flight,टिकट ticket,मेट्रो metro,क्रिकेट cricket,मैच match,स्कोर score,टीम team,मूवी movie,सीरीज series,चैनल channel,मार्केट market,रेंट rent,बिल bill,पेमेंट payment,बैंक bank,अकाउंट account,नंबर number,पासवर्ड password,ऑर्डर order,डिलीवरी delivery,पिज्जा pizza,कॉफी coffee,पार्टी party,बर्थडे birthday,वेदर weather,टेंपरेचर temperature,प्राइस price,रेट rate,आईफोन iPhone,एंड्रॉयड Android,कंप्यूटर computer,चार्जर charger,रिज्यूमे resume,रिपोर्ट report,असाइनमेंट assignment,प्रेजेंटेशन presentation,टीचर teacher,रिजल्ट result,मार्क्स marks,फीस fees,हॉस्टल hostel,रूम room,लोकेशन location,टाइम time,डेट date,मिनट minute,सेकंड second,गुड good,मॉर्निंग morning,नाइट night,हेलो hello,थैंक्स thanks,सॉरी sorry,प्लीज please,ओके okay,प्रॉब्लम problem,आइडिया idea,प्लान plan,टेंशन tension,मूड mood,ऑफ off,ऑन on,बिजी busy,फ्री free,टेस्ट test,पीडीएफ PDF,एपीआई API,वेबसाइट website,लिंक link,टैब tab,न्यू new,न्यूज news,जोक joke,बोर bore,डिनर dinner,लंच lunch,ब्रेक break,गोल goal,गोल्स goals,टेस्ला Tesla,पेज page,कैंसिल cancel,कैंसल cancel,प्लेलिस्ट playlist,सेंटर center,डिव div,पेज़ page,मार्कशीट marksheet,डेंटिस्ट dentist,सीईओ CEO,सीएम CM,पीएम PM,आईपीएल IPL,इसरो ISRO,कोड code,डाउनलोड download,अपडेट update,इंस्टॉल install,सेटिंग settings,सेटिंग्स settings,दिल्ली Delhi,मुंबई Mumbai"
    .split(separator: ",").map { let p = $0.split(separator: " "); return (bare(String(p[0])), String(p[1])) }
  /// Long and short vowels, dots and doubled letters are heard differently each time; they do not decide.
  private static func bare(_ t: String) -> String {
    var out = String.UnicodeScalarView()
    for u in t.decomposedStringWithCanonicalMapping.unicodeScalars { switch u.value { case 0x93C, 0x901, 0x200C, 0x200D: continue; case 0x902: out.append("न"); case 0x949, 0x945: out.append("ो"); case 0x942: out.append("ु"); case 0x940: out.append("ि"); case 0x948: out.append("े"); case 0x911: out.append("ओ"); case 0x910: out.append("ए"); case 0x908: out.append("इ"); default: out.append(u) } }
    return String(out)
  }
  private static func english(_ w: String) -> String? {
    let k = bare(w), n = k.unicodeScalars.count
    if let l = loans.first(where: { $0.key == k }) { return l.word }
    guard n > 4, Script.isHabit(w) == false else { return nil }
    return loans.filter { $0.key.unicodeScalars.count > 4 && $0.key.first == k.first && far(k, $0.key) <= (n > 8 ? 2 : 1) }.min { far(k, $0.key) < far(k, $1.key) }?.word
  }

  /// How a word sounds, roughly: "KitHub", "geet hub" and "GitHub" come out close together.
  static func sound(_ t: String) -> String {
    var s = t.lowercased().folding(options: .diacriticInsensitive, locale: nil).filter { $0.isASCII && $0.isLetter }
    for (a, b) in [("tion", "san"), ("wh", "v"), ("ph", "f"), ("ck", "k"), ("tch", "C"), ("ch", "C"), ("x", "ks"), ("q", "k"), ("w", "v"), ("z", "s"), ("ee", "i"), ("ea", "i"), ("oo", "u"), ("ou", "u"), ("aa", "a"), ("ai", "e"), ("ay", "e"), ("ey", "e"), ("y", "i"), ("dh", "d"), ("th", "t"), ("bh", "b"), ("ce", "se"), ("ci", "si"), ("c", "k")] { s = s.replacingOccurrences(of: a, with: b) }
    return s.reduce(into: "") { if $0.last != $1 { $0.append($1) } }
  }
  private static func gap(_ a: String, _ b: String) -> Double { // vowels are half as important
    let a = Array(a), b = Array(b), v = Set("aeiou"); func c(_ x: Character) -> Double { v.contains(x) ? 0.5 : 1 }
    var r = [0.0]; for y in b { r.append(r.last! + c(y)) }
    for x in a { var p = r[0]; r[0] += c(x); for j in b.indices { let keep = p + (x == b[j] ? 0 : v.contains(x) && v.contains(b[j]) ? 0.5 : 1); p = r[j + 1]; r[j + 1] = min(keep, r[j + 1] + c(x), r[j] + c(b[j])) } }
    return r.last! / Double(max(a.count, b.count, 1))
  }
  private static let plain = Set("open search in the and a an of for on is are was who what when where how why pe par ka ki ke ko se mein me main karo kar do de hai hain tha kholo khol dashboard pricing song notes note band baje kal aaj subah shaam raat malik kaun bana aur naya nayi lana up now last best can call dance daily versus whatever were cause this that with from my your please send message tell price time date open close play stop start turn write type click press bolo batao likho chalao chala mausam gaana year team match movie story still some same more most many much very every never ever over under after before about would could should there their them then than these those which while will just like love have has had here her his him she they you we me it".split(separator: " ").map(String.init))

  /// A word of the language, in the Mac's own English or Hindi word list.
  private static func isReal(_ t: String) -> Bool {
    let w = t.trimmingCharacters(in: .punctuationCharacters), hindi = w.unicodeScalars.contains { (0x900...0x97F).contains($0.value) }
    return !w.isEmpty && NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: hindi ? "hi" : "en", wrap: false, inSpellDocumentWithTag: 0, wordCount: nil).length == 0
  }

  /// names: apps, sites, contacts and cities you may have meant.
  /// A real word stays what it is unless it is the name: "water" once became the app "Weather". `careful: false` is only for measuring that.
  static func words(_ said: String, names: [String], careful: Bool = true) -> String {
    var w: [String] = [], real: [Bool] = [], latin: [Bool] = []
    for t in said.replacingOccurrences(of: "।", with: ".").replacingOccurrences(of: "。", with: ".").split(separator: " ").map(String.init) {
      real.append(careful && isReal(t)); latin.append(!t.unicodeScalars.contains { (0x900...0x97F).contains($0.value) })
      guard t.unicodeScalars.contains(where: { (0x900...0x97F).contains($0.value) }) else { w.append(t); continue }
      let end = t.reversed().prefix { ".,?!".contains($0) }, core = String(t.dropLast(end.count)); w.append((english(core) ?? roman(core)) + String(end.reversed()))
    }
    // "hearts app", "varts app", "nav baje": the same few slips again and again.
    let slips = w.joined(separator: " ").replacing(#/(?i)\b(?:avd)?(?:h|v|w|vh)[ae]+r?t['’]?s? ?(?:app|aap|epp?|ep)\b/#, with: "WhatsApp").replacing(#/(?i)\bna+v (?=baje)/#, with: "nau ").split(separator: " ").map(String.init)
    if slips.count != w.count { real = slips.map { careful && isReal($0) }; latin = slips.map { _ in true } }; w = slips
    let known = names.map { ($0, sound($0)) }.filter { $0.1.count > 3 }
    var out: [String] = [], i = 0
    while i < w.count {
      var best: (Double, Int, String)?
      for n in 1...min(3, w.count - i) {
        let part = w[i..<(i + n)].map { $0.trimmingCharacters(in: .punctuationCharacters) }
        if part.contains(where: { plain.contains($0.lowercased()) }) { break }
        if n > 1, w[i..<(i + n - 1)].contains(where: { $0.last.map { ".,?!".contains($0) } ?? false }) { break }
        let k = sound(part.joined()), most = real[i..<(i + n)].allSatisfy { $0 } ? 0.1 : 0.24; guard k.count > 3 else { continue }
        for (name, s) in known where s.first == k.first || (Set("kg").contains(s.first!) && Set("kg").contains(k.first!)) { let d = gap(k, s); if d <= most, n > 1 || !real[i] || !latin[i] || name.lowercased() == part[0].lowercased(), d < best?.0 ?? 1 { best = (d, n, name) } }
      }
      if let b = best { let last = w[i + b.1 - 1], end = String(last.reversed().prefix { ".,?!".contains($0) }.reversed()); out.append(b.2 + end); i += b.1 } else { out.append(w[i]); i += 1 }
    }
    return out.joined(separator: " ").replacing(#/(?i)\b(next|node|vue|react)\. ?js\b/#) { "\($0.1).js" }
  }
}
