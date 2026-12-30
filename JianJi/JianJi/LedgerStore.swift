import Foundation
import SwiftUI

/// 本地账本：负责数据持久化、增删改查与统计计算。
/// 所有数据仅保存在设备本机（Application Support/JianJi/ledger.json），不联网、不上传。
/// 所有界面操作都在主线程进行，因此类本身不额外标注 actor 隔离。
final class LedgerStore: ObservableObject {
    @Published var entries: [LedgerEntry] = []
    @Published var categories: [Category] = []
    @Published var appearance: AppearanceMode = .system {
        didSet {
            UserDefaults.standard.set(appearance.rawValue, forKey: Keys.appearance)
        }
    }
    @Published var showSampleBanner: Bool = false

    private enum Keys {
        static let appearance = "jianji.appearance"
        static let sampleBannerDismissed = "jianji.sampleBannerDismissed"
    }

    private let fileURL: URL
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    // MARK: - 初始化

    init() {
        let fm = FileManager.default
        let base = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fm.temporaryDirectory
        let folder = base.appendingPathComponent("JianJi", isDirectory: true)
        try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
        self.fileURL = folder.appendingPathComponent("ledger.json")

        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        self.encoder = enc

        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        self.decoder = dec

        if let raw = UserDefaults.standard.string(forKey: Keys.appearance),
           let mode = AppearanceMode(rawValue: raw) {
            self.appearance = mode
        }

        load()
    }

    // MARK: - 持久化

