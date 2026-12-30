import SwiftUI
import TunoKit

/// Tab 3：设置。练习 / 声音与反馈 / 提醒 / 数据。
/// 导出练习数据（JSON，与网页版格式一致），走系统分享面板
private struct ExportLink<Label: View>: View {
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

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @State private var showCalibration = false
    @State private var confirmReset = false
    @State private var notificationDenied = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("练习") {
                    Button {
                        showCalibration = true
                    } label: {
                        row("pianokeys", Palette.brandInk, "练习音域") {
                            Text(model.progress.range.map(Fmt.range) ?? "未校准").foregroundStyle(Palette.ink3)
                            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Palette.ink3)
                        }
                    }
                    .buttonStyle(.plain)
                    Picker(selection: $model.dailyGoal) {
                        ForEach([3, 5, 8], id: \.self) { Text("\($0) 关").tag($0) }
                    } label: {
                        iconLabel("flame.fill", Palette.flame, "每日目标")
                    }
                    row("chart.line.uptrend.xyaxis", Palette.ink2, "当前难度") {
                        Text("\(model.progress.difficulty) / 10 · 自动调整").foregroundStyle(Palette.ink3)
                    }
                }

                Section("声音与反馈") {
                    row("pianokeys.inverse", Palette.brandInk, "标准音音色") {
                        Text("钢琴").foregroundStyle(Palette.ink3)
                    }
                    Toggle(isOn: $model.hapticsOn) { iconLabel("iphone.radiowaves.left.and.right", Palette.brandInk, "触感反馈") }
                    if model.hapticsOn {
                        Toggle(isOn: $model.beatHapticsOn) { iconLabel("metronome", Palette.brandInk, "唱旋律时每拍轻震") }
                    }
                    if model.hapticsOn {
                        Button {
                            Haptics.countdown(offsets: [0, 0.35, 0.7])
                        } label: {
                            HStack {
                                iconLabel("waveform", Palette.brandInk, "试一下震动", tint: Palette.brandInk)
                                Spacer()
                                Text("点一下").font(.system(size: 14)).foregroundStyle(Palette.ink3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Toggle(isOn: $model.headphoneReminder) { iconLabel("headphones", Palette.ink2, "开练前提醒戴耳机") }
                }

                Section {
                    Toggle(isOn: $model.proUnits) {
                        iconLabel("ruler", Palette.brandInk, "显示专业单位（音分）")
                    }
                } header: {
                    Text("显示")
                } footer: {
                    Text(model.proUnits
                         ? "偏差用音分（¢）表示：100¢ = 1 个半音。"
                         : "偏差用「琴键」表示：钢琴上相邻两个键（含黑键）算 1 个键。懂乐理可以打开，改用音分。")
                }

                Section {
                    Toggle(isOn: Binding(get: { model.reminderOn }, set: { on in
                        Task {
                            if !(await model.setReminder(on)) { notificationDenied = true }
                        }
                    })) {
                        iconLabel("bell.fill", Palette.flame, "每日练习提醒")
                    }
                    if model.reminderOn {
                        DatePicker(selection: reminderTime, displayedComponents: .hourAndMinute) {
                            Text("提醒时间").padding(.leading, 42)
                        }
                    }
                } header: {
                    Text("提醒")
                }

                Section {
                    ExportLink {
                        iconLabel("square.and.arrow.up", Palette.brandInk, "导出练习数据（JSON）", tint: Palette.brandInk)
                    }
                    Button(role: .destructive) {
                        confirmReset = true
                    } label: {
                        iconLabel("arrow.counterclockwise", Palette.bad, "重置全部进度", tint: Palette.bad)
                    }
                } header: {
                    Text("数据")
                } footer: {
                    Text("练习记录和录音只存在本机，不上传。导出的 JSON 与网页版 Intune 格式一致。\n音芽 Nootie \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Palette.bg.ignoresSafeArea())
            .navigationTitle("设置")
            .fullScreenCover(isPresented: $showCalibration) {
                CalibrationView(mode: .settings) { showCalibration = false }.environment(model)
            }
            .confirmationDialog("重置全部进度？", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("重置", role: .destructive) { model.resetAll() }
            } message: {
                Text("练习记录、解锁进度、难度和音域都会清空，不能恢复。建议先导出数据。")
            }
            .alert("通知权限没打开", isPresented: $notificationDenied) {
                Button("知道了", role: .cancel) {}
            } message: {
                Text("请到「设置 → 通知 → 音芽」里允许通知，再打开每日提醒。")
            }
        }
    }

    private var reminderTime: Binding<Date> {
        Binding {
            let m = model.reminderMinutes
            return Calendar.current.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: Date()) ?? Date()
        } set: { d in
            let c = Calendar.current.dateComponents([.hour, .minute], from: d)
            model.setReminderTime((c.hour ?? 20) * 60 + (c.minute ?? 0))
        }
    }

    private func iconLabel(_ icon: String, _ color: Color, _ title: String, tint: Color = Palette.ink) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.card)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(color))
            Text(title).foregroundStyle(tint)
        }
    }

    private func row<Trailing: View>(_ icon: String, _ color: Color, _ title: String, @ViewBuilder trailing: () -> Trailing) -> some View {
        HStack {
            iconLabel(icon, color, title)
            Spacer()
            HStack(spacing: 6) { trailing() }.font(.system(size: 15))
        }
        .contentShape(Rectangle())
    }
}