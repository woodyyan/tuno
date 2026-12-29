import SwiftUI
import TunoKit

/// 把进步页的数据报表渲染成一张图片，并提供分享 / 保存。
/// 导出 JSON 的功能仍在「设置 → 数据」里。
struct ShareCardScreen: View {
    let progress: PracticeProgress
    var dailyGoal = 3

    @Environment(\.dismiss) private var dismiss
    @State private var image: UIImage?
    @State private var showShare = false

    private var text: String {
        let score = progress.pitchScore
        let tail = score > 0 ? "音准分 \(score) 分，连续练习 \(progress.currentStreak()) 天。" : "连续练习 \(progress.currentStreak()) 天。"
        return "我在音芽练音准：\(tail)每天 5 分钟，把音准练回来 🎤"
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Palette.bg.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        Group {
                            if let image {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                                    .shadow(color: Color(hex: 0x1A1D23, opacity: 0.14), radius: 22, y: 12)
                            } else {
                                RoundedRectangle(cornerRadius: 22).fill(Palette.card)
                                    .aspectRatio(375.0 / 560.0, contentMode: .fit)
                                    .overlay(ProgressView())
                            }
                        }
                        .frame(maxWidth: 390)
                        Text("报表图片只包含练习数据，不含录音和个人信息。")
                            .font(.system(size: 12.5))
                            .foregroundStyle(Palette.ink3)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                }
            }
            .navigationTitle("分享我的进步")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .safeAreaInset(edge: .bottom) { actions }
        }
        .task {
            guard image == nil else { return }
            image = ShareCardRenderer.render(progress: progress, dailyGoal: dailyGoal)
        }
        .sheet(isPresented: $showShare) {
            if let image { ShareSheet(items: [image, text]) }
        }
    }

    @ViewBuilder private var actions: some View {
        VStack(spacing: 10) {
            Button {
                showShare = true
            } label: {
                Label("分享图片", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(image == nil)
            Button {
                if let image {
                    UIImageWriteToSavedPhotosAlbum(image, nil, nil, nil)
                    Haptics.success()
                }
            } label: {
                Label("保存到相册", systemImage: "arrow.down.to.line")
            }
            .buttonStyle(SecondaryButtonStyle())
            .disabled(image == nil)
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(Palette.bg)
    }
}

enum ShareCardRenderer {
    /// 375 pt 宽 @3x → 1125 × 1680 px
    @MainActor
    static func render(progress: PracticeProgress, now: Date = Date(), dailyGoal: Int = 3, scale: CGFloat = 3) -> UIImage? {
        let renderer = ImageRenderer(content: ShareCardView(progress: progress, now: now, dailyGoal: dailyGoal).environment(\.colorScheme, .light))
        renderer.scale = scale
        renderer.proposedSize = .init(width: 375, height: 560)
        return renderer.uiImage
    }
}

/// UIActivityViewController 的 SwiftUI 包装
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}