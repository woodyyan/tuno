import SwiftUI
import TunoKit

struct Chip: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 13, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink2)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Palette.chip))
    }
}

struct CloseButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Palette.ink2)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Palette.chip))
        }
        .accessibilityLabel("关闭")
    }
}

/// 练习四步：听 · 想 · 唱 · 看。current = 4 表示全部完成。
struct StepBar: View {
    let current: Int
    private let labels = ["听", "想", "唱", "看"]

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<4, id: \.self) { i in
                VStack(spacing: 5) {
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(Color(hex: 0xDEDEE8))
                            Capsule().fill(Palette.brand)
                                .frame(width: i < current ? g.size.width : i == current ? g.size.width * 0.55 : 0)
                        }
                    }
                    .frame(height: 4)
                    Text(labels[i])
                        .font(.system(size: 12, weight: i == current ? .bold : .medium))
                        .foregroundStyle(i <= current ? Palette.brand : Palette.ink3)
                }
            }
        }
        .animation(.easeInOut(duration: 0.3), value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("第 \(min(current + 1, 4)) 步，共 4 步")
    }
}

/// 今日目标分段环（借鉴健身圆环）
struct GoalRing: View {
    let done: Int
    let goal: Int
    var lineWidth: CGFloat = 10

    var body: some View {
        let n = max(1, goal)
        let gap = n == 1 ? 0 : (n <= 4 ? 0.075 : 0.05)
        ZStack {
            ForEach(0..<n, id: \.self) { i in
                Circle()
                    .trim(from: Double(i) / Double(n) + gap / 2, to: Double(i + 1) / Double(n) - gap / 2)
                    .stroke(i < done ? (i % 2 == 0 ? Palette.brand : Palette.brand2) : Palette.track,
                            style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            VStack(spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    Text("\(min(done, goal))").font(.system(size: 24, weight: .bold))
                    Text("/\(goal)").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.ink3)
                }
                .monospacedDigit()
                Text("今日关卡").font(.system(size: 11)).foregroundStyle(Palette.ink3)
            }
        }
        .padding(lineWidth / 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("今日已练 \(min(done, goal)) 关，目标 \(goal) 关")
    }
}

struct ScoreRing: View {
    let score: Int
    let tone: Tone
    var size: CGFloat = 120

    var body: some View {
        ZStack {
            Circle().stroke(Palette.toneSoft(tone), lineWidth: 11)
            Circle()
                .trim(from: 0, to: Double(score.clamped(0, 100)) / 100)
                .stroke(Palette.toneStrong(tone), style: StrokeStyle(lineWidth: 11, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text("\(score)").font(.system(size: size * 0.33, weight: .bold)).monospacedDigit()
                Text("满分 100").font(.system(size: 11)).foregroundStyle(Palette.ink3)
            }
        }
        .frame(width: size, height: size)
        .padding(5)
    }
}

struct PermissionCard: View {
    var title = "麦克风权限没打开"
    var message = "音芽要听你唱歌才能判断音准。声音只在这台手机上分析，不上传。"
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "mic.slash.fill").foregroundStyle(Palette.bad)
                Text(title).font(.system(size: 16, weight: .semibold))
            }
            Text(message).font(.system(size: 14)).foregroundStyle(Palette.ink2)
            Button("去设置里打开") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(SecondaryButtonStyle())
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Palette.badSoft))
    }
}

/// 播放标准音时的呼吸动画
struct PulseRings: View {
    @State private var on = false

    var body: some View {
        ZStack {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Palette.brand.opacity(0.06 + Double(i) * 0.035))
                    .scaleEffect(on ? 1 - Double(i) * 0.22 : 0.88 - Double(i) * 0.22)
            }
            BrandMark(color: Palette.brand).frame(width: 88, height: 88)
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { on = true }
        }
    }
}

/// 静默倒数：用同心标识的两条弧当进度，2 → 1 → 0
struct CountdownArcs: View {
    let count: Int

    var body: some View {
        ZStack {
            ArcShape(from: 290, to: 430, inset: 8)
                .stroke(count <= 1 ? Palette.brand : Palette.track, style: StrokeStyle(lineWidth: 16))
            ArcShape(from: 110, to: 250, inset: 8)
                .stroke(count <= 0 ? Palette.brand : Palette.track, style: StrokeStyle(lineWidth: 16))
            Text("\(max(count, 0))")
                .font(.system(size: 112, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(Palette.brand)
                .contentTransition(.numericText(countsDown: true))
        }
        .animation(.easeInOut(duration: 0.25), value: count)
        .accessibilityLabel("倒数 \(max(count, 0))")
    }
}

/// 导出练习数据（JSON，与网页版格式一致），走系统分享面板
struct ExportLink<Label: View>: View {
    @Environment(AppModel.self) private var model
    @State private var url: URL?
    let label: Label

    init(@ViewBuilder label: () -> Label) {
        self.label = label()
    }

    var body: some View {
        Group {
            if let url {
                ShareLink(item: url) { label }
            } else {
                label.opacity(0.4)
            }
        }
        .task(id: model.progress.history.count) {
            url = try? model.exportFile()
        }
    }
}
