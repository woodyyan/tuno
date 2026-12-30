import SwiftUI

enum AppTab: Hashable { case today, progress, settings }

struct MainTabView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: AppTab = .today

    var body: some View {
        @Bindable var model = model
        TabView(selection: $tab) {
            Tab("今日", systemImage: "smallcircle.filled.circle", value: AppTab.today) {
                TodayView()
            }
            Tab("进步", systemImage: "chart.line.uptrend.xyaxis", value: AppTab.progress) {
                ProgressScreen()
            }
            Tab("设置", systemImage: "gearshape", value: AppTab.settings) {
                SettingsScreen()
            }
        }
        // iPhone Duo 展开 / 横屏等宽屏下自动切成侧边栏样式；折叠态与普通 iPhone 一样是底部 Tab
        .tabViewStyle(.sidebarAdaptable)
        .fullScreenCover(item: $model.activePractice, onDismiss: model.practiceDismissed) { request in
            PracticeContainer(request: request).environment(model)
        }
        .sheet(item: $model.unlockSheet, onDismiss: model.unlockSheetDismissed) { stage in
            UnlockSheet(stage: stage)
                .environment(model)
                .presentationBackground(Palette.bg)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

struct PracticeContainer: View {
    let request: PracticeRequest

    var body: some View {
        if request.stage == .discriminate {
            DiscriminationView()
        } else {
            PracticeView(request: request)
        }
    }
}
