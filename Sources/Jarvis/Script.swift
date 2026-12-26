import Foundation

/// Hindi for the eye: "मैं बढ़िया हूँ यार" is spoken as it is, and shown as "main badhiya hoon yaar". English words stay as they are.
func roman(_ text: String) -> String {
  var out = "", word = ""
  func flush() { if !word.isEmpty { out += Hindi.word(word); word = "" } }
  for u in text.precomposedStringWithCanonicalMapping.unicodeScalars {
    if u.value == 0x964 { flush(); out += "."; continue } // the Hindi full stop
    if (0x900...0x97F).contains(u.value) || u.value == 0x200C || u.value == 0x200D { word.unicodeScalars.append(u) } else { flush(); out.unicodeScalars.append(u) }
  }
  flush()
  return out
}

enum Script { static func isHabit(_ w: String) -> Bool { Hindi.habit[w] != nil } }
private enum Hindi {
  /// Everyday words people spell by habit, not by sound.
  static let habit: [String: String] = Dictionary(uniqueKeysWithValues: "कोई koi,दूँ doon,दूं doon,लूँ loon,करूँ karoon,खोलूँ kholoon,लिखूँ likhoon,मैं main,रहने rehne,रहना rehna,पहले pehle,कहना kehna,में mein,हूँ hoon,हूं hoon,है hai,हैं hain,हो ho,नहीं nahi,नही nahi,यह yeh,ये yeh,वह woh,वो woh,और aur,क्या kya,क्यों kyun,क्यूँ kyun,तो toh,भी bhi,ही hi,की ki,के ke,का ka,को ko,से se,पर par,पे pe,तू tu,तुम tum,तेरा tera,मेरा mera,यार yaar,भाई bhai,कैसा kaisa,कैसे kaise,कैसी kaisi,बता bata,आज aaj,कल kal,अरे arre,अच्छा accha,अच्छी acchi,ठीक theek,बहुत bahut,कुछ kuch,सब sab,चल chal,दिन din,हाँ haan,हां haan,ना na,मत mat,गया gaya,गई gayi,गयी gayi,रहा raha,रही rahi,रहे rahe,बढ़िया badhiya,ज़्यादा zyada,ज्यादा zyada,थोड़ा thoda,मज़ा maza,मज़े maze,ज़रूर zaroor,काम kaam,बात baat,बाद baad,यहाँ yahan,वहाँ wahan,कहाँ kahan,मुझे mujhe,तुझे tujhe,हुआ hua,हुई hui,लिए liye,वाला wala,वाली wali,दोस्त dost,नींद neend,सुबह subah,घर ghar,चाय chai,एक ek,दो do".split(separator: ",").map { let p = $0.split(separator: " "); return (String(p[0]), String(p[1])) })
  static let letters: [Character: String] = Dictionary(uniqueKeysWithValues: zip("कखगघङचछजझञटठडढणतथदधनपफबभमयरलवशषसहळ", ["k", "kh", "g", "gh", "n", "ch", "chh", "j", "jh", "n", "t", "th", "d", "dh", "n", "t", "th", "d", "dh", "n", "p", "ph", "b", "bh", "m", "y", "r", "l", "v", "sh", "sh", "s", "h", "l"]))
  static let signs: [Character: String] = ["ा": "a", "ि": "i", "ी": "I", "ु": "u", "ू": "U", "ृ": "ri", "े": "e", "ै": "ai", "ो": "o", "ौ": "au", "ॉ": "o", "ॅ": "e"]
  static let vowels: [Character: String] = ["अ": "a", "आ": "aa", "इ": "i", "ई": "ee", "उ": "u", "ऊ": "oo", "ऋ": "ri", "ए": "e", "ऐ": "ai", "ओ": "o", "औ": "au", "ऑ": "o"]
  static let dotted: [String: String] = ["k": "q", "kh": "kh", "g": "g", "j": "z", "d": "d", "dh": "dh", "ph": "f"]

  static func word(_ w: String) -> String {
    if let h = habit[w] ?? habit[w.precomposedStringWithCanonicalMapping] { return h }
    // Letter by letter: a consonant, then its vowel ("" = the silent-or-not "a" that Hindi does not write).
    var parts: [(c: String, v: String?, bare: Bool)] = []
    for u in w.unicodeScalars.map(Character.init) {
      if let c = letters[u] { parts.append((c, "", false)) } else if let v = vowels[u] { parts.append(("", v, false)) }
      else if parts.isEmpty { continue }
      else if let s = signs[u] { parts[parts.count - 1].v = s }
      else if u == "्" { parts[parts.count - 1].v = nil }
      else if u == "़" { let c = parts[parts.count - 1].c; parts[parts.count - 1].c = dotted[c] ?? c }
      else if u == "\u{902}" || u == "\u{901}" { parts[parts.count - 1].bare = true }
      else if let d = "०१२३४५६७८९".firstIndex(of: u) { parts.append(("", String("०१२३४५६७८९".distance(from: "०१२३४५६७८९".startIndex, to: d)), false)) }
    }
    // Which unwritten "a" is spoken? Not the last one, and, going back from the end, not one between two spoken syllables ("samajhna").
    var spoken = parts.map { $0.v != nil }
    for i in parts.indices.reversed() where parts[i].v == "" && i > 0 {
      let last = i == parts.count - 1
      spoken[i] = !(last || (spoken[i - 1] && !parts[i - 1].bare && spoken[i + 1] && !parts[i + 1].c.isEmpty)) || parts[i].bare
    }
    var out = ""
    for (i, p) in parts.enumerated() {
      if p.c.isEmpty, i > 0, p.v == "e" || p.v == "ee" || p.v == "i" { out += "y" } // jayega, not jaega
      out += p.c
      if p.v == "" { if spoken[i] { out += "a" }
      } else if let v = p.v {
        // A long vowel before a silent ending is written long: "raat", "seen", "bhool", but "kya", "ki", "tu".
        let stretch = !p.c.isEmpty && !out.contains("aa") && i == parts.count - 2 && parts[i + 1].v == "" && !p.bare
        out += stretch ? (v == "a" ? "aa" : v == "I" ? "ee" : v == "U" ? "oo" : v) : v.lowercased()
      }
      if p.bare { out += "n" }
    }
    return out
  }
}