    private struct Snapshot: Codable {
        var entries: [LedgerEntry]
        var categories: [Category]
    }

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let snapshot = try? decoder.decode(Snapshot.self, from: data) {
            self.entries = snapshot.entries
            self.categories = snapshot.categories
            if categories.isEmpty {
                categories = Self.presetCategories
                save()
            }
            showSampleBanner = !UserDefaults.standard.bool(forKey: Keys.sampleBannerDismissed)
                && entries.contains { $0.note == Self.sampleNote }
        } else {
            // 首次启动：写入预设分类，并放入少量示例数据，方便直接体验。
            self.categories = Self.presetCategories
            self.entries = Self.sampleEntries(categories: self.categories)
            save()
            showSampleBanner = true
        }
    }

    func save() {
        let snapshot = Snapshot(entries: entries, categories: categories)
        do {
            let data = try encoder.encode(snapshot)
            try data.write(to: fileURL, options: [.atomic])
        } catch {
            // 写入失败时不打断用户操作；下次变更会再次尝试保存。
            print("保存失败: \(error.localizedDescription)")
        }
    }

    func dismissSampleBanner() {
        showSampleBanner = false
        UserDefaults.standard.set(true, forKey: Keys.sampleBannerDismissed)
    }

    // MARK: - 预设分类

    static let presetCategories: [Category] = [
        // 支出
        Category(name: "餐饮", icon: "fork.knife", colorHex: "#F2994A", type: .expense, isPreset: true),
        Category(name: "交通", icon: "car.fill", colorHex: "#4A90E2", type: .expense, isPreset: true),
        Category(name: "购物", icon: "bag.fill", colorHex: "#E86A92", type: .expense, isPreset: true),
        Category(name: "日用", icon: "basket.fill", colorHex: "#82B366", type: .expense, isPreset: true),
        Category(name: "娱乐", icon: "gamecontroller.fill", colorHex: "#9B6BD6", type: .expense, isPreset: true),
        Category(name: "居住", icon: "house.fill", colorHex: "#5AA9A3", type: .expense, isPreset: true),
        Category(name: "医疗", icon: "cross.case.fill", colorHex: "#E05C5C", type: .expense, isPreset: true),
        Category(name: "学习", icon: "book.fill", colorHex: "#B08968", type: .expense, isPreset: true),
        Category(name: "人情", icon: "gift.fill", colorHex: "#D08C3C", type: .expense, isPreset: true),
        Category(name: "其他", icon: "ellipsis.circle.fill", colorHex: "#8E9AA3", type: .expense, isPreset: true),
        // 收入
        Category(name: "工资", icon: "banknote.fill", colorHex: "#2F9E6E", type: .income, isPreset: true),
        Category(name: "奖金", icon: "giftcard.fill", colorHex: "#3FA796", type: .income, isPreset: true),
        Category(name: "理财", icon: "chart.line.uptrend.xyaxis", colorHex: "#4C8DD9", type: .income, isPreset: true),
        Category(name: "红包", icon: "envelope.fill", colorHex: "#E06464", type: .income, isPreset: true),
        Category(name: "兼职", icon: "briefcase.fill", colorHex: "#8A7CC4", type: .income, isPreset: true),
        Category(name: "其他", icon: "ellipsis.circle.fill", colorHex: "#8E9AA3", type: .income, isPreset: true)
    ]

    // MARK: - 示例数据

    static let sampleNote = "示例"

    private static func sampleEntries(categories: [Category]) -> [LedgerEntry] {
        func cat(_ type: EntryType, _ name: String) -> Category {
            categories.first { $0.type == type && $0.name == name }
                ?? categories.first { $0.type == type }
                ?? Category(name: name, icon: "ellipsis.circle.fill", colorHex: "#8E9AA3", type: type, isPreset: true)
        }

        let calendar = DateHelper.cal
        let now = Date()
        let monthStart = DateHelper.startOfMonth(now)
        let today = DateHelper.startOfDay(now)

        func day(_ offset: Int, hour: Int = 12) -> Date {
            let base = calendar.date(byAdding: .day, value: offset, to: today) ?? today
            // 若跨月，则回退到本月内，保证示例数据落在当前月。
            if base < monthStart {
                return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: monthStart) ?? monthStart
            }
            return calendar.date(bySettingHour: hour, minute: 0, second: 0, of: base) ?? base
        }

        let dayOfMonth = calendar.component(.day, from: now)
        let d1 = day(-min(2, dayOfMonth - 1))
        let d2 = day(-min(3, dayOfMonth - 1))
        let d3 = day(-min(5, dayOfMonth - 1))
        let d4 = day(-min(6, dayOfMonth - 1))
        let d5 = day(-min(8, dayOfMonth - 1))

        return [
            LedgerEntry(type: .expense, amount: 32.5, category: cat(.expense, "餐饮"), note: sampleNote, date: d1, createdAt: d1),
            LedgerEntry(type: .expense, amount: 6.0, category: cat(.expense, "交通"), note: sampleNote, date: d1.addingTimeInterval(3600), createdAt: d1),
            LedgerEntry(type: .expense, amount: 128.0, category: cat(.expense, "购物"), note: sampleNote, date: d2, createdAt: d2),
            LedgerEntry(type: .expense, amount: 25.0, category: cat(.expense, "餐饮"), note: sampleNote, date: d3, createdAt: d3),
            LedgerEntry(type: .expense, amount: 89.0, category: cat(.expense, "娱乐"), note: sampleNote, date: d4, createdAt: d4),
            LedgerEntry(type: .expense, amount: 15.0, category: cat(.expense, "餐饮"), note: sampleNote, date: d5, createdAt: d5),
            LedgerEntry(type: .income, amount: 9500.0, category: cat(.income, "工资"), note: sampleNote, date: day(-min(1, dayOfMonth - 1)), createdAt: d1),
            LedgerEntry(type: .income, amount: 200.0, category: cat(.income, "红包"), note: sampleNote, date: d5, createdAt: d5)
        ]
    }

    // MARK: - 分类

    func categories(for type: EntryType) -> [Category] {
        categories.filter { $0.type == type }
    }

    /// 新增分类；名称与类型重复时返回 nil。
    func addCategory(name: String, icon: String, colorHex: String, type: EntryType) -> Category? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard !categories.contains(where: { $0.type == type && $0.name == trimmed }) else { return nil }
        let category = Category(name: trimmed, icon: icon, colorHex: colorHex, type: type, isPreset: false)
        categories.append(category)
        save()
        return category
    }

    /// 更新分类，并同步已记录账目的分类快照（名称/图标/颜色）。
    func updateCategory(_ category: Category) {
        guard let index = categories.firstIndex(where: { $0.id == category.id }) else { return }
        let trimmed = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var updated = category
        updated.name = trimmed
        categories[index] = updated
        for i in entries.indices where entries[i].categoryID == updated.id {
            entries[i].categoryName = updated.name
            entries[i].categoryIcon = updated.icon
            entries[i].categoryHex = updated.colorHex
        }
        save()
    }

    /// 某分类下已使用的账目数量。
    func usageCount(of category: Category) -> Int {
        entries.filter { $0.categoryID == category.id }.count
    }

    /// 删除分类；正在被账目使用时拒绝删除并返回 false。
    @discardableResult
    func deleteCategory(_ category: Category) -> Bool {
        guard usageCount(of: category) == 0 else { return false }
        categories.removeAll { $0.id == category.id }
        save()
        return true
    }

    // MARK: - 账目

    func addEntry(type: EntryType, amount: Double, category: Category, note: String, date: Date) {
        let entry = LedgerEntry(type: type, amount: amount, category: category, note: note.trimmingCharacters(in: .whitespacesAndNewlines), date: date, createdAt: Date())
        entries.append(entry)
        if entry.note == Self.sampleNote { showSampleBanner = true }
        save()
    }

    func updateEntry(_ entry: LedgerEntry) {
        guard let index = entries.firstIndex(where: { $0.id == entry.id }) else { return }
        entries[index] = entry
        save()
    }

    func deleteEntry(_ entry: LedgerEntry) {
        entries.removeAll { $0.id == entry.id }
        save()
    }

    func deleteEntries(at offsets: IndexSet, in dayEntries: [LedgerEntry]) {
        let ids = Set(offsets.map { dayEntries[$0].id })
        entries.removeAll { ids.contains($0.id) }
        save()
    }

    /// 清空所有账目与自定义分类，恢复默认分类。
    func clearAllData() {
        entries = []
        categories = Self.presetCategories
        showSampleBanner = false
        save()
    }

    /// 仅移除示例数据（保留用户自己记的账）。
    func removeSampleEntries() {
        entries.removeAll { $0.note == Self.sampleNote }
        showSampleBanner = false
        UserDefaults.standard.set(true, forKey: Keys.sampleBannerDismissed)
        save()
    }

    // MARK: - 查询与统计

    /// 指定月份内的账目，按日期倒序、同日按创建时间倒序。
    func entries(inMonthOf date: Date) -> [LedgerEntry] {
        entries
            .filter { DateHelper.isSameMonth($0.date, date) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                return lhs.createdAt > rhs.createdAt
            }
    }

    func entries(onDayOf date: Date) -> [LedgerEntry] {
        entries
            .filter { DateHelper.isSameDay($0.date, date) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                return lhs.createdAt > rhs.createdAt
            }
    }

    private func totals(_ list: [LedgerEntry]) -> (expense: Double, income: Double) {
        var exp = 0.0
        var inc = 0.0
        for e in list {
            if e.type == .expense { exp += e.amount } else { inc += e.amount }
        }
        return (exp, inc)
    }

    func monthTotals(for date: Date) -> (expense: Double, income: Double, balance: Double) {
        let t = totals(entries(inMonthOf: date))
        return (t.expense, t.income, t.income - t.expense)
    }

    func dayTotals(for date: Date) -> (expense: Double, income: Double, balance: Double) {
        let t = totals(entries(onDayOf: date))
        return (t.expense, t.income, t.income - t.expense)
    }

    /// 按日分组（日期倒序）。
    func groupedByDay(_ list: [LedgerEntry]) -> [DayGroup] {
        let groups = Dictionary(grouping: list) { DateHelper.startOfDay($0.date) }
        return groups.keys.sorted(by: >).map { key in
            let items = (groups[key] ?? []).sorted { $0.createdAt > $1.createdAt }
            return DayGroup(day: key, entries: items)
        }
    }

    /// 指定年份内的账目，按日期倒序。
    func entries(inYearOf date: Date) -> [LedgerEntry] {
        entries
            .filter { DateHelper.isSameYear($0.date, date) }
            .sorted { lhs, rhs in
                if lhs.date != rhs.date { return lhs.date > rhs.date }
                return lhs.createdAt > rhs.createdAt
            }
    }

    func yearTotals(for date: Date) -> (expense: Double, income: Double, balance: Double) {
        let t = totals(entries(inYearOf: date))
        return (t.expense, t.income, t.income - t.expense)
    }

    /// 指定月份内某类型的分类汇总，按金额降序。
    func categoryBreakdown(for date: Date, type: EntryType) -> [CategoryStat] {
        breakdown(for: entries(inMonthOf: date), type: type)
    }

    /// 指定年份内某类型的分类汇总，按金额降序。
    func categoryBreakdown(inYearOf date: Date, type: EntryType) -> [CategoryStat] {
        breakdown(for: entries(inYearOf: date), type: type)
    }

    private func breakdown(for source: [LedgerEntry], type: EntryType) -> [CategoryStat] {
        let list = source.filter { $0.type == type }
        guard !list.isEmpty else { return [] }

        var totalsByID: [UUID: Double] = [:]
        var countsByID: [UUID: Int] = [:]
        var namesByID: [UUID: String] = [:]
        var iconsByID: [UUID: String] = [:]
        var hexByID: [UUID: String] = [:]

        for e in list {
            totalsByID[e.categoryID, default: 0] += e.amount
            countsByID[e.categoryID, default: 0] += 1
            namesByID[e.categoryID] = e.categoryName
            iconsByID[e.categoryID] = e.categoryIcon
            hexByID[e.categoryID] = e.categoryHex
        }

        return totalsByID.keys.map { id in
            let cat = categories.first { $0.id == id }
                ?? Category(
                    id: id,
                    name: namesByID[id] ?? "其他",
                    icon: iconsByID[id] ?? "ellipsis.circle.fill",
                    colorHex: hexByID[id] ?? "#8E9AA3",
                    type: type,
                    isPreset: false
                )
            return CategoryStat(category: cat, total: totalsByID[id] ?? 0, count: countsByID[id] ?? 0)
        }
        .sorted { $0.total > $1.total }
    }

    /// 指定月份内每日汇总（用于趋势图），按日期升序，长度 = 当月天数。
    func dailyTotals(inMonthOf date: Date) -> [(day: Date, expense: Double, income: Double)] {
        let calendar = DateHelper.cal
        let start = DateHelper.startOfMonth(date)
        let days = DateHelper.daysInMonth(date)
        let list = entries(inMonthOf: date)

        var expByDay: [Int: Double] = [:]
        var incByDay: [Int: Double] = [:]
        for e in list {
            let d = calendar.component(.day, from: e.date)
            if e.type == .expense {
                expByDay[d, default: 0] += e.amount
            } else {
                incByDay[d, default: 0] += e.amount
            }
        }

        var result: [(Date, Double, Double)] = []
        for offset in 0..<days {
            let day = calendar.date(byAdding: .day, value: offset, to: start) ?? start
            let d = calendar.component(.day, from: day)
            result.append((day, expByDay[d] ?? 0, incByDay[d] ?? 0))
        }
        return result
    }

    /// 指定年份内每月汇总（用于年度趋势图），按月份升序，长度 = 12。
    func monthlyTotals(inYearOf date: Date) -> [(month: Date, expense: Double, income: Double)] {
        let calendar = DateHelper.cal
        let start = DateHelper.startOfYear(date)
        let list = entries(inYearOf: date)

        var expByMonth: [Int: Double] = [:]
        var incByMonth: [Int: Double] = [:]
        for e in list {
            let m = calendar.component(.month, from: e.date)
            if e.type == .expense {
                expByMonth[m, default: 0] += e.amount
            } else {
                incByMonth[m, default: 0] += e.amount
            }
        }

        var result: [(Date, Double, Double)] = []
        for offset in 0..<12 {
            let month = calendar.date(byAdding: .month, value: offset, to: start) ?? start
            let m = calendar.component(.month, from: month)
            result.append((month, expByMonth[m] ?? 0, incByMonth[m] ?? 0))
        }
        return result
    }

    // MARK: - 导出

    /// 生成 CSV 文本（带 BOM，Excel 可直接打开中文）。
    func exportCSV() -> String {
        var rows: [String] = ["日期,类型,分类,金额,备注"]
        let sorted = entries.sorted { $0.date < $1.date }
        for e in sorted {
            let note = e.note.replacingOccurrences(of: "\"", with: "\"\"")
            let noteField = note.contains(",") || note.contains("\n") || note.contains("\"")
                ? "\"\(note)\""
                : note
            rows.append("\(DateHelper.csvString(e.date)),\(e.type.title),\(e.categoryName),\(e.amount.moneyString),\(noteField)")
        }
        return "\u{FEFF}" + rows.joined(separator: "\r\n") + "\r\n"
    }

    /// 将 CSV 写入临时目录，返回文件地址（供系统分享面板导出）。
    func writeCSVFile() -> URL? {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmm"
        let name = "简记-账单-\(formatter.string(from: Date())).csv"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        // 若旧文件存在则覆盖，避免 ShareLink 读到旧内容。
        try? FileManager.default.removeItem(at: url)
        do {
            try exportCSV().write(to: url, atomically: true, encoding: .utf8)
            return url
        } catch {
            print("导出失败: \(error.localizedDescription)")
            return nil
        }
    }
}
