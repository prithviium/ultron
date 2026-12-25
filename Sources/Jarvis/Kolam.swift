import SwiftUI

enum Mood: Equatable { case waiting, listening, working, asking, speaking }

extension Color {
  static let floor = Color(red: 0.32, green: 0.12, blue: 0.09), flour = Color(red: 0.99, green: 0.95, blue: 0.88), turmeric = Color(red: 0.95, green: 0.70, blue: 0.22)
}

/// Jarvis's face: a grid of dots, and one unbroken line that is drawn as he works. It stays open while he waits for your yes, and
/// closes when the job is done. Every request (`seed`) draws a different kolam.
struct Kolam: View {
  var mood: Mood
  var level: Double
  var seed: Int
  var since: Date
  @Environment(\.accessibilityReduceMotion) private var still

  /// Always the last pattern asked for, so a frame costs no more than drawing it.
  private static var made: (seed: Int, line: [CGPoint]) = (-1, [])
  static func points(_ seed: Int) -> [CGPoint] {
    if made.seed != seed { made = (seed, Weave.line(seed: seed)) }
    return made.line
  }

  /// How much of the line is there: it slows down as it goes but never claims to be finished before the work is.
  static func part(_ mood: Mood, after t: Double) -> Double {
    switch mood {
    case .waiting, .listening: 0
    case .working: 0.86 * (1 - exp(-t / 2.2))
    case .asking: 0.86
    case .speaking: min(1, 0.7 + t / 1.2)
    }
  }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: still || mood == .waiting || mood == .asking)) { clock in
      Canvas { g, size in
        let t = still ? 60 : clock.date.timeIntervalSince(since), gap = min(size.width / (Double(Weave.across) + 0.3), size.height / (Double(Weave.down) + 0.3))
        func place(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: size.width / 2 + (x - Double(Weave.across)) * gap / 2, y: size.height / 2 + (y - Double(Weave.down)) * gap / 2) }
        for y in 0..<Weave.down { for x in 0..<Weave.across {
          let far = hypot(Double(2 * x + 1 - Weave.across), Double(2 * y + 1 - Weave.down)), sleepy = mood == .waiting && far > 2
          let jump = mood == .listening && !still ? sin(t * 9 - far * 1.1) * level * gap * 0.35 : 0, d = gap * (sleepy ? 0.07 : 0.11)
          let at = place(Double(2 * x + 1), Double(2 * y + 1))
          g.fill(Path(ellipseIn: CGRect(x: at.x - d, y: at.y + jump - d, width: d * 2, height: d * 2)), with: .color(.turmeric.opacity(sleepy ? 0.35 : 0.95)))
        } }
        let part = Self.part(mood, after: t)
        guard part > 0 else { return }
        // Each crossing is only a control point, so the line runs straight through the middle and turns softly at the edges.
        let ring = Self.points(seed).map { place($0.x, $0.y) }, n = ring.count
        func half(_ k: Int) -> CGPoint { let a = ring[k % n], b = ring[(k + 1) % n]; return CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        var line = Path(); line.move(to: half(0))
        for k in 1...n { line.addQuadCurve(to: half(k), control: ring[k % n]) }
        g.stroke(line.trimmedPath(from: 0, to: part), with: .color(.flour), style: .init(lineWidth: gap * 0.12, lineCap: .round, lineJoin: .round))
      }
    }
    .accessibilityHidden(true)
  }
}

/// The rule of a sikku kolam. Dots sit at odd positions; the line runs diagonally through the gaps between them, turns back at the
/// edges, and also turns at a few "mirrors" that make each pattern its own. Only patterns that are one single closed line are used.
enum Weave {
  static let across = 5, down = 4
  private struct Rng: RandomNumberGenerator { var s: UInt64; mutating func next() -> UInt64 { s &+= 0x9E3779B97F4A7C15; var z = s; z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9; z = (z ^ (z >> 27)) &* 0x94D049BB133111EB; return z ^ (z >> 31) } }

  static func line(seed: Int) -> [CGPoint] {
    var rng = Rng(s: UInt64(bitPattern: Int64(seed)))
    for _ in 0..<400 { if let l = trace(mirrors(&rng)) { return l } }
    return trace([:])! // no mirrors: always one line, because 5 and 4 share no factor
  }

  /// Mirrors on a few gaps, repeated left-right and top-bottom so the pattern is symmetric. true = upright.
  private static func mirrors(_ rng: inout Rng) -> [Int: Bool] {
    let w = 2 * across, h = 2 * down; var m: [Int: Bool] = [:]
    for y in 1...down { for x in 1...across where (x + y) % 2 == 1 && Int.random(in: 0..<10, using: &rng) < 3 {
      let up = Bool.random(using: &rng)
      for (a, b) in [(x, y), (w - x, y), (x, h - y), (w - x, h - y)] { m[b * (w + 1) + a] = up }
    } }
    return m
  }

  /// Follows the line until it closes. nil when it closes before passing all four sides of every dot (then there would be a second line).
  static func trace(_ mirrors: [Int: Bool]) -> [CGPoint]? {
    let w = 2 * across, h = 2 * down; var x = 1, y = 0, dx = 1, dy = 1, out: [CGPoint] = []
    repeat {
      out.append(CGPoint(x: x, y: y)); x += dx; y += dy
      if x == 0 || x == w { dx = -dx } else if y == 0 || y == h { dy = -dy } else if let up = mirrors[y * (w + 1) + x] { if up { dx = -dx } else { dy = -dy } }
      if out.count > 4 * across * down { return nil }
    } while !(x == 1 && y == 0 && dx == 1 && dy == 1)
    return out.count == 4 * across * down ? out : nil
  }
}
