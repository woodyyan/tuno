import SwiftUI
import TunoKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    /// 浅 / 深两套配色，跟随系统。值取自 design/nootie-ui-v2.html 方案 A。
    static func dynamic(light: UInt32, dark: UInt32, alpha: Double = 1) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(rgb: dark, alpha: alpha) : UIColor(rgb: light, alpha: alpha) })
    }
}

private extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat) {
        self.init(red: CGFloat((rgb >> 16) & 0xFF) / 255, green: CGFloat((rgb >> 8) & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: alpha)
    }
}

/// 色板：炭黑 + 暖橙。浅色 = 澄清暖白底 + 橘橙；深色 = 墨黑底 + 提亮的橙。
/// 主操作只看 `brandInk`（浅色深橙、深色亮橙），实心填充只用 `brand`。
enum Palette {
    // 强调
    static let brand = Color.dynamic(light: 0xF28A2E, dark: 0xD99457)
    static let brand2 = Color.dynamic(light: 0xF59A4B, dark: 0xE5A56D)
    static let brandInk = Color.dynamic(light: 0xC25A0A, dark: 0xE5A56D)
    static let onBrand = Color.dynamic(light: 0xFFF8F1, dark: 0x1A120B)
    static let brandSoft = Color.dynamic(light: 0xF28A2E, dark: 0xD99457, alpha: 0.13)
    static let brandTint = brandSoft
    static let brandLine = Color.dynamic(light: 0xF28A2E, dark: 0xD99457, alpha: 0.36)
    static let track = Color.dynamic(light: 0xF0EDE6, dark: 0x222226)
    static let glow = Color(hex: 0xF28A2E)

    // 中性
    static let ink = Color.dynamic(light: 0x1A1D23, dark: 0xF3EFE8)
    static let ink2 = Color.dynamic(light: 0x5A616C, dark: 0xA5A199)
    static let ink3 = Color.dynamic(light: 0x8D939E, dark: 0x8A877F)
    static let line = Color.dynamic(light: 0x1A1D23, dark: 0xFFFFFF, alpha: 0.07)
    static let line2 = Color.dynamic(light: 0xE3DFD5, dark: 0x2C2C31)
    static let chip = Color.dynamic(light: 0xF0EDE6, dark: 0x222226)
    static let fill = Color.dynamic(light: 0xF0EDE6, dark: 0x222226)
    static let bg = Color.dynamic(light: 0xFAF8F3, dark: 0x0E0E10)
    static let lane = Color.dynamic(light: 0xF5F2EC, dark: 0x131315)
    static let card = Color.dynamic(light: 0xFFFFFF, dark: 0x17171A)
    static let blackKey = Color.dynamic(light: 0x2B2B33, dark: 0x0A0A0C)
    /// 今日目标环的偶数段：炭黑（深色模式反成浅纸色）
    static let charColor = Color.dynamic(light: 0x23272E, dark: 0xF1ECE3)

    // 语义
    static let good = Color.dynamic(light: 0x1C8A52, dark: 0x4FC08A)
    static let goodStrong = Color.dynamic(light: 0x1C8A52, dark: 0x4FC08A)
    static let goodSoft = Color.dynamic(light: 0x1C8A52, dark: 0x4FC08A, alpha: 0.12)
    static let goodFill = Color.dynamic(light: 0xA8D5BA, dark: 0x2E6B50)
    static let ok = Color.dynamic(light: 0xA86200, dark: 0xE0AE5A)
    static let okStrong = Color.dynamic(light: 0xC27A00, dark: 0xE0AE5A)
    static let okSoft = Color.dynamic(light: 0xC27A00, dark: 0xE0AE5A, alpha: 0.12)
    static let okFill = Color.dynamic(light: 0xF0CC8C, dark: 0x6B5226)
    static let bad = Color.dynamic(light: 0xC23A28, dark: 0xE87762)
    static let badSoft = Color.dynamic(light: 0xD0432F, dark: 0xE87762, alpha: 0.11)
    static let badFill = Color.dynamic(light: 0xE9A397, dark: 0x6B3A32)

    // 标识色：炭黑叉身 + 暖橙圆点 + 暖米白纸底（取自图标原图，不随深浅色变）
    static let markInk = Color(hex: 0x24272C)
    /// 标识放在页面底色上时用：浅色炭黑、深色反成浅纸色（图标底板/分享卡仍用 markInk）
    static let markAdaptive = Color.dynamic(light: 0x24272C, dark: 0xF1ECE3)
    static let markDot = Color(hex: 0xC78853)
    static var iconPaper: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFAF9F5), Color(hex: 0xEFEDE7), Color(hex: 0xE6E2D7)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static let flame = Color.dynamic(light: 0xD9660A, dark: 0xF0A35A)
    static let flameSoft = Color.dynamic(light: 0xD9660A, dark: 0xF0A35A, alpha: 0.13)

    static func tone(_ t: Tone) -> Color {
        switch t { case .good: good; case .ok: ok; case .bad: bad }
    }
    static func toneStrong(_ t: Tone) -> Color {
        switch t { case .good: goodStrong; case .ok: okStrong; case .bad: badStrong }
    }
    static let badStrong = Color.dynamic(light: 0xD0432F, dark: 0xE87762)
    static func toneSoft(_ t: Tone) -> Color {
        switch t { case .good: goodSoft; case .ok: okSoft; case .bad: badSoft }
    }
    static func toneFill(_ t: Tone) -> Color {
        switch t { case .good: goodFill; case .ok: okFill; case .bad: badFill }
    }
}

enum Layout {
    /// 宽于这个值时切成双栏（iPhone Duo 展开、横屏）
    static let wide: CGFloat = 640
    static let maxContent: CGFloat = 980
    static let maxColumn: CGFloat = 560
}

enum Fmt {
    static func signedCents(_ c: Double) -> String {
        let v = Int(Stats.jsRound(c))
        return v > 0 ? "+\(v)¢" : v < 0 ? "−\(abs(v))¢" : "0¢"
    }

    static func range(_ r: PitchRange) -> String {
        "\(Music.noteName(r.low)) — \(Music.noteName(r.high))"
    }
}

// MARK: 按钮

/// 主按钮：暖橙实心，整屏唯一的「重」操作。
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        PrimaryBody(configuration: configuration)
    }

    private struct PrimaryBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Palette.onBrand)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Palette.brand))
                .shadow(color: Palette.glow.opacity(isEnabled ? 0.32 : 0), radius: 14, y: 8)
                .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.4)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Palette.brandInk)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.brandSoft))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct TextActionStyle: ButtonStyle {
    var color: Color = Palette.brandInk
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: 卡片与布局工具

struct CardBackground: ViewModifier {
    var radius: CGFloat
    func body(content: Content) -> some View {
        content.background(
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(Palette.card)
                .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).stroke(Palette.line, lineWidth: 1))
                .shadow(color: Color(hex: 0x1A1D23, opacity: 0.05), radius: 12, y: 5)
        )
    }
}

extension View {
    func card(_ radius: CGFloat = 20) -> some View { modifier(CardBackground(radius: radius)) }

    func inset(_ radius: CGFloat = 14) -> some View {
        background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Palette.bg))
    }

    /// 读取可用宽度，用于 iPhone Duo 折叠 / 展开、横竖屏时切换单栏 / 双栏
    func readWidth(_ width: Binding<CGFloat>) -> some View {
        onGeometryChange(for: CGFloat.self) { proxy in
            proxy.size.width
        } action: { w in
            width.wrappedValue = w
        }
    }
}