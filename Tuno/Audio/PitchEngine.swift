import AVFoundation
import TunoKit

/// 主线程侧的音高引擎：权限、开关麦克风、录音、把帧分发给当前页面。
@MainActor
@Observable
final class PitchEngine {
    enum Permission { case undetermined, granted, denied }

    private(set) var permission: Permission = .undetermined
    private(set) var isRunning = false

    /// 当前页面的帧回调（主线程）
    @ObservationIgnored var onFrame: ((PitchFrame) -> Void)?
    @ObservationIgnored private var processor: CaptureProcessor?
    @ObservationIgnored private var recordingURL: URL?
    /// 每次 stop() 自增：start() 等待期间被 stop 了，就不再标记为运行中
    @ObservationIgnored private var generation = 0

    init() { refreshPermission() }

    func refreshPermission() {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: permission = .granted
        case .denied: permission = .denied
        default: permission = .undetermined
        }
    }

    /// 首次会弹系统授权框；已拒绝时直接返回 false（页面引导去设置）
    func requestPermission() async -> Bool {
        refreshPermission()
        if permission == .granted { return true }
        if permission == .denied { return false }
        let ok = await AVAudioApplication.requestRecordPermission()
        refreshPermission()
        return ok
    }

    /// - Parameter band: 检测频段（Hz）；nil = 80–1000 Hz 全范围（校准用）
    @discardableResult
    func start(band: (min: Double, max: Double)? = nil) async -> Bool {
        guard permission == .granted else { return false }
        let token = generation
        let p = processor ?? CaptureProcessor { [weak self] frames in
            Task { @MainActor in self?.deliver(frames) }
        }
        processor = p
        let b = band ?? (80, 1000)
        p.setBand(min: b.min, max: b.max)
        do {
            try await AudioService.shared.startCapture(p)
            guard token == generation else { return false }
            isRunning = true
            return true
        } catch {
            isRunning = false
            return false
        }
    }

    func stop() {
        generation += 1
        processor?.stopRecording()
        AudioService.shared.stopCapture()
        isRunning = false
    }

    /// 开始把麦克风写进临时文件；返回文件地址
    func beginRecording() -> URL? {
        if let old = recordingURL { try? FileManager.default.removeItem(at: old) }
        let url = FileManager.default.temporaryDirectory.appending(path: "take-\(UUID().uuidString).caf")
        do {
            try processor?.startRecording(to: url)
            recordingURL = url
            return url
        } catch {
            return nil
        }
    }

    func endRecording() {
        processor?.stopRecording()
    }

    private func deliver(_ frames: [PitchFrame]) {
        guard let cb = onFrame else { return }
        for f in frames { cb(f) }
    }
}
