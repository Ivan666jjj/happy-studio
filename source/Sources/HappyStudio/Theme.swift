import SwiftUI
import AppKit

extension Color {
    init(hex: String, opacity: Double = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red, green, blue, alpha: Double
        switch cleaned.count {
        case 6:
            red = Double((value >> 16) & 0xFF) / 255.0
            green = Double((value >> 8) & 0xFF) / 255.0
            blue = Double(value & 0xFF) / 255.0
            alpha = opacity
        case 8:
            red = Double((value >> 24) & 0xFF) / 255.0
            green = Double((value >> 16) & 0xFF) / 255.0
            blue = Double((value >> 8) & 0xFF) / 255.0
            alpha = Double(value & 0xFF) / 255.0 * opacity
        default:
            red = 0; green = 0; blue = 0; alpha = opacity
        }
        self.init(.sRGB, red: red, green: green, blue: blue, opacity: alpha)
    }

    /// Appearance-aware color: resolves light/dark hex at draw time.
    static func adaptive(light: String, dark: String, opacity: Double = 1.0) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: CGFloat(opacity))
        })
    }
}

extension NSColor {
    convenience init(hex: String, alpha: CGFloat = 1.0) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)
        let red: CGFloat
        let green: CGFloat
        let blue: CGFloat
        switch cleaned.count {
        case 6:
            red = CGFloat((value >> 16) & 0xFF) / 255.0
            green = CGFloat((value >> 8) & 0xFF) / 255.0
            blue = CGFloat(value & 0xFF) / 255.0
        case 8:
            red = CGFloat((value >> 24) & 0xFF) / 255.0
            green = CGFloat((value >> 16) & 0xFF) / 255.0
            blue = CGFloat((value >> 8) & 0xFF) / 255.0
        default:
            red = 0; green = 0; blue = 0
        }
        let a = cleaned.count == 8 ? CGFloat(value & 0xFF) / 255.0 * alpha : alpha
        self.init(srgbRed: red, green: green, blue: blue, alpha: a)
    }
}

enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var icon: String {
        switch self {
        case .system: return "circle.lefthalf.filled"
        case .light: return "sun.max"
        case .dark: return "moon"
        }
    }
}

/// Qwen / 阿里官网风格：白底（深色为墨黑）、浅灰卡片、黑色胶囊按钮、Qwen 蓝紫点缀、极简无衬线。
/// 所有颜色均按浅色/深色两套自适应，支持跟随系统或手动切换。
enum Theme {
    // surfaces
    static let bg = Color.adaptive(light: "F6F7F9", dark: "0E1013")
    static let bgDeep = Color.adaptive(light: "FFFFFF", dark: "14161A")
    static let card = Color.adaptive(light: "FFFFFF", dark: "1A1D22")
    static let card2 = Color.adaptive(light: "F6F7F9", dark: "22262D")
    static let input = Color.adaptive(light: "F4F5F7", dark: "23272E")
    static let cream = card
    // text
    static let ink = Color.adaptive(light: "0F1115", dark: "F2F4F7")
    static let ink2 = Color.adaptive(light: "3A4048", dark: "C3C9D2")
    static let muted = Color.adaptive(light: "7C8490", dark: "8F97A3")
    static let faint = Color.adaptive(light: "A9AFB8", dark: "6B7380")
    // lines
    static let line = Color.adaptive(light: "ECEBEF", dark: "2A2E36")
    static let lineStrong = Color.adaptive(light: "DDE0E6", dark: "3A3F49")
    // accents
    static let clay = Color.adaptive(light: "3B6BFF", dark: "6E8BFF")
    static let clayDeep = Color.adaptive(light: "2854E8", dark: "8FA6FF")
    static let claySoft = Color.adaptive(light: "EAF0FF", dark: "1F2A4D")
    static let sage = Color.adaptive(light: "0E9F6E", dark: "34C79A")
    static let sageSoft = Color.adaptive(light: "E8F7F1", dark: "16332B")
    static let gold = Color.adaptive(light: "B7791F", dark: "E0B15A")
    static let goldSoft = Color.adaptive(light: "FFF7E6", dark: "3A2F18")
    static let danger = Color.adaptive(light: "D64545", dark: "FF7A7A")
    static let dangerSoft = Color.adaptive(light: "FDEDED", dark: "3A2020")
    static let success = Color.adaptive(light: "0E9F6E", dark: "34C79A")
    static let navy = ink
    static let teal = sage
    static let tealSoft = sageSoft
    static let brownShadow = Color(hex: "000000")
    // Qwen brand blues
    static let qwenBlue = Color(hex: "4F6BFF")
    static let qwenBlueLight = Color(hex: "8FA8FF")
    static let qwenLavender = Color.adaptive(light: "EEF1FF", dark: "232A4A")
    // inverse surface (primary button / toast)
    static let inverseSurface = Color.adaptive(light: "0F1115", dark: "F2F4F7")
    static let inverseSurfacePressed = Color.adaptive(light: "2B2F36", dark: "D8DCE4")
    static let inverseText = Color.adaptive(light: "FFFFFF", dark: "0F1115")
    static let segmentSelected = Color.adaptive(light: "FFFFFF", dark: "333842")

