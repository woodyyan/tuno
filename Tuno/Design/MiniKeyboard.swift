import SwiftUI
import TunoKit

/// 迷你钢琴键盘：把练习音域直接画出来（校准结果页）。
struct MiniKeyboard: View {
    let range: PitchRange
    let center: Int

    var body: some View {
        Canvas { ctx, size in
            let startC = Int((Double(range.low - 2) / 12).rounded(.down)) * 12
            var endC = Int((Double(range.high + 2) / 12).rounded(.up)) * 12
            if endC - startC < 24 { endC = startC + 24 }
            let whites = (startC...endC).filter(Music.isNatural)
            let ww = size.width / CGFloat(whites.count)
            let wh = size.height
            func inRange(_ m: Int) -> Bool { m >= range.low && m <= range.high }

            for (i, m) in whites.enumerated() {
                let r = CGRect(x: CGFloat(i) * ww + 0.75, y: 0, width: ww - 1.5, height: wh)
                let fill: Color = m == center ? Palette.brand : inRange(m) ? Palette.brandLine : Palette.card
                ctx.fill(Path(roundedRect: r, cornerRadius: 4), with: .color(fill))
                ctx.stroke(Path(roundedRect: r, cornerRadius: 4), with: .color(inRange(m) ? Palette.brandLine : Palette.line2), lineWidth: 1)
                if m == center || Music.pitchClass(m) == 0 {
                    let color: Color = m == center ? Palette.onBrand : (m == 60 ? Palette.brandInk : Palette.ink3)
                    ctx.draw(Text(Music.noteName(m)).font(.system(size: m == center ? 11 : 10, weight: m == center ? .bold : .regular)).foregroundStyle(color),
                             at: CGPoint(x: r.midX, y: wh - 11))
                }
            }
            let bw = ww * 0.6
            for m in startC...endC where Music.isBlackKey(m) {
                guard let idx = whites.firstIndex(of: m - 1) else { continue }
                let r = CGRect(x: CGFloat(idx + 1) * ww - bw / 2, y: 0, width: bw, height: wh * 0.6)
                let fill: Color = m == center ? Palette.brand : inRange(m) ? Palette.brand2 : Palette.blackKey
                ctx.fill(Path(roundedRect: r, cornerRadius: 3), with: .color(fill))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("练习音域 \(Fmt.range(range))，舒适音 \(Music.noteName(center))")
    }
}