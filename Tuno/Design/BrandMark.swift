import SwiftUI

/// 「同心 / Concentric」标识：上下各开 40° 缺口的圆环 + 正中实心点。
/// 几何与 brand/v2/build.py 一致：画布 960，半径 396，笔宽 72，点半径 120。
struct BrandMark: View {
    var color: Color = Palette.brand

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height)
            let k = s / 960
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let style = StrokeStyle(lineWidth: 72 * k, lineCap: .butt, lineJoin: .round)
            ctx.stroke(ArcShape.arc(center: c, radius: 396 * k, from: 290, to: 430), with: .color(color), style: style)
            ctx.stroke(ArcShape.arc(center: c, radius: 396 * k, from: 110, to: 250), with: .color(color), style: style)
            let d = 120 * k
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - d, y: c.y - d, width: 2 * d, height: 2 * d)), with: .color(color))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// 屏幕坐标（y 向下）里的圆弧：0° = 3 点钟，90° = 6 点钟，270° = 12 点钟，按角度递增方向（顺时针）画。
struct ArcShape: Shape {
    var from: Double
    var to: Double
    var inset: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        Self.arc(center: CGPoint(x: rect.midX, y: rect.midY),
                 radius: min(rect.width, rect.height) / 2 - inset, from: from, to: to)
    }

    static func arc(center c: CGPoint, radius r: CGFloat, from: Double, to: Double) -> Path {
        var p = Path()
        let steps = max(2, Int(abs(to - from) / 2))
        for i in 0...steps {
            let deg = from + (to - from) * Double(i) / Double(steps)
            let rad = deg * .pi / 180
            let pt = CGPoint(x: c.x + r * cos(rad), y: c.y + r * sin(rad))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

struct AppIconTile: View {
    var size: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
            .fill(.brandGradient)
            .frame(width: size, height: size)
            .overlay(BrandMark(color: .white).frame(width: size * 0.58, height: size * 0.58))
            .shadow(color: Palette.brand.opacity(0.32), radius: size * 0.16, y: size * 0.08)
    }
}