    static func displayBold(_ size: CGFloat) -> Font { .system(size: size, weight: .bold) }
    static func displayRegular(_ size: CGFloat) -> Font { .system(size: size, weight: .regular) }
    static func ui(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .monospaced) }
}

// MARK: - Brand mark (Qwen-like blue spark)

struct QwenMark: View {
    var size: CGFloat = 22

    var body: some View {
        ZStack {
            ForEach(0..<4, id: \.self) { i in
                Capsule(style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.qwenBlue, Theme.qwenBlueLight],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: size * (i % 2 == 0 ? 0.24 : 0.18), height: size * (i % 2 == 0 ? 0.96 : 0.62))
                    .rotationEffect(.degrees(Double(i) * 45))
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Card & buttons

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16
    var fill: Color = Theme.card

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(fill)
                    .shadow(color: Theme.brownShadow.opacity(0.035), radius: 14, x: 0, y: 5)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(Theme.line, lineWidth: 1)
            )
    }
}

extension View {
    func studioCard(padding: CGFloat = 16, fill: Color = Theme.card) -> some View {
        modifier(CardBackground(padding: padding, fill: fill))
    }
}

/// 黑色胶囊主按钮（浅色为黑底白字，深色为白底黑字，对应 Qwen 官网）。
struct PrimaryButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(compact ? 12 : 13, .semibold))
            .foregroundColor(Theme.inverseText)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 7 : 9)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? Theme.inverseSurfacePressed : Theme.inverseSurface)
            )
            .opacity(isEnabled ? 1 : 0.35)
    }
}

/// 白/浅灰描边胶囊按钮。
struct SecondaryButtonStyle: ButtonStyle {
    var compact: Bool = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(compact ? 12 : 13, .semibold))
            .foregroundColor(Theme.ink)
            .padding(.horizontal, compact ? 14 : 18)
            .padding(.vertical, compact ? 7 : 9)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? Theme.input : Theme.card)
            )
            .overlay(
                Capsule(style: .continuous)
                    .stroke(Theme.lineStrong, lineWidth: 1)
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}

struct GhostButtonStyle: ButtonStyle {
    var compact: Bool = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.ui(compact ? 11.5 : 12.5, .medium))
            .foregroundColor(Theme.clayDeep)
            .padding(.horizontal, compact ? 10 : 13)
            .padding(.vertical, compact ? 5 : 7)
            .background(
                Capsule(style: .continuous)
                    .fill(configuration.isPressed ? Theme.claySoft : Color.clear)
            )
            .opacity(isEnabled ? 1 : 0.4)
    }
}

extension Button {
    func primaryButton(compact: Bool = false) -> some View { buttonStyle(PrimaryButtonStyle(compact: compact)) }
    func secondaryButton(compact: Bool = false) -> some View { buttonStyle(SecondaryButtonStyle(compact: compact)) }
    func ghostButton(compact: Bool = true) -> some View { buttonStyle(GhostButtonStyle(compact: compact)) }
}

