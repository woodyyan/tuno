import SwiftUI

/// 音芽 Nootie 标识：一把「分叉的音符」——U 形调音叉加一颗橙色圆点。
/// 几何按 1024 画布量取：两臂中心线 x=341 / 682（顶端 y=299.5），笔宽 85，半圆圆心 (511.5, 432)、半径 170.5，
/// 底部短茎到 y=776.5，圆点圆心 (511.5, 429)、半径 42。整体外框 425 × 562（y 257…819）。
struct BrandMark: View {
    /// 叉身颜色（默认炭黑；深色底上可传白色）
    var color: Color = Palette.markAdaptive
    /// 圆点颜色（默认暖橙）
    var dot: Color = Palette.markDot

    var body: some View {
        Canvas { ctx, size in
            // 以 425 × 562 的图形外框居中铺满，留 2% 余量
            let s = min(size.width / 425, size.height / 562) * 0.98
            let ox = size.width / 2 - 511.5 * s
            let oy = size.height / 2 - 538 * s
            func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: ox + x * s, y: oy + y * s) }
            let w = 85 * s

            // 叉身：两臂 + 半圆，一笔画完
            var fork = Path()
            fork.move(to: p(341, 299.5))
            fork.addLine(to: p(341, 432))
            let steps = 48
            for i in 1...steps {
                let deg = 180.0 - 180.0 * Double(i) / Double(steps)   // 从左臂经底部转到右臂
                let rad = deg * .pi / 180
                fork.addLine(to: p(511.5 + 170.5 * cos(rad), 432 + 170.5 * sin(rad)))
            }
            fork.addLine(to: p(682, 299.5))
            ctx.stroke(fork, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round))

            // 底部短茎
            var stem = Path()
            stem.move(to: p(511.5, 602.5))
            stem.addLine(to: p(511.5, 776.5))
            ctx.stroke(stem, with: .color(color), style: StrokeStyle(lineWidth: w, lineCap: .round))

            // 圆点
            let c = p(511.5, 429)
            let r = 42 * s
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)), with: .color(dot))
        }
        .aspectRatio(425.0 / 562.0, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// App 图标底板：暖米白渐变 + 标识，对应 1024 图标「暖纸底 + 炭黑叉 + 橙点」。
struct AppIconTile: View {
    var size: CGFloat = 64

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.235, style: .continuous)
            .fill(Palette.iconPaper)
            .frame(width: size, height: size)
            .overlay(BrandMark(color: Palette.markInk).frame(width: size * 0.55, height: size * 0.55))
            .shadow(color: Color(hex: 0x161628, opacity: 0.16), radius: size * 0.14, y: size * 0.07)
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