import SwiftUI
import TunoKit

/// 节奏时间轴：每个音一段，长度 = 时值。
struct NoteTimeline: View {
    let notes: [Note]
    /// 正在播放的音（听的阶段）
    var activeIndex: Int?
    /// 播放头位置（拍）；唱的阶段用，之前的音标绿
    var playheadBeat: Double?
    var showLabels = true
    var height: CGFloat = 44

    var body: some View {
        GeometryReader { geo in
            let total = max(0.001, notes.map { $0.start + $0.dur }.max() ?? 1)
            let inset: CGFloat = 8
            let w = geo.size.width - inset * 2
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.bg)
                ForEach(notes.indices, id: \.self) { i in
                    let n = notes[i]
                    let x = inset + CGFloat(n.start / total) * w
                    let bw = max(6, CGFloat(n.dur / total) * w - 4)
                    let style = style(for: i, note: n)
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(style.fill)
                        .frame(width: bw, height: height - 16)
                        .overlay(alignment: .leading) {
                            if showLabels && bw > 34 {
                                Text(Music.noteName(n.midi))
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundStyle(style.text)
                                    .padding(.leading, 8)
                                    .lineLimit(1)
                            }
                        }
                        .offset(x: x, y: 8)
                }
                if let beat = playheadBeat, beat >= 0 {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(Palette.ink)
                        .frame(width: 2, height: height - 8)
                        .offset(x: inset + CGFloat(min(beat, total) / total) * w - 1, y: 4)
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("节奏：\(notes.map { Music.noteName($0.midi) }.joined(separator: "，"))")
    }

    private func style(for i: Int, note: Note) -> (fill: Color, text: Color) {
        if let beat = playheadBeat {
            if beat >= note.start + note.dur { return (Palette.goodFill, Palette.good) }
            if beat >= note.start { return (Palette.brand, Palette.onBrand) }
            return (Palette.brandLine, Palette.brandInk)
        }
        if let a = activeIndex { return a == i ? (Palette.brand, Palette.onBrand) : (Palette.brandLine, Palette.brandInk) }
        return (Palette.brandLine, Palette.brand)
    }
}