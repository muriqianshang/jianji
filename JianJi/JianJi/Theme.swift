import Foundation
import SwiftUI
import UIKit

/// App 的视觉主题：颜色、圆角、间距与常用修饰符。
enum Theme {
    // 品牌主色：沉稳的青绿色（深色模式下自动提亮，保证对比度）
    static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return UIColor(red: 0.29, green: 0.75, blue: 0.66, alpha: 1)
        }
        return UIColor(red: 0.09, green: 0.45, blue: 0.40, alpha: 1)
    })
    static let accentLight = Color(red: 0.18, green: 0.62, blue: 0.55)
    static let accentDark = Color(red: 0.04, green: 0.28, blue: 0.26)

    // 收支语义色
    static let expense = Color(red: 0.93, green: 0.38, blue: 0.32)
    static let income = Color(red: 0.13, green: 0.60, blue: 0.42)

    // 系统语义背景色
    static let pageBackground = Color(uiColor: .systemGroupedBackground)
    static let cardBackground = Color(uiColor: .secondarySystemGroupedBackground)
    static let fill = Color(uiColor: .tertiarySystemFill)
    static let primaryText = Color(uiColor: .label)
    static let secondaryText = Color(uiColor: .secondaryLabel)
    static let tertiaryText = Color(uiColor: .tertiaryLabel)
    static let separator = Color(uiColor: .separator)

    // 首页汇总卡渐变
    static let gradient = LinearGradient(
        colors: [
            Color(red: 0.07, green: 0.48, blue: 0.42),
            Color(red: 0.04, green: 0.30, blue: 0.29)
        ],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let corner: CGFloat = 18
    static let cardPadding: CGFloat = 16
}

/// 轻触反馈。
enum Haptic {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func warning() {
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }
}

/// 外观模式：跟随系统 / 浅色 / 深色。
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system:
            return "跟随系统"
        case .light:
            return "浅色"
        case .dark:
            return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system:
            return nil
        case .light:
            return .light
        case .dark:
            return .dark
        }
    }
}

/// 十六进制颜色支持，如 "#3FA796"。
extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var value: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&value)

        let r: UInt64
        let g: UInt64
        let b: UInt64

        switch cleaned.count {
        case 3:
            r = (value >> 8) * 17
            g = ((value >> 4) & 0xF) * 17
            b = (value & 0xF) * 17
        case 6:
            r = value >> 16
            g = (value >> 8) & 0xFF
            b = value & 0xFF
        default:
            r = 0
            g = 0
            b = 0
        }

        self.init(
            .sRGB,
            red: Double(r) / 255.0,
            green: Double(g) / 255.0,
            blue: Double(b) / 255.0,
            opacity: 1.0
        )
    }
}

/// 通用卡片背景。
struct CardModifier: ViewModifier {
    var padding: CGFloat = Theme.cardPadding
    var corner: CGFloat = Theme.corner

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                Theme.cardBackground,
                in: RoundedRectangle(cornerRadius: corner, style: .continuous)
            )
    }
}

extension View {
    func card(padding: CGFloat = Theme.cardPadding, corner: CGFloat = Theme.corner) -> some View {
        modifier(CardModifier(padding: padding, corner: corner))
    }
}
