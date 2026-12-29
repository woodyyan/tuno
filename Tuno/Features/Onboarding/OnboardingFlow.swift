import SwiftUI

/// 首次启动：欢迎 → 麦克风授权 → 音域校准
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var model
    @State private var step = 0

    var body: some View {
        ZStack {
            if step == 0 {
                WelcomeView {
                    Task {
                        _ = await model.pitch.requestPermission()
                        withAnimation(.easeInOut) { step = 1 }
                    }
                }
                .transition(.opacity)
            } else {
                CalibrationView(mode: .onboarding) { model.onboarded = true }
                    .transition(.move(edge: .trailing))
            }
        }
    }
}

struct WelcomeView: View {
    let onStart: () -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                AppIconTile(size: 116).padding(.top, 72)
                Text("音芽")
                    .font(.system(size: 44, weight: .bold))
                    .tracking(2)
                    .padding(.top, 28)
                Text("NOOTIE")
                    .font(.system(size: 15, weight: .semibold))
                    .tracking(5)
                    .foregroundStyle(Palette.brandInk)
                Text("每天 5 分钟，把音准练回来")
                    .font(.system(size: 19))
                    .foregroundStyle(Palette.ink2)
                    .padding(.top, 18)

                VStack(alignment: .leading, spacing: 20) {
                    feature("play.fill", "听 → 静默 → 独立唱", "不跟唱，才练得出真实的音高记忆")
                    feature("chart.line.uptrend.xyaxis", "告诉你偏了多少、往哪偏", "用音分衡量，不只说对或错")
                    feature("lock.fill", "录音只留在这台手机", "不注册、不上传")
                }
                .padding(.top, 44)
            }
            .padding(.horizontal, 28)
            .frame(maxWidth: Layout.maxColumn)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(alignment: .top) {
            RadialGradient(colors: [Palette.glow.opacity(0.14), .clear], center: .top, startRadius: 0, endRadius: 380)
                .frame(height: 420)
                .ignoresSafeArea()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button("开始，先测一下音域", action: onStart).buttonStyle(PrimaryButtonStyle())
                Text("会请求麦克风权限 · 戴耳机效果最好")
                    .font(.system(size: 13))
                    .foregroundStyle(Palette.ink3)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
            .frame(maxWidth: Layout.maxColumn)
            .frame(maxWidth: .infinity)
            .background(Palette.bg)
        }
        .background(Palette.bg.ignoresSafeArea())
    }

    private func feature(_ icon: String, _ title: String, _ sub: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Palette.brandInk)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Palette.brandSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 16, weight: .semibold))
                Text(sub).font(.system(size: 14)).foregroundStyle(Palette.ink2)
            }
        }
    }
}