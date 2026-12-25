import AppKit
import SwiftUI

/// Floats over everything, takes typing, and does not pull you out of the app you are in.
final class FloorPanel: NSPanel {
  override var canBecomeKey: Bool { true }
  override func cancelOperation(_ sender: Any?) { (delegate as? Jarvis)?.dismiss() } // Esc
}

/// One small square that never changes size. The kolam fills it while you talk and moves up to make room for words; long answers scroll.
struct FloorView: View {
  @Bindable var j: Jarvis
  @FocusState private var typing: Bool
  static let side = 164.0
  private var words: Bool { !j.said.isEmpty || !j.heard.isEmpty }
  private func choice(_ t: String, _ yes: Bool) -> some View {
    Button { j.choose(yes) } label: { Text(t).font(.system(size: 12, weight: .medium)).frame(maxWidth: .infinity).padding(.vertical, 4).contentShape(.rect) }
      .buttonStyle(.plain).foregroundStyle(yes ? Color.floor : .flour).background(yes ? Color.turmeric : Color.flour.opacity(0.14), in: .rect(cornerRadius: 6))
  }
  var body: some View {
    VStack(spacing: 5) {
      Kolam(mood: j.mood, level: j.level, seed: j.seed, since: j.since).frame(height: words ? 44 : 112)
      if words {
        ViewThatFits(in: .vertical) { lines; ScrollView(showsIndicators: false) { lines } }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      }
      if j.yesNo { HStack(spacing: 6) { choice("Haan", true); choice("Nahi", false) } }
      else {
        TextField("", text: $j.typed, prompt: Text(j.mood == .listening ? "Listening" : "Type here").foregroundStyle(Color.flour.opacity(0.62)))
          .textFieldStyle(.plain).font(.system(size: 11)).foregroundStyle(Color.flour).focused($typing)
          .onSubmit { j.sendTyped() }.onChange(of: j.typed) { _, now in if !now.isEmpty { j.stopListening(); j.stay() } }
          .accessibilityLabel("Message to Jarvis")
      }
    }
    .padding(10).frame(width: Self.side, height: Self.side).background(Color.floor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    .onHover { $0 ? j.stay() : j.leaveSoon() }
    .onAppear { typing = true }
  }
  private var lines: some View {
    VStack(alignment: .leading, spacing: 2) {
      if !j.heard.isEmpty { Text(j.heard).font(.system(size: 10)).foregroundStyle(Color.turmeric).lineLimit(j.said.isEmpty ? 4 : 1).truncationMode(.head) }
      if !j.said.isEmpty { Text(j.said).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.flour).textSelection(.enabled) }
    }.frame(maxWidth: .infinity, alignment: .leading)
  }
}
