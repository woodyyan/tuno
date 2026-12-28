import SwiftUI

@main
struct TunoApp: App {
    @State private var model: AppModel
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AudioService.shared.bootstrap()
        _model = State(initialValue: AppModel())
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .preferredColorScheme(.light)
                .tint(Palette.brand)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                AudioService.shared.resume()
                model.pitch.refreshPermission()
            }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            if model.onboarded {
                MainTabView().transition(.opacity)
            } else {
                OnboardingFlow().transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: model.onboarded)
    }
}