// MARK: - Small components

struct StatusChip: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(Theme.ui(10.5, .semibold))
            .foregroundColor(color)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule(style: .continuous).fill(color.opacity(0.12)))
    }
}

func statusColor(_ status: String) -> Color {
    switch status {
    case "succeeded": return Theme.success
    case "failed": return Theme.danger
    case "running": return Theme.clay
    default: return Theme.muted
    }
}

func statusLabel(_ status: String) -> String {
    switch status {
    case "succeeded": return "已完成"
    case "failed": return "失败"
    case "running": return "生成中…"
    default: return "未开始"
    }
}

struct SectionHeader: View {
    let title: String
    var subtitle: String = ""
    var trailing: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(Theme.displayBold(18)).foregroundColor(Theme.ink)
                if !subtitle.isEmpty {
                    Text(subtitle).font(Theme.ui(11.5)).foregroundColor(Theme.muted)
                }
            }
            Spacer()
            if !trailing.isEmpty {
                Text(trailing)
                    .font(Theme.mono(10))
                    .foregroundColor(Theme.muted)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Theme.card2))
            }
        }
    }
}

struct FieldLabel: View {
    let text: String
    var body: some View {
        Text(text).font(Theme.ui(11.5, .semibold)).foregroundColor(Theme.ink2)
    }
}

struct BusyBanner: View {
    let text: String
    var body: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).font(Theme.ui(12, .medium)).foregroundColor(Theme.clayDeep)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.claySoft))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.clay.opacity(0.18), lineWidth: 1))
    }
}

struct InfoNote: View {
    let text: String
    var color: Color = Theme.muted
    var body: some View {
        Text(text)
            .font(Theme.ui(11))
            .foregroundColor(color)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct EmptyStateCard: View {
    let title: String
    let message: String
    let buttonTitle: String
    let action: () -> Void

    var body: some View {
        VStack(spacing: 12) {
            QwenMark(size: 26)
            Text(title).font(Theme.displayBold(19)).foregroundColor(Theme.ink)
            Text(message)
                .font(Theme.ui(12.5))
                .foregroundColor(Theme.muted)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .frame(maxWidth: 460)
            Button(buttonTitle, action: action).primaryButton()
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 34)
        .studioCard(padding: 22)
    }
}

struct FileActions: View {
    let path: String?
    var openTitle: String = "播放"

    var body: some View {
        if let path, FileManager.default.fileExists(atPath: path) {
            let url = URL(fileURLWithPath: path)
            HStack(spacing: 6) {
                Button(openTitle) { NSWorkspace.shared.open(url) }.ghostButton()
                Button("在访达中显示") { NSWorkspace.shared.activateFileViewerSelecting([url]) }.ghostButton()
                Text(url.lastPathComponent).font(Theme.mono(10)).foregroundColor(Theme.muted)
            }
        }
    }
}

struct StudioTextEditor: View {
    let placeholder: String
    @Binding var text: String
    var minHeight: CGFloat = 70

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text(placeholder)
                    .font(Theme.ui(12.5))
                    .foregroundColor(Theme.faint)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
            }
            TextEditor(text: $text)
                .font(Theme.ui(12.5))
                .foregroundColor(Theme.ink)
                .scrollContentBackground(.hidden)
                .background(Color.clear)
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
                .frame(minHeight: minHeight)
        }
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.input))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}

struct StudioTextField: View {
    let placeholder: String
    @Binding var text: String
    var secure: Bool = false

    var body: some View {
        Group {
            if secure {
                SecureField(placeholder, text: $text)
            } else {
                TextField(placeholder, text: $text)
            }
        }
        .textFieldStyle(.plain)
        .font(Theme.ui(12.5))
        .foregroundColor(Theme.ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Theme.input))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Theme.line, lineWidth: 1))
    }
}
