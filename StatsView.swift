import Foundation
import SwiftUI

/// 收支类型。
enum EntryType: String, Codable, CaseIterable, Identifiable {
    case expense
    case income

    var id: String { rawValue }

    var title: String {
        switch self {
        case .expense:
            return "支出"
        case .income:
            return "收入"
        }
    }

    var color: Color {
        switch self {
        case .expense:
            return Theme.expense
        case .income:
            return Theme.income
        }
    }

    var sign: String {
        switch self {
        case .expense:
            return "-"
        case .income:
            return "+"
        }
    }
}

/// 分类。
struct Category: Identifiable, Codable, Hashable {
    var id: UUID
    var name: String
    var icon: String
    var colorHex: String
    var type: EntryType
    var isPreset: Bool

    init(id: UUID = UUID(), name: String, icon: String, colorHex: String, type: EntryType, isPreset: Bool = false) {
        self.id = id
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.type = type
        self.isPreset = isPreset
    }

    var color: Color {
        Color(hex: colorHex)
    }
}

/// 一条账目记录。
struct LedgerEntry: Identifiable, Codable, Hashable {
    var id: UUID
    var type: EntryType
    var amount: Double
    var categoryID: UUID
    var categoryName: String
    var categoryIcon: String
    var categoryHex: String
    var note: String
    var date: Date
    var createdAt: Date

    init(id: UUID = UUID(), type: EntryType, amount: Double, category: Category, note: String = "", date: Date = Date(), createdAt: Date = Date()) {
        self.id = id
        self.type = type
        self.amount = amount
        self.categoryID = category.id
        self.categoryName = category.name
        self.categoryIcon = category.icon
        self.categoryHex = category.colorHex
        self.note = note
        self.date = date
        self.createdAt = createdAt
    }

    var categoryColor: Color {
        Color(hex: categoryHex)
    }

    var signedAmount: Double {
        type == .income ? amount : -amount
    }
}

/// 按日分组的账目。
struct DayGroup: Identifiable, Hashable {
    let day: Date
    let entries: [LedgerEntry]
    var id: Date { day }
}

/// 分类统计项。
struct CategoryStat: Identifiable, Hashable {
    let category: Category
    let total: Double
    let count: Int
    var id: UUID { category.id }
}

/// 金额格式化工具。
enum Money {
    private static let formatter: NumberFormatter = {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.minimumFractionDigits = 2
        f.maximumFractionDigits = 2
        f.groupingSeparator = ","
        f.usesGroupingSeparator = true
        return f
    }()

    /// 1234.5 -> "1,234.50"
    static func plain(_ value: Double) -> String {
        formatter.string(from: NSNumber(value: value)) ?? String(format: "%.2f", value)
    }

    /// 带符号：支出 "-1,234.50"，收入 "+1,234.50"
    static func signed(_ value: Double, type: EntryType) -> String {
        "\(type.sign)\(plain(value))"
    }

    /// 首页汇总：-1,234.50 / +1,234.50 / 0.00
    static func balance(_ value: Double) -> String {
        if value > 0.0001 {
            return "+\(plain(value))"
        } else if value < -0.0001 {
            return "-\(plain(abs(value)))"
        }
        return "0.00"
    }

    /// 金额输入格式：最多两位小数，无多余前导零。
    static func inputAmount(from raw: String) -> Double {
        let cleaned = raw.replacingOccurrences(of: ",", with: "")
        return Double(cleaned) ?? 0
    }
}

/// 日期工具。
enum DateHelper {
    private static let calendar: Calendar = {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = Locale(identifier: "zh_CN")
        cal.firstWeekday = 2
        return cal
    }()

    static var cal: Calendar { calendar }

    static func startOfDay(_ date: Date) -> Date {
        calendar.startOfDay(for: date)
    }

    static func startOfMonth(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: comps) ?? date
    }

    static func startOfYear(_ date: Date) -> Date {
        let comps = calendar.dateComponents([.year], from: date)
        return calendar.date(from: comps) ?? date
    }

    static func addMonths(_ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: .month, value: value, to: date) ?? date
    }

    static func isSameDay(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, inSameDayAs: rhs)
    }

    static func isSameMonth(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, equalTo: rhs, toGranularity: .month)
    }

    static func isSameYear(_ lhs: Date, _ rhs: Date) -> Bool {
        calendar.isDate(lhs, equalTo: rhs, toGranularity: .year)
    }

    private static let dayKeyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    private static let monthTitleFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月"
        return f
    }()

    private static let dayTitleFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "M月d日 EEEE"
        return f
    }()

    private static let shortDayFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy年M月d日"
        return f
    }()

    private static let csvFormatter: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f
    }()

    static func dayKey(_ date: Date) -> String {
        dayKeyFormatter.string(from: date)
    }

    static func monthTitle(_ date: Date) -> String {
        monthTitleFormatter.string(from: date)
    }

    static func dayTitle(_ date: Date) -> String {
        "\(dayTitleFormatter.string(from: date))"
    }

    static func shortDay(_ date: Date) -> String {
        shortDayFormatter.string(from: date)
    }

    static func csvString(_ date: Date) -> String {
        csvFormatter.string(from: date)
    }

    static func dayNumber(_ date: Date) -> String {
        "\(calendar.component(.day, from: date))"
    }

    static func weekdayShort(_ date: Date) -> String {
        let names = ["日", "一", "二", "三", "四", "五", "六"]
        let index = calendar.component(.weekday, from: date) - 1
        return "周" + names[max(0, min(6, index))]
    }

    static func daysInMonth(_ date: Date) -> Int {
        calendar.range(of: .day, in: .month, for: date)?.count ?? 30
    }
}

/// 金额格式化为两位小数字符串（用于 CSV 与输入回填）。
extension Double {
    var moneyString: String {
        String(format: "%.2f", self)
    }
}
