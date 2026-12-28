import SwiftUI
import TunoKit

/// 解锁庆祝：半屏 Sheet + 彩纸 + 成功震动；「现在试一句」直接进新关卡。
struct UnlockSheet: View {
    let stage: StageID
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var burst = false

    private static let pieces: [(x: CGFloat, y: CGFloat, color: Color, w: CGFloat, h: CGFloat, angle: Double)] = [
        (-62, -58, Palette.okFill, 8, 8, 20), (66, -40, Color(hex: 0x14B8A6), 7, 7, 0),
        (-72, 44, Palette.brand2, 6, 10, -30), (48, 60, Palette.badFill, 8, 8, 45),
        (8, -76, Palette.brand, 5, 9, 15), (-30, 72, Palette.goodFill, 7, 7, 60),
        (80, 8, Palette.okFill, 6, 10, -15), (-84, -6, Palette.badFill, 6, 6, 0),
    ]

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle().fill(RadialGradient(colors: [Palette.brand.opacity(0.18), .clear], center: .center, startRadius: 0, endRadius: 80))
                    .frame(width: 170, height: 170)
                ForEach(Self.pieces.indices, id: \.self) { i in
                    let p = Self.pieces[i]
                    RoundedRectangle(cornerRadius: 2)
                        .fill(p.color)
                        .frame(width: p.w, height: p.h)
                        .rotationEffect(.degrees(burst ? p.angle + 90 : p.angle))
                        .offset(x: burst ? p.x : 0, y: burst ? p.y : 0)
                        .opacity(burst ? 1 : 0)
                }
                AppIconTile(size: 96).scaleEffect(burst ? 1 : 0.6)
            }
            .frame(height: 170)
            .padding(.top, 24)

            Text("新阶段已解锁").font(.system(size: 15, weight: .semibold)).foregroundStyle(Palette.brand).padding(.top, 12)
            Text(Curriculum.name(stage)).font(.system(size: 30, weight: .bold)).padding(.top, 2)
            Text(description)
                .font(.system(size: 15))
                .foregroundStyle(Palette.ink2)
                .multilineTextAlignment(.center)
                .padding(.top, 8)
            if let prev = PracticeProgress.previous(of: stage), let avg = model.progress.recentAverage(of: prev) {
                HStack(spacing: 4) {
                    Text("「\(Curriculum.name(prev))」近 3 次均分")
                    Text("\(avg)").fontWeight(.bold).foregroundStyle(Palette.good)
                }
                .font(.system(size: 13))
                .foregroundStyle(Palette.ink2)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(RoundedRectangle(cornerRadius: 8).fill(Palette.bg))
                .padding(.top, 16)
            }
            Spacer(minLength: 20)
            Button("现在试一句") {
                model.queuedStage = stage
                dismiss()
            }
            .buttonStyle(PrimaryButtonStyle())
            Button("稍后") { dismiss() }.buttonStyle(TextActionStyle(color: Palette.ink2))
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 8)
        .frame(maxWidth: Layout.maxColumn)
        .onAppear {
            Haptics.success()
            withAnimation(.spring(response: 0.6, dampingFraction: 0.6)) { burst = true }
        }
    }

    private var description: String {
        switch stage {
        case .interval: "两个音之间的跳跃，\n练耳朵和嗓子的「距离感」。"
        case .phrase: "用钢琴弹你熟悉的旋律，跟着唱。\n小星星、茉莉花、送别……"
        case .challenge: "一整句一次唱完，中途不看提示。\n速度也会快一点。"
        default: Curriculum.meta(stage).desc
        }
    }
}
