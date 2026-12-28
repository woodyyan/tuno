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
}

/// 色板沿用网页版 index.css：共振紫 #4F46E5 + 语义三档（很准 / 有点飘 / 跑调）。
enum Palette {
    static let brand = Color(hex: 0x4F46E5)
    static let brand2 = Color(hex: 0x6D5CEA)
    static let brandSoft = Color(hex: 0xEEECFE)
    static let brandLine = Color(hex: 0xDCD8FB)
    static let brandTint = Color(hex: 0xF7F6FF)
    static let track = Color(hex: 0xE6E4FB)
    static let accent = Color(hex: 0x0E7C70)
    static let accentSoft = Color(hex: 0xE6F7F5)

    static let ink = Color(hex: 0x16161C)
    static let ink2 = Color(hex: 0x5D5D6B)
    static let ink3 = Color(hex: 0x8A8A99)
    static let line = Color(hex: 0xE9EAF2)
    static let line2 = Color(hex: 0xD9DAE8)
    static let chip = Color(hex: 0xE8E8EF)
    static let bg = Color(hex: 0xF5F6FA)
    static let card = Color.white

    static let good = Color(hex: 0x0F7A3D)
    static let goodStrong = Color(hex: 0x1FA25A)
    static let goodSoft = Color(hex: 0xE7F5EC)
    static let goodFill = Color(hex: 0xA8DCBC)
    static let ok = Color(hex: 0xA35F00)
    static let okStrong = Color(hex: 0xE0A030)
    static let okSoft = Color(hex: 0xFDF2E0)
    static let okFill = Color(hex: 0xF3C77E)
    static let bad = Color(hex: 0xC62B21)
    static let badSoft = Color(hex: 0xFDECEB)
    static let badFill = Color(hex: 0xF0A49D)
    // 标识色：炭黑叉身 + 暖橙圆点 + 暖米白纸底（取自图标原图）
    static let markInk = Color(hex: 0x24272C)
    static let markDot = Color(hex: 0xC78853)
    static var iconPaper: LinearGradient {
        LinearGradient(colors: [Color(hex: 0xFAF9F5), Color(hex: 0xEFEDE7), Color(hex: 0xE6E2D7)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static let flame = Color(hex: 0xE5600A)
    static let flameSoft = Color(hex: 0xFFF1E6)

    static func tone(_ t: Tone) -> Color {
        switch t { case .good: good; case .ok: ok; case .bad: bad }
    }
    static func toneStrong(_ t: Tone) -> Color {
        switch t { case .good: goodStrong; case .ok: okStrong; case .bad: bad }
    }
    static func toneSoft(_ t: Tone) -> Color {
        switch t { case .good: goodSoft; case .ok: okSoft; case .bad: badSoft }
    }
    static func toneFill(_ t: Tone) -> Color {
        switch t { case .good: goodFill; case .ok: okFill; case .bad: badFill }
    }
}

extension ShapeStyle where Self == LinearGradient {
    static var brandGradient: LinearGradient {
        LinearGradient(colors: [Palette.brand2, Palette.brand], startPoint: .topLeading, endPoint: .bottomTrailing)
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

struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        PrimaryBody(configuration: configuration)
    }

    private struct PrimaryBody: View {
        let configuration: ButtonStyleConfiguration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.brandGradient))
                .shadow(color: Palette.brand.opacity(isEnabled ? 0.3 : 0), radius: 10, y: 6)
                .opacity(isEnabled ? (configuration.isPressed ? 0.88 : 1) : 0.5)
                .scaleEffect(configuration.isPressed ? 0.985 : 1)
                .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
        }
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: ButtonStyleConfiguration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Palette.brand)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.brandSoft))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct TextActionStyle: ButtonStyle {
    var color: Color = Palette.brand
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
                .shadow(color: Color(hex: 0x161628, opacity: 0.05), radius: 10, y: 4)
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
